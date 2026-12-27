#!/usr/bin/env bash
# Generate package.lock for a materialized fetched-consumer project.
# This is the lock-generation step. Use verify-lock.sh for verification.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
if [ "$#" -ne 0 ]; then
    echo "usage: lock.sh" >&2
    exit 2
fi
cd "$DIR"

if [ -f package.lock ]; then
    echo "lock.sh: package.lock already exists; remove it before regenerating, then use verify-lock.sh" >&2
    exit 1
fi
if ! command -v blood >/dev/null 2>&1; then
    echo "lock.sh: blood is not on PATH" >&2
    exit 1
fi

cache="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-consumer-lock-cache.XXXXXX")"
cleanup() {
    rm -rf "$cache"
}
trap cleanup EXIT

export BLOOD_PKG_CACHE="$cache"
blood pkg lock
if [ ! -s package.lock ]; then
    echo "lock.sh: blood pkg lock did not create package.lock" >&2
    exit 1
fi
echo "lock.sh: generated package.lock" >&2
