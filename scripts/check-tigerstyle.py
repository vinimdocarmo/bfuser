#!/usr/bin/env python3
"""Check bfuser against the mechanical subset of TigerBeetle's TigerStyle rules.

The authoritative guide is docs/tigerstyle.md. Mechanical checks:

* line length <= 100 columns (all targets);
* function length <= 70 lines, measured from the line declaring ``fn`` (or the
  C return-type/declaration line) through the closing ``}`` line inclusive;
* no direct recursion or statically named call cycles;
* explicit loop bounds: bare loops and predicate-only conditions need a
  persistent counter that advances toward an ``assert`` or ``break`` bound;
* no ``/* */`` block comments in ``.blood`` files (Blood accepts only ``//``
  and ``///``).

With no paths, the checker selects the root non-test library ``.blood`` files
(``*_tests.blood``, ``package.blood``, and ``workspace.blood`` are excluded)
plus ``native/linux_writev.c``. Use ``--workspace`` to include examples and
manifests, ``--review`` for additional style findings, or pass explicit paths.
"""

from __future__ import annotations

import argparse
import bisect
import os
import re
import subprocess
import sys
import tempfile
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, Iterator, List, Optional, Sequence, Set, Tuple

MAX_FUNCTION_LINES = 70
MAX_LINE_COLUMNS = 100

BLOOD_SYMBOLS = (
    "..=",
    "...",
    "<<=",
    ">>=",
    "->",
    "=>",
    "==",
    "!=",
    "<=",
    ">=",
    "+=",
    "-=",
    "*=",
    "/=",
    "%=",
    "&=",
    "|=",
    "^=",
    "&&",
    "||",
    "<<",
    ">>",
    "..",
    "::",
    "??",
    "?.",
)

C_SYMBOLS = (
    "<<=",
    ">>=",
    "...",
    "->",
    "++",
    "--",
    "<<",
    ">>",
    "<=",
    ">=",
    "==",
    "!=",
    "&&",
    "||",
    "+=",
    "-=",
    "*=",
    "/=",
    "%=",
    "&=",
    "|=",
    "^=",
)

C_CONTROL_NAMES = {
    "if",
    "else",
    "for",
    "while",
    "do",
    "switch",
    "case",
    "return",
    "sizeof",
    "_Alignof",
    "__attribute__",
    "struct",
    "enum",
    "union",
}


@dataclass(frozen=True)
class Violation:
    path: str
    line: int
    column: int
    rule: str
    message: str

    def format(self) -> str:
        return f"{self.path}:{self.line}:{self.column}: [{self.rule}] {self.message}"


@dataclass(frozen=True)
class Token:
    text: str
    kind: str
    offset: int
    line: int
    column: int


@dataclass
class BloodFunction:
    path: str
    namespace: Tuple[str, ...]
    name_parts: Tuple[str, ...]
    first_param: Optional[str]
    fn_token: Token
    body_tokens: List[Token]
    end_line: int
    top_level: bool

    @property
    def name(self) -> str:
        return ".".join(self.name_parts)

    @property
    def qualified_name(self) -> Tuple[str, ...]:
        return (*self.namespace, *self.name_parts)


@dataclass
class CFunction:
    name: str
    name_token: Token
    start_line: int
    body_tokens: List[Token]
    end_line: int


def default_targets(root: Path) -> List[Path]:
    blood = sorted(
        path
        for path in root.iterdir()
        if path.is_file()
        and path.suffix == ".blood"
        and not path.name.endswith("_tests.blood")
        and path.name not in ("package.blood", "workspace.blood")
    )
    native = root / "native" / "linux_writev.c"
    if native.is_file():
        blood.append(native)
    return blood


def workspace_targets(root: Path) -> List[Path]:
    targets = []
    for directory, subdirectories, files in os.walk(root):
        subdirectories[:] = [
            name for name in subdirectories
            if not name.startswith(".") and name not in ("fixtures", "tests")
        ]
        for name in files:
            path = Path(directory) / name
            if path.suffix in (".blood", ".c", ".h") and not name.startswith("."):
                if not path.stem.endswith(("_test", "_tests")):
                    targets.append(path)
    return sorted(targets)


def line_starts(source: str) -> List[int]:
    starts = [0]
    for index, char in enumerate(source):
        if char == "\n":
            starts.append(index + 1)
    return starts


def position(starts: List[int], offset: int) -> Tuple[int, int]:
    line = bisect.bisect_right(starts, offset)
    return line, offset - starts[line - 1] + 1


def check_line_lengths(path: str, source: str) -> List[Violation]:
    violations: List[Violation] = []
    for line_number, line in enumerate(source.splitlines(), start=1):
        width = len(line.expandtabs(4))
        if width > MAX_LINE_COLUMNS:
            violations.append(
                Violation(
                    path,
                    line_number,
                    MAX_LINE_COLUMNS + 1,
                    "line-length",
                    f"line is {width} columns (max {MAX_LINE_COLUMNS})",
                )
            )
    return violations


def scan_escaped_literal(source: str, start: int, quote: str) -> int:
    index = start + 1
    length = len(source)
    while index < length:
        char = source[index]
        if char == "\\":
            index += 2
            continue
        if char == quote:
            return index + 1
        if char == "\n":
            return index
        index += 1
    return length


def tokenize_blood(path: str, source: str) -> Tuple[List[Token], List[Violation]]:
    starts = line_starts(source)
    tokens: List[Token] = []
    violations: List[Violation] = []
    length = len(source)
    index = 0

    def emit(text: str, kind: str, offset: int) -> None:
        line, column = position(starts, offset)
        tokens.append(Token(text, kind, offset, line, column))

    while index < length:
        char = source[index]
        if char in " \t\r\n":
            index += 1
            continue
        if source.startswith("//", index):
            newline = source.find("\n", index)
            index = length if newline == -1 else newline
            continue
        if source.startswith("/*", index):
            line, column = position(starts, index)
            violations.append(
                Violation(
                    path,
                    line,
                    column,
                    "block-comment",
                    "Blood accepts only // and /// comments; remove the /* */ block comment",
                )
            )
            close = source.find("*/", index + 2)
            index = length if close == -1 else close + 2
            continue
        if char == "r":
            if source.startswith('r"""', index):
                close = source.find('"""', index + 4)
                emit("<literal>", "literal", index)
                index = length if close == -1 else close + 3
                continue
            if source.startswith('r"', index):
                close = source.find('"', index + 2)
                emit("<literal>", "literal", index)
                index = length if close == -1 else close + 1
                continue
            if source.startswith("r#", index):
                cursor = index + 2
                hashes = 0
                while cursor < length and source[cursor] == "#":
                    hashes += 1
                    cursor += 1
                if cursor < length and source[cursor] == '"':
                    closing = '"' + ("#" * hashes)
                    close = source.find(closing, cursor + 1)
                    emit("<literal>", "literal", index)
                    index = length if close == -1 else close + len(closing)
                    continue
                start = index
                cursor = index + 2
                while cursor < length and (source[cursor].isalnum() or source[cursor] == "_"):
                    cursor += 1
                emit(source[start:cursor], "ident", start)
                index = cursor
                continue
        if source.startswith('"""', index):
            close = source.find('"""', index + 3)
            emit("<literal>", "literal", index)
            index = length if close == -1 else close + 3
            continue
        if char in ("'", '"'):
            emit("<literal>", "literal", index)
            index = scan_escaped_literal(source, index, char)
            continue
        if char.isalpha() or char == "_":
            start = index
            index += 1
            while index < length and (source[index].isalnum() or source[index] == "_"):
                index += 1
            emit(source[start:index], "ident", start)
            continue
        if char.isdigit():
            start = index
            index += 1
            while index < length and (source[index].isalnum() or source[index] == "_"):
                index += 1
            emit(source[start:index], "number", start)
            continue
        matched = False
        for symbol in BLOOD_SYMBOLS:
            if source.startswith(symbol, index):
                emit(symbol, "symbol", index)
                index += len(symbol)
                matched = True
                break
        if matched:
            continue
        emit(char, "symbol", index)
        index += 1
    return tokens, violations


