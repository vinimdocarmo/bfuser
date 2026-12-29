#!/usr/bin/env python3
"""Check bfuser against the mechanical subset of TigerBeetle's TigerStyle rules.

The authoritative guide is docs/tigerstyle.md. Mechanical checks:

* line length <= 100 columns (all targets);
* function length <= 70 lines, measured from the line declaring ``fn`` (or the
  C return-type/declaration line) through the closing ``}`` line inclusive;
* no direct recursion;
* explicit loop bounds: ``for`` loops and bounded ``while`` conditions pass;
  bare ``loop {`` and constant-true ``while`` loops (``while true`` in Blood,
  ``while (1)``/``while (true)``/``for (;;)`` in C) must carry both a counter
  increment and an explicit bound comparison guarded by ``assert`` or ``break``;
* no ``/* */`` block comments in ``.blood`` files (Blood accepts only ``//``
  and ``///``).

With no paths, the checker selects the root non-test library ``.blood`` files
(``*_tests.blood``, ``package.blood``, and ``workspace.blood`` are excluded)
plus ``native/linux_writev.c``. Pass explicit paths to check a subset.
"""

from __future__ import annotations

import argparse
import bisect
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from pathlib import Path
from typing import List, Optional, Sequence, Tuple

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
    name_parts: Tuple[str, ...]
    first_param: Optional[str]
    fn_token: Token
    body_tokens: List[Token]
    end_line: int

    @property
    def name(self) -> str:
        return ".".join(self.name_parts)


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
                index = length if close == -1 else close + 3
                continue
            if source.startswith('r"', index):
                close = source.find('"', index + 2)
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
            index = length if close == -1 else close + 3
            continue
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


def is_constant_true(tokens: Sequence[Token]) -> bool:
    stripped = strip_outer_parens(tokens)
    if len(stripped) != 1:
        return False
    token = stripped[0]
    if token.kind == "ident":
        return token.text in ("true", "TRUE")
    if token.kind == "number":
        return token.text.rstrip("uUlL") == "1"
    return False


def increment_counters(tokens: Sequence[Token]) -> List[str]:
    """Return identifiers that the loop body increments or decrements."""
    counters: List[str] = []
    for index, token in enumerate(tokens):
        previous = tokens[index - 1] if index > 0 else None
        following = tokens[index + 1] if index + 1 < len(tokens) else None
        if token.text in ("+=", "-="):
            if previous is not None and previous.kind == "ident":
                counters.append(previous.text)
            continue
        if token.text in ("++", "--"):
            if previous is not None and previous.kind == "ident":
                counters.append(previous.text)
            elif following is not None and following.kind == "ident":
                counters.append(following.text)
    return counters


def guard_condition_tokens(tokens: Sequence[Token], index: int) -> Sequence[Token]:
    """Collect the condition expression following an assert or if token."""
    line = tokens[index].line
    condition: List[Token] = []
    for cursor in range(index + 1, len(tokens)):
        token = tokens[cursor]
        if token.line != line:
            break
        if token.text in ("{", ";", "}", "break"):
            break
        condition.append(token)
    return condition


def bounded_counter_conditions(tokens: Sequence[Token]) -> List[Sequence[Token]]:
    """Collect assert conditions and if conditions whose branch breaks."""
    conditions: List[Sequence[Token]] = []
    for index, token in enumerate(tokens):
        if token.kind != "ident":
            continue
        if token.text == "assert":
            conditions.append(guard_condition_tokens(tokens, index))
        elif token.text == "if":
            condition = guard_condition_tokens(tokens, index)
            if not condition:
                continue
            has_break = False
            depth = 0
            for cursor in range(index + 1, len(tokens)):
                text = tokens[cursor].text
                if text == "{":
                    depth += 1
                    continue
                if text == "}":
                    if depth == 0:
                        break
                    depth -= 1
                    if depth == 0:
                        break
                    continue
                if depth > 0 and text == "break":
                    has_break = True
                    break
                if depth == 0 and text == ";":
                    break
            if has_break:
                conditions.append(condition)
    return conditions


def has_loop_bound_evidence(tokens: Sequence[Token]) -> bool:
    """Require an incremented counter used in an assert or if/break bound."""
    counters = increment_counters(tokens)
    if not counters:
        return False
    for condition in bounded_counter_conditions(tokens):
        has_comparison = any(token.text in ("<", "<=", ">", ">=") for token in condition)
        if not has_comparison:
            continue
        for token in condition:
            if token.kind == "ident" and token.text in counters:
                return True
    return False


