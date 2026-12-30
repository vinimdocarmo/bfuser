#!/usr/bin/env python3
"""Turn a mount-free Blood run into row-level parity evidence.

The mapping file (`scripts/parity/mount-free-map.tsv`) assigns mount-free test
selectors to every capability row in the parity matrix. The script validates the
mapping against the matrix and the test run, writes a per-row TSV and Markdown
summary, and exits non-zero when any selected test failed, was skipped, was
unavailable, or was served from a cached verdict.

A row is only marked `pass` when every mapped test executed and passed on this
target. Skipped, unavailable, cached, and missing tests never count as a pass.
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Dict, List, Optional, Sequence, Tuple

MATRIX_FILES = (
    "docs/parity/callbacks.md",
    "docs/parity/protocol.md",
    "docs/parity/session-mount.md",
)
ROW_ID = re.compile(r"^\|\s*((?:CB|PR|PV|SM)-\d+)\s*\|")
DEFAULT_MAP = Path("scripts/parity/mount-free-map.tsv")
PASS = "pass"
FAIL = "fail"
SKIPPED = "skipped"
UNAVAILABLE = "unavailable"
PENDING = "pending"
CACHED = "cached"


@dataclass(frozen=True)
class TestOutcome:
    name: str
    path: str
    status: str
    detail: str


def parse_matrix_ids(root: Path) -> List[str]:
    ids: List[str] = []
    for rel in MATRIX_FILES:
        path = root / rel
        if not path.is_file():
            raise SystemExit(f"missing matrix document: {path}")
        for line in path.read_text().splitlines():
            match = ROW_ID.match(line)
            if match:
                ids.append(match.group(1))
    if not ids:
        raise SystemExit("no capability IDs found in parity matrix documents")
    return ids


def load_mapping(path: Path) -> Dict[str, List[str]]:
    mapping: Dict[str, List[str]] = {}
    for line_number, raw in enumerate(path.read_text().splitlines(), start=1):
        if not raw.strip() or raw.startswith("id\t"):
            continue
        if "\t" not in raw:
            raise SystemExit(f"{path}:{line_number}: expected id<TAB>tests")
        row_id, selectors = raw.split("\t", 1)
        row_id = row_id.strip()
        if row_id in mapping:
            raise SystemExit(f"{path}:{line_number}: duplicate row ID {row_id}")
        parsed = [part.strip() for part in selectors.split(";") if part.strip()]
        for selector in parsed:
            if "::" not in selector:
                raise SystemExit(
                    f"{path}:{line_number}: selector must be path::title, got {selector!r}"
                )
        mapping[row_id] = parsed
    return mapping


def choose_status(choice: dict) -> TestOutcome:
    name = str(choice.get("name", ""))
    path = str(choice.get("path", ""))
    observation = choice.get("observation") or {}
    stop = str(observation.get("stop", ""))
    detail = str(observation.get("detail", ""))
    refusal = str(choice.get("refusal", ""))
    if choice.get("cached"):
        return TestOutcome(name, path, CACHED, "cached verdict; not executed in this run")
    if refusal:
        return TestOutcome(name, path, UNAVAILABLE, refusal)
    if stop == "Complete":
        return TestOutcome(name, path, PASS, "")
    if stop == "Failed":
        return TestOutcome(name, path, FAIL, detail.strip())
    if stop == "Skipped":
        return TestOutcome(name, path, SKIPPED, detail.strip())
    return TestOutcome(name, path, UNAVAILABLE, f"unexpected observation stop={stop!r} {detail}".strip())


def load_results(path: Path) -> Tuple[dict, List[TestOutcome]]:
    data = json.loads(path.read_text())
    choices = data.get("choices")
    if not isinstance(choices, list):
        raise SystemExit(f"{path}: missing choices list")
    outcomes = [choose_status(choice) for choice in choices]
    computed = {
        PASS: sum(1 for item in outcomes if item.status == PASS),
        FAIL: sum(1 for item in outcomes if item.status == FAIL),
        SKIPPED: sum(1 for item in outcomes if item.status == SKIPPED),
        UNAVAILABLE: sum(1 for item in outcomes if item.status == UNAVAILABLE),
        CACHED: sum(1 for item in outcomes if item.status == CACHED),
    }
    if FAIL in data and int(data[FAIL]) != computed[FAIL]:
        raise SystemExit(
            f"{path}: top-level failed={data[FAIL]} does not match choices ({computed[FAIL]})"
        )
    if computed[CACHED]:
        raise SystemExit(f"{path}: run reused cached verdicts; rerun with BLOOD_NO_VERDICT_CACHE=1")
    return data, outcomes


def resolve_selector(selector: str, outcomes: Sequence[TestOutcome]) -> TestOutcome:
    rel_path, title = selector.split("::", 1)
    matches = [
        item
        for item in outcomes
        if item.path == rel_path and (item.name == title or item.name.endswith("." + title))
    ]
    if not matches:
        raise SystemExit(f"mapping selects missing mount-free test: {selector}")
    if len(matches) > 1:
        raise SystemExit(f"mapping selector is ambiguous: {selector} -> {[m.name for m in matches]}")
    return matches[0]


def aggregate(statuses: Sequence[str]) -> str:
    if not statuses:
        return PENDING
    if FAIL in statuses:
        return FAIL
    if UNAVAILABLE in statuses or CACHED in statuses:
        return UNAVAILABLE
    if SKIPPED in statuses:
        return SKIPPED
    if all(status == PASS for status in statuses):
        return PASS
    return UNAVAILABLE


def write_tsv(
    path: Path,
    ids: Sequence[str],
    rows: Dict[str, dict],
) -> None:
    header = (
        "capability_id\tbuild_api\tdeterministic_protocol\t"
        "tests_total\ttests_passed\ttests_failed\ttests_skipped\ttests_unavailable\ttests\n"
    )
    lines = [header]
    for row_id in ids:
        row = rows[row_id]
        tests = "; ".join(selector for selector in row["selectors"])
        lines.append(
            f"{row_id}\t{row['build_api']}\t{row['deterministic_protocol']}\t"
            f"{row['tests_total']}\t{row['tests_passed']}\t{row['tests_failed']}\t"
            f"{row['tests_skipped']}\t{row['tests_unavailable']}\t{tests}\n"
        )
    path.write_text("".join(lines))


def write_row_markdown(
    path: Path,
    ids: Sequence[str],
    rows: Dict[str, dict],
) -> None:
    lines = [
        "# Row-level results",
        "",
        "| Capability ID | Build and API | Deterministic protocol | Mapped tests |",
        "| --- | --- | --- | --- |",
    ]
    for row_id in ids:
        row = rows[row_id]
        tests = "<br>".join(row["test_labels"]) or "none"
        lines.append(
            f"| {row_id} | {row['build_api']} | {row['deterministic_protocol']} "
            f"({row['tests_passed']}/{row['tests_total']}) | {tests} |"
        )
    lines.append("")
    path.write_text("\n".join(lines))


def write_summary(
    path: Path,
    args: argparse.Namespace,
    ids: Sequence[str],
    rows: Dict[str, dict],
    data: dict,
    outcomes: Sequence[TestOutcome],
) -> List[str]:
    row_pass = sum(1 for row in rows.values() if row["deterministic_protocol"] == PASS)
    row_fail = sum(1 for row in rows.values() if row["deterministic_protocol"] == FAIL)
    row_skipped = sum(1 for row in rows.values() if row["deterministic_protocol"] == SKIPPED)
    row_unavailable = sum(1 for row in rows.values() if row["deterministic_protocol"] == UNAVAILABLE)
    verdict_passed = sum(1 for item in outcomes if item.status == PASS)
    verdict_failed = sum(1 for item in outcomes if item.status == FAIL)
    verdict_skipped = sum(1 for item in outcomes if item.status == SKIPPED)
    verdict_unavailable = sum(1 for item in outcomes if item.status == UNAVAILABLE)
    verdict_cached = sum(1 for item in outcomes if item.status == CACHED)
    lines = [
        f"# Mount-free parity evidence ({args.target})",
        "",
        f"- Revision: `{args.revision}`",
        f"- Blood version: `{args.blood_version}`",
        f"- Runner: `{args.runner}`",
        f"- Target: `{args.target}`",
        f"- Kernel: `{args.kernel}`",
        f"- libc: `{args.libc}`",
        f"- Blood check: `{args.blood_check_result}`",
        f"- Blood lint: `{args.blood_lint_result}`",
        f"- Row-level test mapping: {args.map_file}",
        f"- Matrix rows: {len(ids)} (deterministic protocol pass={row_pass}, "
        f"fail={row_fail}, skipped={row_skipped}, unavailable={row_unavailable})",
        f"- Selected tests: picked={data.get('picked')} executed={data.get('executed')} "
        f"passed={data.get('passed')} failed={data.get('failed')} "
        f"skipped={data.get('skipped')} refused={data.get('refused')} cached={data.get('cached')} "
        f"target-exclusions={len(data.get('exclusions') or [])}",
        f"- Per-test verdicts: pass={verdict_passed} fail={verdict_failed} "
        f"skipped={verdict_skipped} unavailable={verdict_unavailable} cached={verdict_cached}",
    ]
    if args.job_url:
        lines.append(f"- Job: {args.job_url}")
    lines.extend(["", "Skipped and unavailable tests never count as a pass.", ""])

    problems = []
    if args.blood_check_result != PASS:
        problems.append(f"blood check result is {args.blood_check_result}")
    if not data.get("ok"):
        problems.append("blood test JSON reports ok=false")
    for item in outcomes:
        if item.status != PASS:
            problems.append(f"{item.status}: {item.name} ({item.path}) {item.detail}".strip())
    for row_id in ids:
        row = rows[row_id]
        if row["deterministic_protocol"] != PASS:
            problems.append(
                f"{row_id} deterministic protocol is {row['deterministic_protocol']} "
                f"({row['tests_passed']}/{row['tests_total']} passed)"
            )
    if problems:
        lines.append("## Problems")
        lines.append("")
        for problem in problems[:80]:
            lines.append(f"- {problem}")
        if len(problems) > 80:
            lines.append(f"- ... and {len(problems) - 80} more")
        lines.append("")
    path.write_text("\n".join(lines))
    return problems


def write_metadata(path: Path, args: argparse.Namespace, data: dict) -> None:
    lines = [
        f"target={args.target}",
        f"runner={args.runner}",
        f"revision={args.revision}",
        f"blood_version={args.blood_version}",
        f"kernel={args.kernel}",
        f"libc={args.libc}",
        f"blood_check_result={args.blood_check_result}",
        f"blood_lint_result={args.blood_lint_result}",
        f"command={args.command}",
        f"started_at={args.started_at}",
        f"picked={data.get('picked')}",
        f"executed={data.get('executed')}",
        f"passed={data.get('passed')}",
        f"failed={data.get('failed')}",
        f"skipped={data.get('skipped')}",
        f"refused={data.get('refused')}",
        f"cached={data.get('cached')}",
        f"ok={data.get('ok')}",
    ]
    path.write_text("\n".join(lines) + "\n")


def parse_args(argv: Optional[Sequence[str]] = None) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", default=".", help="repository root")
    parser.add_argument("--map", dest="map_file", default=str(DEFAULT_MAP))
    parser.add_argument("--json", required=True, help="blood test --format=json output")
    parser.add_argument("--out-dir", required=True)
    parser.add_argument("--target", required=True, choices=("linux-x64", "linux-arm64"))
    parser.add_argument("--revision", required=True)
    parser.add_argument("--blood-version", default="0.0.27")
    parser.add_argument("--runner", default="unknown")
    parser.add_argument("--kernel", default="unknown")
    parser.add_argument("--libc", default="unknown")
    parser.add_argument("--blood-check-result", default=PASS)
    parser.add_argument("--blood-lint-result", default="unknown")
    parser.add_argument("--command", default="blood test --skip-tag live --format=json")
    parser.add_argument("--started-at", default="unknown")
    parser.add_argument("--job-url", default="")
    return parser.parse_args(argv)


def main(argv: Optional[Sequence[str]] = None) -> int:
    args = parse_args(argv)
    root = Path(args.root)
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    map_path = Path(args.map_file)
    if not map_path.is_absolute():
        map_path = root / map_path

    ids = parse_matrix_ids(root)
    mapping = load_mapping(map_path)
    missing = [row_id for row_id in ids if row_id not in mapping]
    extra = [row_id for row_id in mapping if row_id not in ids]
    if missing or extra:
        raise SystemExit(
            f"mapping mismatch with matrix: missing={missing} extra={extra}"
        )

    data, outcomes = load_results(Path(args.json))
    rows: Dict[str, dict] = {}
    for row_id in ids:
        selectors = mapping[row_id]
        resolved = [resolve_selector(selector, outcomes) for selector in selectors]
        statuses = [item.status for item in resolved]
        rows[row_id] = {
            "build_api": args.blood_check_result,
            "deterministic_protocol": aggregate(statuses),
            "tests_total": len(resolved),
            "tests_passed": statuses.count(PASS),
            "tests_failed": statuses.count(FAIL),
            "tests_skipped": statuses.count(SKIPPED),
            "tests_unavailable": statuses.count(UNAVAILABLE) + statuses.count(CACHED),
            "selectors": selectors,
            "test_labels": [selector.split("::", 1)[1] for selector in selectors],
        }

    write_tsv(out_dir / "row-results.tsv", ids, rows)
    write_row_markdown(out_dir / "row-results.md", ids, rows)
    problems = write_summary(out_dir / "summary.md", args, ids, rows, data, outcomes)
    write_metadata(out_dir / "metadata.txt", args, data)
    if problems:
        print(f"mount-free parity evidence recorded failures: {problems[0]}", file=sys.stderr)
        return 1
    print(
        f"mount-free parity evidence: target={args.target} rows={len(ids)} "
        f"tests={data.get('passed')}/{data.get('picked')} passed"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