def tokenize_c(source: str) -> List[Token]:
    starts = line_starts(source)
    tokens: List[Token] = []
    length = len(source)
    index = 0
    at_line_start = True

    def emit(text: str, kind: str, offset: int) -> None:
        line, column = position(starts, offset)
        tokens.append(Token(text, kind, offset, line, column))

    while index < length:
        char = source[index]
        if char == "\n":
            at_line_start = True
            index += 1
            continue
        if char in " \t\r":
            index += 1
            continue
        if char == "#" and at_line_start:
            while index < length:
                if source[index] == "\\" and index + 1 < length and source[index + 1] in "\r\n":
                    index += 2
                    if index - 1 < length and source[index - 1] == "\r" and source[index] == "\n":
                        index += 1
                    continue
                if source[index] == "\n":
                    break
                index += 1
            at_line_start = False
            continue
        if source.startswith("//", index):
            newline = source.find("\n", index)
            index = length if newline == -1 else newline
            at_line_start = False
            continue
        if source.startswith("/*", index):
            close = source.find("*/", index + 2)
            end = length if close == -1 else close + 2
            index = end
            at_line_start = False
            continue
        at_line_start = False
        if char == '"':
            index = scan_escaped_literal(source, index, '"')
            continue
        if char == "'":
            index = scan_escaped_literal(source, index, "'")
            continue
        if char.isalpha() or char == "_":
            start = index
            index += 1
            while index < length and (source[index].isalnum() or source[index] == "_"):
                index += 1
            emit(source[start:index], "ident", start)
            continue
        if char.isdigit():
            start = index
            index += 1
            while index < length and (
                source[index].isalnum() or source[index] in "_."
            ):
                index += 1
            emit(source[start:index], "number", start)
            continue
        matched = False
        for symbol in C_SYMBOLS:
            if source.startswith(symbol, index):
                emit(symbol, "symbol", index)
                index += len(symbol)
                matched = True
                break
        if matched:
            continue
        emit(char, "symbol", index)
        index += 1
    return tokens


def find_matching(tokens: Sequence[Token], index: int, opener: str, closer: str) -> Optional[int]:
    depth = 0
    for cursor in range(index, len(tokens)):
        text = tokens[cursor].text
        if text == opener:
            depth += 1
        elif text == closer:
            depth -= 1
            if depth == 0:
                return cursor
    return None


def strip_outer_parens(tokens: Sequence[Token]) -> Sequence[Token]:
    current = list(tokens)
    while len(current) >= 2 and current[0].text == "(":
        close = find_matching(current, 0, "(", ")")
        if close != len(current) - 1:
            break
        current = current[1:-1]
    return current


def find_loop_body_open(tokens: Sequence[Token], start: int) -> Optional[int]:
    paren_depth = 0
    bracket_depth = 0
    for cursor in range(start, len(tokens)):
        text = tokens[cursor].text
        if text == "(":
            paren_depth += 1
        elif text == ")":
            paren_depth -= 1
        elif text == "[":
            bracket_depth += 1
        elif text == "]":
            bracket_depth -= 1
        elif text == "{" and paren_depth == 0 and bracket_depth == 0:
            return cursor
    return None


def top_level_indices(tokens: Sequence[Token]) -> Iterator[int]:
    depth = 0
    for index, token in enumerate(tokens):
        if token.text in (")", "]", "}"):
            depth -= 1
        if depth == 0:
            yield index
        if token.text in ("(", "[", "{"):
            depth += 1


ORDERED_COMPARISONS = {"<", "<=", ">", ">="}
WRITES = {"=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>=", "++", "--"}
POSITIVE_STEP = re.compile(r"[1-9][0-9_]*(?:[uUlL]+|[ui](?:8|16|32|64|128))?")
BOOLEAN_LITERALS = {"true", "false", "TRUE", "FALSE"}


def has_header_bound(tokens: Sequence[Token]) -> bool:
    """Recognize a visible comparison on each alternative path through the condition."""
    condition = strip_outer_parens(tokens)
    if len(condition) == 1 and condition[0].text in ("0", "false", "FALSE"):
        return True
    alternatives = split_top_level(condition, "||")
    if len(alternatives) > 1:
        return all(has_header_bound(alternative) for alternative in alternatives)
    terms = split_top_level(condition, "&&")
    if len(terms) > 1:
        return any(has_header_bound(term) for term in terms)
    comparisons = [
        index
        for index in top_level_indices(condition)
        if condition[index].text in ORDERED_COMPARISONS or condition[index].text == "!="
    ]
    if len(comparisons) != 1:
        return False
    index = comparisons[0]
    for operand in (condition[:index], condition[index + 1 :]):
        operand = strip_outer_parens(operand)
        if len(operand) == 1 and operand[0].text in BOOLEAN_LITERALS:
            return False
    return True


def is_plain_name(tokens: Sequence[Token], index: int) -> bool:
    return (
        0 <= index < len(tokens)
        and tokens[index].kind == "ident"
        and (index == 0 or tokens[index - 1].text not in (".", "->", "::", "*"))
    )


def is_c_statement_start(tokens: Sequence[Token], index: int) -> bool:
    return index == 0 or tokens[index - 1].text in (";", "}")