def extract_first_param(tokens: Sequence[Token]) -> Optional[str]:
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
            cursor = index - 1
            while cursor >= 0 and tokens[cursor].kind != "ident":
                cursor -= 1
            if cursor >= 0 and tokens[cursor].text not in ("mut", "move"):
                return tokens[cursor].text
            return None
    return None


def parse_blood_functions(path: str, tokens: Sequence[Token], violations: List[Violation]) -> List[BloodFunction]:
    functions: List[BloodFunction] = []
    index = 0
    while index < len(tokens):
        token = tokens[index]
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
        if cursor < len(tokens) and tokens[cursor].text == "(":
            close_paren = find_matching(tokens, cursor, "(", ")")
            if close_paren is not None:
                first_param = extract_first_param(tokens[cursor + 1 : close_paren])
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
            if text in (";", "="):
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
            name_parts=tuple(parts),
            first_param=first_param,
            fn_token=token,
            body_tokens=body_tokens,
            end_line=end_line,
        )
        functions.append(function)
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


def detect_recursion(function_name: str, function: BloodFunction, path: str, violations: List[Violation]) -> None:
    simple_name = function.name_parts[-1]
    is_method = len(function.name_parts) > 1
    owner = function.name_parts[-2] if is_method else None
    body = function.body_tokens
    for index, token in enumerate(body):
        if token.kind != "ident":
            continue
        if index + 1 >= len(body) or body[index + 1].text != "(":
            continue
        previous = body[index - 1] if index > 0 else None
        before_previous = body[index - 2] if index > 1 else None
        recursive = False
        if not is_method:
            if token.text == simple_name and (previous is None or previous.text != "."):
                recursive = True
        else:
            if token.text == simple_name:
                if previous is not None and previous.text == ".":
                    if (
                        before_previous is not None
                        and before_previous.kind == "ident"
                        and before_previous.text in (owner, function.first_param)
                    ):
                        recursive = True
                else:
                    recursive = True
        if recursive:
            violations.append(
                Violation(
                    path,
                    token.line,
                    token.column,
                    "recursion",
                    f"function '{function_name}' calls itself directly",
                )
            )
            return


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
                        "bare `loop` lacks an explicit counter and bound assertion; use `loop (index: ...)` or a bounded loop",
                    )
                )
        elif token.text == "while":
            body_open = find_loop_body_open(tokens, index + 1)
            if body_open is None:
                continue
            condition = tokens[index + 1 : body_open]
            if not is_constant_true(condition):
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
                        "`while true` lacks an explicit counter and bound assertion; express the bound in the condition or assert it",
                    )
                )


