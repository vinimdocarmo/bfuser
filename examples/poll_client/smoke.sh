#!/usr/bin/env bash
# Linux poll(2) smoke for the poll_client runner using sixteen temporary regular
# files in the current directory. The real /dev/fuse poll server integration is
# exercised by examples/poll/smoke.sh.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-poll-client-smoke.XXXXXX")"
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
BIN="$TMP_ROOT/bfuser-example-poll-client"
OUT="$TMP_ROOT/client.out"
ERR="$TMP_ROOT/client.err"
cleanup() {
    rm -rf "$TMP_ROOT"
}
trap cleanup EXIT

if [ "$(uname -s)" != "Linux" ]; then
    echo "smoke: requires Linux" >&2
    exit 1
fi

(cd "$REPO_ROOT" && blood build bfuser_example_poll_client.main -o "$BIN") >/dev/null
mkdir "$TMP_ROOT/cwd"
for name in 0 1 2 3 4 5 6 7 8 9 A B C D E F; do
    : > "$TMP_ROOT/cwd/$name"
done
if ! (cd "$TMP_ROOT/cwd" && timeout 10 "$BIN") >"$OUT" 2>"$ERR"; then
    echo "smoke: poll_client failed" >&2
    cat "$ERR" >&2 || true
    exit 1
fi
line_count="$(wc -l < "$OUT" | tr -d ' ')"
if [ "$line_count" != "16" ]; then
    echo "smoke: poll_client printed $line_count lines, expected 16" >&2
    cat "$OUT" >&2 || true
    exit 1
fi
expected="$(for name in 0 1 2 3 4 5 6 7 8 9 A B C D E F; do printf '%s:00 ' "$name"; done)"
line="$(head -n 1 "$OUT")"
if [ "$line" != "$expected" ]; then
    echo "smoke: unexpected poll_client output" >&2
    cat "$OUT" >&2 || true
    exit 1
fi
echo "poll_client smoke passed: 16 regular-file slots polled and read in nonblocking mode"