def counter_updates(tokens: Sequence[Token], c_syntax: bool) -> Tuple[Dict[str, int], Set[str]]:
    """Find outer counter updates and disqualify redeclared or otherwise written names."""
    top_level = set(top_level_indices(tokens))
    progress: Dict[str, int] = {}
    writes: Set[str] = set()
    resets: Set[str] = set()
    for index, token in enumerate(tokens):
        if not c_syntax and token.text == "let":
            pattern = tokens[index + 1 :]
            for end in top_level_indices(pattern):
                if pattern[end].text in (":", "="):
                    bindings = {binding.text for binding in pattern[:end] if binding.kind == "ident"}
                    writes.update(bindings)
                    resets.update(bindings)
                    break
        if not is_plain_name(tokens, index):
            continue
        previous = tokens[index - 1].text if index > 0 else ""
        following = tokens[index + 1].text if index + 1 < len(tokens) else ""
        name = token.text
        if not c_syntax and previous == "mut":
            resets.add(name)
            writes.add(name)
            continue
        if following not in WRITES and previous not in ("++", "--"):
            continue
        writes.add(name)
        start = index - 1 if previous in ("++", "--") else index
        if index not in top_level or (c_syntax and not is_c_statement_start(tokens, start)):
            resets.add(name)
            continue
        if following in ("++", "--") or previous in ("++", "--"):
            direction = 1 if "++" in (following, previous) else -1
        elif (
            following in ("+=", "-=")
            and index + 2 < len(tokens)
            and POSITIVE_STEP.fullmatch(tokens[index + 2].text)
            and (
                index + 3 == len(tokens)
                or tokens[index + 3].text == ";"
                or tokens[index + 3].line > tokens[index + 2].line
            )
        ):
            direction = 1 if following == "+=" else -1
        else:
            resets.add(name)
            continue
        if name in progress and progress[name] != direction:
            resets.add(name)
        progress[name] = direction
    return {name: direction for name, direction in progress.items() if name not in resets}, writes


def loop_guards(
    tokens: Sequence[Token], c_syntax: bool
) -> Iterator[Tuple[Sequence[Token], bool]]:
    """Yield outer assertions and if conditions with an unconditional break."""
    for index in top_level_indices(tokens):
        token = tokens[index]
        if token.text not in ("assert", "if") or index + 1 >= len(tokens):
            continue
        if c_syntax and not is_c_statement_start(tokens, index):
            continue
        if token.text == "if" and not c_syntax:
            open_brace = find_loop_body_open(tokens, index + 1)
            if open_brace is None:
                continue
            end = open_brace
        elif tokens[index + 1].text == "(":
            close = find_matching(tokens, index + 1, "(", ")")
            if close is None:
                continue
            end = close + 1
        else:
            end = index + 1
            while end < len(tokens) and tokens[end].line == token.line:
                if tokens[end].text in (";", "}"):
                    break
                end += 1
        condition = tokens[index + 1 : end]
        if token.text == "assert":
            yield condition, False
        elif end < len(tokens) and tokens[end].text == "break":
            yield condition, True
        elif end < len(tokens) and tokens[end].text == "{":
            close = find_matching(tokens, end, "{", "}")
            branch = tokens[end + 1 : close]
            if any(part.text == "continue" for part in branch):
                continue
            if any(
                branch[cursor].text == "break"
                and (not c_syntax or is_c_statement_start(branch, cursor))
                for cursor in top_level_indices(branch)
            ):
                yield condition, True


def has_loop_bound_evidence(tokens: Sequence[Token], *, c_syntax: bool = False) -> bool:
    progress, writes = counter_updates(tokens, c_syntax)
    if not progress:
        return False
    for condition, breaks in loop_guards(tokens, c_syntax):
        condition = strip_outer_parens(condition)
        comparisons = [
            index for index in top_level_indices(condition)
            if condition[index].text in ORDERED_COMPARISONS
        ]
        if len(comparisons) != 1 or any(token.text in ("&&", "||") for token in condition):
            continue
        index = comparisons[0]
        left = strip_outer_parens(condition[:index])
        right = strip_outer_parens(condition[index + 1 :])
        direction = 1 if condition[index].text.startswith("<") else -1
        if breaks:
            direction = -direction
        for counter, bound, expected in ((left, right, direction), (right, left, -direction)):
            if len(counter) != 1 or progress.get(counter[0].text) != expected:
                continue
            if bound and not any(token.text in writes for token in bound):
                return True
    return False


def extract_receiver(tokens: Sequence[Token], owner: Tuple[str, ...]) -> Optional[str]:
    depth = 0
    for index, token in enumerate(tokens):
        text = token.text
        if text in ("(", "[", "{", "<"):
            depth += 1
            continue
        if text in (")", "]", "}", ">"):
            depth -= 1
            continue
        if text == ":" and depth == 0:
            if index == 0 or index + 1 == len(tokens):
                return None
            receiver_type = dotted_name(tokens, index + 1)
            if receiver_type[-len(owner):] == owner:
                return tokens[index - 1].text
            break
        if text == "," and depth == 0:
            break
    return None


def parse_blood_functions(
    path: str,
    tokens: Sequence[Token],
    violations: List[Violation],
    *,
    review: bool = False,
) -> List[BloodFunction]:
    functions: List[BloodFunction] = []
    index = 0
    brace_depth = 0
    namespace: Tuple[str, ...] = ()
    while index < len(tokens):
        token = tokens[index]
        if token.text == "{":
            brace_depth += 1
        elif token.text == "}":
            brace_depth -= 1
        elif brace_depth == 0 and token.text == "namespace" and index + 1 < len(tokens):
            namespace = dotted_name(tokens, index + 1)
            index += 2 * len(namespace)
            continue
        if token.kind != "ident" or token.text != "fn":
            index += 1
            continue
        cursor = index + 1
        if cursor >= len(tokens) or tokens[cursor].kind != "ident":
            index += 1
            continue
        parts = [tokens[cursor].text]
        cursor += 1
        while (
            cursor + 1 < len(tokens)
            and tokens[cursor].text == "."
            and tokens[cursor + 1].kind == "ident"
        ):
            parts.append(tokens[cursor + 1].text)
            cursor += 2
        if cursor < len(tokens) and tokens[cursor].text == "<":
            depth = 0
            while cursor < len(tokens):
                if tokens[cursor].text == "<":
                    depth += 1
                elif tokens[cursor].text == ">":
                    depth -= 1
                cursor += 1
                if depth == 0:
                    break
        first_param: Optional[str] = None
        parameters: Sequence[Token] = ()
        if cursor < len(tokens) and tokens[cursor].text == "(":
            close_paren = find_matching(tokens, cursor, "(", ")")
            if close_paren is not None:
                parameters = tokens[cursor + 1 : close_paren]
                if len(parts) > 1:
                    first_param = extract_receiver(parameters, tuple(parts[:-1]))
                cursor = close_paren + 1
        body_open: Optional[int] = None
        while cursor < len(tokens):
            text = tokens[cursor].text
            if (
                text in ("needs", "fails", "requires", "ensures", "where", "from")
                and cursor + 1 < len(tokens)
                and tokens[cursor + 1].text == "{"
            ):
                close_group = find_matching(tokens, cursor + 1, "{", "}")
                if close_group is None:
                    cursor = len(tokens)
                    break
                cursor = close_group + 1
                continue
            if text == "{":
                body_open = cursor
                break
            if text in (";", "=", "}", "fn"):
                break
            cursor += 1
        if body_open is None:
            index += 1
            continue
        body_close = find_matching(tokens, body_open, "{", "}")
        if body_close is None:
            body_close = len(tokens)
            body_tokens = list(tokens[body_open + 1 :])
            end_line = tokens[-1].line
        else:
            body_tokens = list(tokens[body_open + 1 : body_close])
            end_line = tokens[body_close].line
        function = BloodFunction(
            path=path,
            namespace=namespace,
            name_parts=tuple(parts),
            first_param=first_param,
            fn_token=token,
            body_tokens=body_tokens,
            end_line=end_line,
            top_level=brace_depth == 0,
        )
        functions.append(function)
        if review:
            check_positional_u64(path, parameters, violations)
        length = end_line - token.line + 1
        if length > MAX_FUNCTION_LINES:
            violations.append(
                Violation(
                    path,
                    token.line,
                    token.column,
                    "function-length",
                    f"function '{function.name}' is {length} lines (max {MAX_FUNCTION_LINES})",
                )
            )
        index = body_close + 1 if body_close < len(tokens) else len(tokens)
    return functions