def check_blood_text(path: str, source: str) -> List[Violation]:
    violations = check_line_lengths(path, source)
    tokens, lexer_violations = tokenize_blood(path, source)
    violations.extend(lexer_violations)
    functions = parse_blood_functions(path, tokens, violations)
    for function in functions:
        detect_recursion(function.name, function, path, violations)
    check_blood_loops(path, tokens, violations)
    return violations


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
                        for call_index, call in enumerate(body_tokens):
                            if (
                                call.kind == "ident"
                                and call.text == function.name
                                and call_index + 1 < len(body_tokens)
                                and body_tokens[call_index + 1].text == "("
                            ):
                                violations.append(
                                    Violation(
                                        path,
                                        call.line,
                                        call.column,
                                        "recursion",
                                        f"function '{function.name}' calls itself directly",
                                    )
                                )
                                break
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
            if condition and not is_constant_true(condition):
                continue
            body_open = close_paren + 1 if close_paren + 1 < len(tokens) and tokens[close_paren + 1].text == "{" else None
            if body_open is None:
                body: Sequence[Token] = []
            else:
                close_brace = find_matching(tokens, body_open, "{", "}")
                body = tokens[body_open + 1 : close_brace] if close_brace is not None else tokens[body_open + 1 :]
            if not has_loop_bound_evidence(body):
                violations.append(
                    Violation(
                        path,
                        token.line,
                        token.column,
                        "loop-bound",
                        "unbounded `for` loop lacks an explicit condition; add a bound or assert a bounded counter",
                    )
                )
        elif token.text == "while":
            if index + 1 >= len(tokens) or tokens[index + 1].text != "(":
                continue
            close_paren = find_matching(tokens, index + 1, "(", ")")
            if close_paren is None:
                continue
            if close_paren + 1 < len(tokens) and tokens[close_paren + 1].text == ";":
                continue
            condition = tokens[index + 2 : close_paren]
            if not is_constant_true(condition):
                continue
            body_open = close_paren + 1 if close_paren + 1 < len(tokens) and tokens[close_paren + 1].text == "{" else None
            if body_open is None:
                body = []
            else:
                close_brace = find_matching(tokens, body_open, "{", "}")
                body = tokens[body_open + 1 : close_brace] if close_brace is not None else tokens[body_open + 1 :]
            if not has_loop_bound_evidence(body):
                violations.append(
                    Violation(
                        path,
                        token.line,
                        token.column,
                        "loop-bound",
                        "constant-true `while` loop lacks an explicit bound/counter; use a bounded condition or assert a counter",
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
                tail_close = find_matching(tokens, tail + 1, "(", ")")
                if tail_close is not None:
                    condition = tokens[tail + 2 : tail_close]
                    if is_constant_true(condition):
                        body = tokens[body_open + 1 : close_brace]
                        if not has_loop_bound_evidence(body):
                            violations.append(
                                Violation(
                                    path,
                                    token.line,
                                    token.column,
                                    "loop-bound",
                                    "constant-true `do` loop lacks an explicit bound/counter; add a bounded condition or assert a counter",
                                )
                            )


def check_c_text(path: str, source: str) -> List[Violation]:
    violations = check_line_lengths(path, source)
    tokens = tokenize_c(source)
    parse_c_functions(path, tokens, violations)
    check_c_loops(path, tokens, violations)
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

    def expect_clean(name: str, filename: str, content: str) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / filename
            target.write_text(content, encoding="utf-8")
            result = invoke(str(target))
            if result.returncode != 0:
                failures.append(
                    f"{name}: expected exit 0, got {result.returncode}: {result.stdout}{result.stderr}"
                )

    def expect_violation(name: str, filename: str, content: str, rule: str) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            target = Path(tmp) / filename
            target.write_text(content, encoding="utf-8")
            result = invoke(str(target))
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

pub fn clean_caller() -> u64 {
    clean_helper(2)
}

pub fn init() -> () {
    Other.init()
}
"""
    clean_blood += "\nfn exactly_seventy_lines() -> () {\n"
    clean_blood += "    let value = 0\n" * 68
    clean_blood += "}\n"
    expect_clean("clean blood", "clean.blood", clean_blood)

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
        (root / "a.blood").write_text("", encoding="utf-8")
        (root / "a_tests.blood").write_text("", encoding="utf-8")
        (root / "package.blood").write_text("", encoding="utf-8")
        (root / "workspace.blood").write_text("", encoding="utf-8")
        (root / "native" / "linux_writev.c").write_text("", encoding="utf-8")
        (root / "examples" / "example.blood").write_text("", encoding="utf-8")
        selected = [path.relative_to(root).as_posix() for path in default_targets(root)]
        expected = ["a.blood", "native/linux_writev.c"]
        if selected != expected:
            failures.append(f"default targets: expected {expected}, got {selected}")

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
        "paths",
        nargs="*",
        help="Files to check (default: root library .blood files and native/linux_writev.c).",
    )
    args = parser.parse_args(argv)
    if args.self_test:
        if args.paths:
            parser.error("--self-test does not accept file paths")
        return run_self_test()

    repo_root = Path(__file__).resolve().parent.parent
    explicit = bool(args.paths)
    targets = [Path(path) for path in args.paths] if explicit else default_targets(repo_root)
    violations: List[Violation] = []
    had_error = False
    for target in targets:
        if not target.is_file():
            print(f"check-tigerstyle: not a file: {target}", file=sys.stderr)
            had_error = True
            continue
        try:
            source = target.read_text(encoding="utf-8")
        except OSError as error:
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
            violations.extend(check_blood_text(display, source))
        elif target.suffix in (".c", ".h"):
            violations.extend(check_c_text(display, source))
        else:
            print(f"check-tigerstyle: unsupported file type: {target}", file=sys.stderr)
            had_error = True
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