CallEdges = Dict[str, Token]


def dotted_name(tokens: Sequence[Token], start: int) -> Tuple[str, ...]:
    parts = [tokens[start].text]
    while (
        start + 2 < len(tokens)
        and tokens[start + 1].text == "."
        and tokens[start + 2].kind == "ident"
    ):
        start += 2
        parts.append(tokens[start].text)
    return tuple(parts)


def named_calls(tokens: Sequence[Token]) -> Iterator[Tuple[int, Token]]:
    for index, token in enumerate(tokens[:-1]):
        if token.kind == "ident" and tokens[index + 1].text == "(":
            yield index, token


def blood_call_edges(
    function: BloodFunction,
    names: Set[Tuple[str, ...]],
) -> CallEdges:
    edges: CallEdges = {}
    owner = function.name_parts[:-1]
    body = function.body_tokens
    for index, token in named_calls(body):
        start = index
        while start >= 2 and body[start - 1].text == "." and body[start - 2].kind == "ident":
            start -= 2
        if start > 0 and body[start - 1].text in (".", "?.", "::"):
            continue
        parts = dotted_name(body, start)
        if owner and len(parts) == 2 and parts[0] == function.first_param:
            parts = (*owner, parts[1])
        target = (*function.namespace, *parts)
        if target != function.qualified_name and target not in names and parts in names:
            target = parts
        if target == function.qualified_name or target in names:
            edges.setdefault(".".join(target), token)
    return edges


def report_recursion(
    name: str,
    edges: CallEdges,
    graph: Dict[str, CallEdges],
    violations: List[Violation],
    paths: Dict[str, str],
) -> None:
    if name in edges:
        token = edges[name]
        path = paths[name]
        message = f"function '{name}' calls itself directly"
    else:
        pending = list(edges)
        visited: Set[str] = set()
        token = None
        path = paths[name]
        while pending:
            callee = pending.pop()
            if callee in visited:
                continue
            visited.add(callee)
            calls = graph.get(callee, {})
            if name in calls:
                token = calls[name]
                path = paths[callee]
                message = f"call from '{callee}' to '{name}' closes a call cycle"
                break
            pending.extend(calls)
        if token is None:
            return
    violations.append(Violation(path, token.line, token.column, "recursion", message))


def check_blood_recursion(
    functions: List[BloodFunction],
    violations: List[Violation],
) -> None:
    counts = Counter(function.qualified_name for function in functions if function.top_level)
    names = {parts for parts, count in counts.items() if count == 1}
    graph: Dict[str, CallEdges] = {}
    paths: Dict[str, str] = {}
    for function in functions:
        name = ".".join(function.qualified_name)
        if not function.top_level:
            # A bare call inside a layer or trait can target an unrelated free helper.
            # Report a direct self-call only when no top-level function shares the name.
            if counts.get(function.qualified_name, 0) != 0:
                continue
            edges = blood_call_edges(function, set())
            if name in edges:
                report_recursion(name, edges, {}, violations, {name: function.path})
            continue
        edges = blood_call_edges(function, names)
        if function.qualified_name in names:
            graph[name] = edges
            paths[name] = function.path
        elif name in edges:
            report_recursion(name, edges, {}, violations, {name: function.path})
    for name, edges in graph.items():
        report_recursion(name, edges, graph, violations, paths)


def check_blood_loops(path: str, tokens: Sequence[Token], violations: List[Violation]) -> None:
    for index, token in enumerate(tokens):
        if token.kind != "ident":
            continue
        if token.text == "loop":
            if index + 1 < len(tokens) and tokens[index + 1].text == "(":
                continue
            if index + 1 < len(tokens) and tokens[index + 1].text == "{":
                body_open = index + 1
            else:
                body_open = find_loop_body_open(tokens, index + 1)
            if body_open is None:
                continue
            body_close = find_matching(tokens, body_open, "{", "}")
            body = tokens[body_open + 1 : body_close] if body_close is not None else tokens[body_open + 1 :]
            if not has_loop_bound_evidence(body):
                violations.append(
                    Violation(
                        path,
                        token.line,
                        token.column,
                        "loop-bound",
                        "bare `loop` needs a persistent counter and an explicit bound",
                    )
                )
        elif token.text == "while":
            body_open = find_loop_body_open(tokens, index + 1)
            if body_open is None:
                continue
            condition = tokens[index + 1 : body_open]
            if has_header_bound(condition):
                continue
            body_close = find_matching(tokens, body_open, "{", "}")
            body = tokens[body_open + 1 : body_close] if body_close is not None else tokens[body_open + 1 :]
            if not has_loop_bound_evidence(body):
                violations.append(
                    Violation(
                        path,
                        token.line,
                        token.column,
                        "loop-bound",
                        "`while` needs a bound in its condition or a persistent bounded counter",
                    )
                )


def check_blood_text(
    path: str, source: str, *, review: bool = False
) -> Tuple[List[Violation], List[BloodFunction]]:
    violations = check_line_lengths(path, source)
    tokens, lexer_violations = tokenize_blood(path, source)
    violations.extend(lexer_violations)
    functions = parse_blood_functions(path, tokens, violations, review=review)
    check_blood_loops(path, tokens, violations)
    if review:
        check_compound_conditions(path, tokens, violations)
        check_discarded_catches(path, tokens, violations)
    return violations, functions


def split_top_level(tokens: Sequence[Token], separator: str) -> List[List[Token]]:
    segments: List[List[Token]] = []
    current: List[Token] = []
    depth = 0
    for token in tokens:
        text = token.text
        if text in ("(", "[", "{"):
            depth += 1
        elif text in (")", "]", "}"):
            depth -= 1
        if text == separator and depth == 0:
            segments.append(current)
            current = []
        else:
            current.append(token)
    segments.append(current)
    return segments


def check_positional_u64(
    path: str, parameters: Sequence[Token], violations: List[Violation]
) -> None:
    positional = [
        parameter[-3]
        for parameter in split_top_level(parameters, ",")
        if len(parameter) >= 3 and [token.text for token in parameter[-2:]] == [":", "u64"]
    ]
    if len(positional) > 1:
        first = positional[0]
        names = ", ".join(token.text for token in positional)
        violations.append(Violation(
            path, first.line, first.column, "positional-u64",
            f"pass same-type arguments through named fields: {names}",
        ))


def blood_condition(tokens: Sequence[Token], start: int, *, assertion: bool) -> Sequence[Token]:
    depth = 0
    for index in range(start, len(tokens)):
        token = tokens[index]
        if depth == 0:
            if token.text in ("{", "}", ")", "]", "=>", ",", ";"):
                return tokens[start:index]
            if assertion and index > start and token.line > tokens[index - 1].line:
                if token.text not in ("&&", "||") and tokens[index - 1].text not in ("&&", "||"):
                    return tokens[start:index]
        if token.text in ("(", "[", "{"):
            depth += 1
        if token.text in (")", "]", "}"):
            depth -= 1
    return tokens[start:]


def check_compound_conditions(
    path: str, tokens: Sequence[Token], violations: List[Violation], *, c_syntax: bool = False
) -> None:
    for index, keyword in enumerate(tokens[:-1]):
        if keyword.text not in ("if", "while", "assert"):
            continue
        start = index + 1
        if c_syntax:
            if tokens[start].text != "(":
                continue
            end = find_matching(tokens, start, "(", ")")
            if end is None:
                continue
            condition = tokens[start + 1 : end]
        else:
            if index > 0 and tokens[index - 1].text == ".":
                continue
            condition = blood_condition(tokens, start, assertion=keyword.text == "assert")
        condition = strip_outer_parens(condition)
        while condition and condition[0].text == "!":
            condition = strip_outer_parens(condition[1:])
        for cursor in top_level_indices(condition):
            token = condition[cursor]
            if token.text in ("&&", "||"):
                rule = "compound-assertion" if keyword.text == "assert" else "compound-condition"
                violations.append(Violation(
                    path, token.line, token.column, rule,
                    f"split the `{keyword.text}` condition at `{token.text}`",
                ))
                break


def check_discarded_catches(
    path: str, tokens: Sequence[Token], violations: List[Violation]
) -> None:
    no_op_handlers = {(), ("(", ")"), ("return",), ("return", "(", ")")}
    for index, token in enumerate(tokens[:-1]):
        if token.text != "catch" or tokens[index + 1].text != "{":
            continue
        end = find_matching(tokens, index + 1, "{", "}")
        if end is None:
            continue
        # Match an explicit discard of the whole call, such as `let _ = close(...) catch ...`.
        start = index
        while start > 0 and tokens[start - 1].line == token.line:
            if tokens[start - 1].text in (";", "{", "}"):
                break
            start -= 1
        discards_result = [part.text for part in tokens[start : start + 3]] == ["let", "_", "="]
        for arm in split_top_level(tokens[index + 2 : end], ","):
            branch = split_top_level(arm, "=>")
            if len(branch) != 2 or not branch[0]:
                continue
            handler_tokens = branch[1]
            if handler_tokens and handler_tokens[0].text == "{" and handler_tokens[-1].text == "}":
                handler_tokens = handler_tokens[1:-1]
            action = tuple(part.text for part in handler_tokens)
            discarded_fallback = (
                discards_result
                and len(action) in (1, 2)
                and handler_tokens[-1].kind in ("number", "literal")
                and (len(action) == 1 or action[0] == "-")
            )
            if action in no_op_handlers or discarded_fallback:
                handler = branch[0][0]
                violations.append(Violation(
                    path, handler.line, handler.column, "discarded-catch",
                    "catch arm discards the failure without propagating or reporting it",
                ))


def parse_c_functions(path: str, tokens: Sequence[Token], violations: List[Violation]) -> List[CFunction]:
    functions: List[CFunction] = []
    brace_depth = 0
    statement_start = 0
    index = 0
    while index < len(tokens):
        token = tokens[index]
        if token.text == "{":
            if brace_depth == 0:
                header = tokens[statement_start:index]
                name_token: Optional[Token] = None
                if header and header[-1].text == ")":
                    depth = 0
                    open_paren: Optional[int] = None
                    for cursor in range(len(header) - 1, -1, -1):
                        if header[cursor].text == ")":
                            depth += 1
                        elif header[cursor].text == "(":
                            depth -= 1
                            if depth == 0:
                                open_paren = cursor
                                break
                    if open_paren is not None and open_paren > 0:
                        candidate = header[open_paren - 1]
                        if candidate.kind == "ident" and candidate.text not in C_CONTROL_NAMES:
                            name_token = candidate
                if name_token is not None:
                    close_brace = find_matching(tokens, index, "{", "}")
                    if close_brace is not None:
                        body_tokens = list(tokens[index + 1 : close_brace])
                        end_line = tokens[close_brace].line
                        function = CFunction(
                            name=name_token.text,
                            name_token=name_token,
                            start_line=header[0].line,
                            body_tokens=body_tokens,
                            end_line=end_line,
                        )
                        functions.append(function)
                        length = end_line - function.start_line + 1
                        if length > MAX_FUNCTION_LINES:
                            violations.append(
                                Violation(
                                    path,
                                    function.start_line,
                                    header[0].column,
                                    "function-length",
                                    f"function '{function.name}' is {length} lines (max {MAX_FUNCTION_LINES})",
                                )
                            )
                        index = close_brace + 1
                        statement_start = index
                        continue
            brace_depth += 1
        elif token.text == "}":
            if brace_depth > 0:
                brace_depth -= 1
            statement_start = index + 1
        elif token.text == ";" and brace_depth == 0:
            statement_start = index + 1
        index += 1
    return functions


def check_c_loops(path: str, tokens: Sequence[Token], violations: List[Violation]) -> None:
    do_tails: Set[int] = set()
    for index, token in enumerate(tokens):
        if token.kind != "ident":
            continue
        if token.text == "for":
            if index + 1 >= len(tokens) or tokens[index + 1].text != "(":
                continue
            close_paren = find_matching(tokens, index + 1, "(", ")")
            if close_paren is None:
                continue
            segments = split_top_level(tokens[index + 2 : close_paren], ";")
            if len(segments) < 3:
                continue
            condition = segments[1]
            if has_header_bound(condition):
                continue
            body_open = close_paren + 1 if close_paren + 1 < len(tokens) and tokens[close_paren + 1].text == "{" else None
            if body_open is None:
                body: Sequence[Token] = []
            else:
                close_brace = find_matching(tokens, body_open, "{", "}")
                body = tokens[body_open + 1 : close_brace] if close_brace is not None else tokens[body_open + 1 :]
            if not has_loop_bound_evidence(body, c_syntax=True):
                violations.append(
                    Violation(
                        path,
                        token.line,
                        token.column,
                        "loop-bound",
                        "`for` needs a bound in its condition or a persistent bounded counter",
                    )
                )
        elif token.text == "while":
            if index in do_tails:
                continue
            if index + 1 >= len(tokens) or tokens[index + 1].text != "(":
                continue
            close_paren = find_matching(tokens, index + 1, "(", ")")
            if close_paren is None:
                continue
            condition = tokens[index + 2 : close_paren]
            if has_header_bound(condition):
                continue
            body_open = close_paren + 1 if close_paren + 1 < len(tokens) and tokens[close_paren + 1].text == "{" else None
            if body_open is None:
                body = []
            else:
                close_brace = find_matching(tokens, body_open, "{", "}")
                body = tokens[body_open + 1 : close_brace] if close_brace is not None else tokens[body_open + 1 :]
            if not has_loop_bound_evidence(body, c_syntax=True):
                violations.append(
                    Violation(
                        path,
                        token.line,
                        token.column,
                        "loop-bound",
                        "`while` needs a bound in its condition or a persistent bounded counter",
                    )
                )
        elif token.text == "do":
            body_open = index + 1 if index + 1 < len(tokens) and tokens[index + 1].text == "{" else None
            if body_open is None:
                continue
            close_brace = find_matching(tokens, body_open, "{", "}")
            if close_brace is None:
                continue
            tail = close_brace + 1
            if (
                tail + 1 < len(tokens)
                and tokens[tail].text == "while"
                and tokens[tail + 1].text == "("
            ):
                do_tails.add(tail)
                tail_close = find_matching(tokens, tail + 1, "(", ")")
                if tail_close is not None:
                    condition = tokens[tail + 2 : tail_close]
                    if not has_header_bound(condition):
                        body = tokens[body_open + 1 : close_brace]
                        if not has_loop_bound_evidence(body, c_syntax=True):
                            violations.append(
                                Violation(
                                    path,
                                    token.line,
                                    token.column,
                                    "loop-bound",
                                    "`do` needs a bound in its condition or a persistent bounded counter",
                                )
                            )


def check_c_text(path: str, source: str, *, review: bool = False) -> List[Violation]:
    violations = check_line_lengths(path, source)
    tokens = tokenize_c(source)
    functions = parse_c_functions(path, tokens, violations)
    counts = Counter(function.name for function in functions)
    paths = {function.name: path for function in functions}
    graph: Dict[str, CallEdges] = {}
    for function in functions:
        edges = {
            token.text: token
            for index, token in named_calls(function.body_tokens)
            if is_plain_name(function.body_tokens, index)
            and (counts[token.text] == 1 or token.text == function.name)
        }
        if counts[function.name] == 1:
            graph[function.name] = edges
        elif function.name in edges:
            report_recursion(
                function.name, edges, {}, violations, {function.name: function.path}
            )
    for name, edges in graph.items():
        report_recursion(name, edges, graph, violations, paths)
    check_c_loops(path, tokens, violations)
    if review:
        check_compound_conditions(path, tokens, violations, c_syntax=True)
    return violations


def run_self_test() -> int:
    failures: List[str] = []
    script = str(Path(__file__).resolve())

    def invoke(*args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, script, *args],
            capture_output=True,
            text=True,
            check=False,
        )

    def expect_clean(name: str, filename: str, content: str, *flags: str) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / filename
            target.write_text(content, encoding="utf-8")
            result = invoke(*flags, str(target))
            if result.returncode != 0:
                failures.append(
                    f"{name}: expected exit 0, got {result.returncode}: {result.stdout}{result.stderr}"
                )

    def expect_violation(name: str, filename: str, content: str, rule: str, *flags: str) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / filename
            target.write_text(content, encoding="utf-8")
            result = invoke(*flags, str(target))
            if result.returncode != 1:
                failures.append(
                    f"{name}: expected exit 1, got {result.returncode}: {result.stdout}{result.stderr}"
                )
            elif f"[{rule}]" not in result.stdout:
                failures.append(f"{name}: missing [{rule}] in output: {result.stdout}")

    clean_blood = """namespace bfuser.self_test

/// A small bounded helper.
pub fn clean_helper(limit: u64) -> u64 {
    let total: u64 = 0
    let text = "/* not a block comment */"
    let _ = text
    for index in 0..limit {
        total += index
    }
    let cursor: u64 = 0
    while cursor < limit {
        total += 1
        cursor += 1
    }
    let steps: u64 = 0
    loop {
        assert steps <= limit
        steps += 1
        if steps >= limit {
            break
        }
    }
    let spins: u64 = 0
    while true {
        assert spins <= limit
        spins += 1
        if spins >= limit {
            break
        }
    }
    total + steps + spins
}

pub fn clean_countdown(limit: u64) -> u64 {
    let remaining = limit
    loop {
        if (remaining) <= 0u64 {
            let result = limit - remaining
            break result
        }
        remaining -= 1u64
    }
}

pub fn clean_caller() -> u64 {
    clean_helper(2)
}

pub fn init() -> () {
    Other.init()
    other.namespace.init()
}

service Open {
    fn init() -> ()
}

layer Open.Local: Open {
    fn init() -> () {
        bfuser.self_test.init()
    }
}

namespace bfuser.other_test

pub fn init() -> () {
    bfuser.self_test.init()
}
"""
    clean_blood += "\nfn exactly_seventy_lines() -> () {\n"
    clean_blood += "    let value = 0\n" * 68
    clean_blood += "}\n"
    expect_clean("clean blood", "clean.blood", clean_blood)

    expect_clean(
        "layer calls a same-named free function",
        "layer.blood",
        "namespace example\n"
        "priv fn lookup(value: u64) -> u64 { value }\n"
        "service Filesystem { fn lookup() -> u64 }\n"
        "layer Filesystem.Example: Filesystem {\n"
        "    fn lookup() -> u64 { lookup(1) }\n"
        "}\n",
    )
    expect_violation(
        "layer directly calls itself",
        "layer_recursion.blood",
        "namespace example\n"
        "service Filesystem { fn lookup() -> u64 }\n"
        "layer Filesystem.Example: Filesystem {\n"
        "    fn lookup() -> u64 { lookup() }\n"
        "}\n",
        "recursion",
    )
    expect_violation(
        "multiline compound if",
        "compound.blood",
        "fn choose(value: u64) -> bool {\n"
        "    if value > 0\n"
        "        && value < 10 { return true }\n"
        "    false\n"
        "}\n",
        "compound-condition",
        "--review",
    )
    expect_violation(
        "compound assert",
        "assert.blood",
        "fn verify(value: u64) -> () { assert (value > 0 && value < 10) }\n",
        "compound-assertion",
        "--review",
    )
    expect_violation(
        "same-type positional arguments",
        "arguments.blood",
        "fn interval(start: u64, end: u64) -> u64 { end - start }\n",
        "positional-u64",
        "--review",
    )
    expect_violation(
        "discarded numeric catch fallback",
        "discard.blood",
        "fn clean() -> () {\n"
        "    let _ = close() catch { Errno { .. } => -1 };\n"
        "}\n",
        "discarded-catch",
        "--review",
    )
    expect_clean(
        "reported catch, used fallback, and nested boolean value",
        "handled.blood",
        "fn clean(first: bool, second: bool) -> () {\n"
        "    assert predicate(first && second)\n"
        "    close() catch { Errno { code } => report(code) };\n"
        "    let value = read() catch { Errno { .. } => \"fallback\" };\n"
        "    use(value)\n"
        "}\n",
        "--review",
    )

    clean_c = """#include <stddef.h>
#include <sys/uio.h>

/* C block comments are allowed. */
static size_t count_parts(const void *parts, size_t count) {
    size_t kept = 0;
    for (size_t i = 0; i < count; i++) {
        if (parts != NULL) {
            kept++;
        }
    }
    size_t cursor = 0;
    while (cursor < kept) {
        cursor++;
    }
    size_t spins = 0;
    do {
        if (spins >= kept) break;
        ++spins;
    } while (1);
    return kept;
}
"""
    expect_clean("clean c", "clean.c", clean_c)

    expect_violation(
        "line length",
        "long_line.blood",
        "fn long_line() -> () {\n"
        '    let value = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx"\n'
        "}\n",
        "line-length",
    )
    long_function = "fn too_long() -> () {\n" + ("    let value = 0\n" * 69) + "}\n"
    expect_violation("function length", "long_fn.blood", long_function, "function-length")
    expect_violation(
        "free recursion",
        "recursion.blood",
        "fn recursive_free(value: u64) -> u64 {\n"
        "    if value == 0 { return 0 }\n"
        "    recursive_free(value - 1)\n"
        "}\n",
        "recursion",
    )
    expect_violation(
        "namespace-qualified free recursion",
        "qualified_recursion.blood",
        "namespace bfuser.self_test\n"
        "pub fn spin() -> () {\n"
        "    bfuser.self_test.spin()\n"
        "}\n",
        "recursion",
    )
    expect_violation(
        "namespace-qualified method recursion in a later namespace",
        "qualified_method_recursion.blood",
        "namespace bfuser.first\n"
        "pub fn spin() -> () {}\n"
        "namespace bfuser.second\n"
        "struct Counter {}\n"
        "pub fn Counter.spin(counter: Counter) -> () {\n"
        "    bfuser.second.Counter.spin(counter)\n"
        "}\n",
        "recursion",
    )
    expect_violation(
        "same-file call cycle",
        "call_cycle.blood",
        "namespace bfuser.self_test\n"
        "pub fn first() -> () { bfuser.self_test.second() }\n"
        "pub fn second() -> () { third() }\n"
        "pub fn third() -> () { first() }\n",
        "recursion",
    )
    with tempfile.TemporaryDirectory() as tmp:
        first = Path(tmp) / "first.blood"
        second = Path(tmp) / "second.blood"
        first.write_text("namespace one\npub fn first() -> () { two.second() }\n", encoding="utf-8")
        second.write_text("namespace two\npub fn second() -> () { one.first() }\n", encoding="utf-8")
        result = invoke(str(first), str(second))
        reports = [line for line in result.stdout.splitlines() if "[recursion]" in line]
        if result.returncode != 1 or any(
            not any(report.startswith(f"{path}:2:") for report in reports)
            for path in (first, second)
        ):
            failures.append(f"cross-file call cycle: {result.stdout}{result.stderr}")
    expect_violation(
        "method recursion",
        "method_recursion.blood",
        "struct Counter { priv value: u64 }\n"
        "pub fn Counter.count(counter: Counter) -> u64 {\n"
        "    if counter.value == 0 { return 0 }\n"
        "    Counter.count(counter)\n"
        "}\n",
        "recursion",
    )
    expect_violation(
        "method receiver recursion",
        "receiver_recursion.blood",
        "struct Counter { priv value: u64 }\n"
        "pub fn Counter.step(counter: Counter) -> u64 {\n"
        "    if counter.value == 0 { return 0 }\n"
        "    counter.step()\n"
        "}\n",
        "recursion",
    )
    expect_violation(
        "bare loop",
        "bare_loop.blood",
        "fn spin() -> u64 {\n"
        "    let count: u64 = 0\n"
        "    loop {\n"
        "        count += 1\n"
        "    }\n"
        "    count\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "bare loop with unrelated bound",
        "bare_loop_unrelated.blood",
        "fn spin(limit: u64) -> u64 {\n"
        "    let count: u64 = 0\n"
        "    let other: u64 = 0\n"
        "    loop {\n"
        "        count += 1\n"
        "        assert other <= limit\n"
        "        if other < limit {\n"
        "            break\n"
        "        }\n"
        "    }\n"
        "    count\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "bare loop declares counter each iteration",
        "loop_counter_declaration.blood",
        "fn spin(limit: u64) -> () {\n"
        "    loop {\n"
        "        let count = 0u64\n"
        "        assert count < limit\n"
        "        count += 1u64\n"
        "    }\n"
        "}\n",
        "loop-bound",
    )
    for assignment in ("=", "&="):
        expect_violation(
            f"bare loop resets counter each iteration with {assignment}",
            "loop_counter_assignment.blood",
            "fn spin(limit: u64) -> () {\n"
            "    let count = 0u64\n"
            "    loop {\n"
            f"        count {assignment} 0u64\n"
            "        assert count < limit\n"
            "        count += 1u64\n"
            "    }\n"
            "}\n",
            "loop-bound",
        )
    expect_violation(
        "bare loop destructures a new counter each iteration",
        "loop_counter_pattern.blood",
        "fn spin(limit: u64) -> () {\n"
        "    loop {\n"
        "        let (count, _) = (0u64, 0u64)\n"
        "        assert count < limit\n"
        "        count += 1u64\n"
        "    }\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "bare loop resets counter through an explicit mutable argument",
        "loop_counter_mut.blood",
        "fn reset(mut count: u64) -> () { count = 0u64 }\n"
        "fn spin(limit: u64) -> () {\n"
        "    let count = 0u64\n"
        "    loop {\n"
        "        reset(mut count)\n"
        "        assert count < limit\n"
        "        count += 1u64\n"
        "    }\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "bare loop cannot use inner loop's counter",
        "nested_loop.blood",
        "fn spin(limit: u64) -> () {\n"
        "    let count = 0u64\n"
        "    loop {\n"
        "        while count < limit {\n"
        "            assert count < limit\n"
        "            count += 1u64\n"
        "        }\n"
        "    }\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "predicate-only while",
        "while_serving.blood",
        "fn spin() -> () {\n"
        "    let serving = true\n"
        "    while serving {\n"
        "        serving = true\n"
        "    }\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "while compares a predicate to a boolean literal",
        "while_predicate_inequality.blood",
        "fn spin() -> () {\n"
        "    let serving = true\n"
        "    while (serving) != false {\n"
        "        serving = true\n"
        "    }\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "while true",
        "while_true.blood",
        "fn spin() -> u64 {\n"
        "    while true {\n"
        "        break\n"
        "    }\n"
        "    0\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "parenthesized while true",
        "while_true_parens.blood",
        "fn spin() -> u64 {\n"
        "    while (true) {\n"
        "        break\n"
        "    }\n"
        "    0\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "blood block comment",
        "block_comment.blood",
        "namespace bfuser.self_test\n"
        "/* Block comments are rejected. */\n"
        "fn ok() -> () {}\n",
        "block-comment",
    )
    expect_violation(
        "c recursion",
        "recursion.c",
        "static int recursive_c(int n) {\n"
        "    if (n <= 0) { return 0; }\n"
        "    return recursive_c(n - 1);\n"
        "}\n",
        "recursion",
    )
    expect_violation(
        "c same-file call cycle",
        "call_cycle.c",
        "static int second(void);\n"
        "static int first(void) { return second(); }\n"
        "static int second(void) { return first(); }\n",
        "recursion",
    )
    expect_violation(
        "c unbounded for",
        "unbounded_for.c",
        "int spin(void) {\n"
        "    for (;;) {\n"
        "        return 0;\n"
        "    }\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "c while one",
        "while_one.c",
        "int spin(void) {\n"
        "    while (1) {\n"
        "        return 0;\n"
        "    }\n"
        "    return 0;\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "c while with conditional counter update",
        "while_conditional.c",
        "int spin(int advance, int limit) {\n"
        "    int count = 0;\n"
        "    while (1) {\n"
        "        if (advance) count++;\n"
        "        if (count >= limit) break;\n"
        "    }\n"
        "    return count;\n"
        "}\n",
        "loop-bound",
    )
    expect_violation(
        "c line length",
        "long_line.c",
        "int long_line(void) {\n"
        '    const char *value = "xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx";\n'
        "    return value != 0;\n"
        "}\n",
        "line-length",
    )
    c_long_function = "int too_long(void) {\n" + ("    int value = 0;\n" * 69) + "    return 0;\n}\n"
    expect_violation("c function length", "long_fn.c", c_long_function, "function-length")

    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        (root / "native").mkdir()
        (root / "examples").mkdir()
        (root / "tests").mkdir()
        (root / "fixtures").mkdir()
        (root / ".blood").mkdir()
        (root / "a.blood").write_text("", encoding="utf-8")
        (root / "a_tests.blood").write_text("", encoding="utf-8")
        (root / "package.blood").write_text("", encoding="utf-8")
        (root / "workspace.blood").write_text("", encoding="utf-8")
        (root / "native" / "linux_writev.c").write_text("", encoding="utf-8")
        (root / "examples" / "example.blood").write_text("", encoding="utf-8")
        (root / "examples" / "example_tests.blood").write_text("", encoding="utf-8")
        (root / "examples" / "example_test.c").write_text("", encoding="utf-8")
        (root / "tests" / "helper.c").write_text("", encoding="utf-8")
        (root / "fixtures" / "sample.blood").write_text("", encoding="utf-8")
        (root / ".blood" / "generated.blood").write_text("", encoding="utf-8")
        selected = [path.relative_to(root).as_posix() for path in default_targets(root)]
        expected = ["a.blood", "native/linux_writev.c"]
        if selected != expected:
            failures.append(f"default targets: expected {expected}, got {selected}")
        selected = [path.relative_to(root).as_posix() for path in workspace_targets(root)]
        expected = [
            "a.blood", "examples/example.blood", "native/linux_writev.c",
            "package.blood", "workspace.blood",
        ]
        if selected != expected:
            failures.append(f"workspace targets: expected {expected}, got {selected}")

    if failures:
        for failure in failures:
            print(f"self-test failure: {failure}", file=sys.stderr)
        return 1
    print("tigerstyle self-test: passed")
    return 0


def main(argv: Optional[Sequence[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Check bfuser against mechanical TigerStyle rules."
    )
    parser.add_argument(
        "--self-test",
        action="store_true",
        help="Verify the checker detects violations and passes clean code.",
    )
    parser.add_argument(
        "--workspace",
        action="store_true",
        help="Check all non-test Blood and C sources, including examples and manifests.",
    )
    parser.add_argument(
        "--review",
        action="store_true",
        help="Also report compound conditions, repeated positional u64s, and discarded catches.",
    )
    parser.add_argument(
        "paths",
        nargs="*",
        help="Files to check (default: root library .blood files and native/linux_writev.c).",
    )
    args = parser.parse_args(argv)
    if args.self_test:
        if args.paths or args.workspace or args.review:
            parser.error("--self-test does not accept file paths or checking options")
        return run_self_test()
    if args.workspace and args.paths:
        parser.error("--workspace does not accept explicit file paths")

    repo_root = Path(__file__).resolve().parent.parent
    explicit = bool(args.paths)
    if explicit:
        targets = [Path(path) for path in args.paths]
    elif args.workspace:
        targets = workspace_targets(repo_root)
    else:
        targets = default_targets(repo_root)
    violations: List[Violation] = []
    blood_functions: List[BloodFunction] = []
    had_error = False
    for target in targets:
        if not target.is_file():
            print(f"check-tigerstyle: not a file: {target}", file=sys.stderr)
            had_error = True
            continue
        try:
            source = target.read_text(encoding="utf-8")
        except (OSError, UnicodeError) as error:
            print(f"check-tigerstyle: cannot read {target}: {error}", file=sys.stderr)
            had_error = True
            continue
        try:
            display = (
                target.resolve().relative_to(repo_root).as_posix()
                if not explicit
                else str(target)
            )
        except ValueError:
            display = str(target)
        if target.suffix == ".blood":
            findings, functions = check_blood_text(display, source, review=args.review)
            violations.extend(findings)
            blood_functions.extend(functions)
        elif target.suffix in (".c", ".h"):
            violations.extend(check_c_text(display, source, review=args.review))
        else:
            print(f"check-tigerstyle: unsupported file type: {target}", file=sys.stderr)
            had_error = True
    check_blood_recursion(blood_functions, violations)
    for violation in violations:
        print(violation.format())
    if had_error:
        return 2
    if violations:
        print(f"tigerstyle: {len(violations)} violation(s) found", file=sys.stderr)
        return 1
    print(f"tigerstyle: {len(targets)} file(s) clean")
    return 0


if __name__ == "__main__":
    sys.exit(main())
