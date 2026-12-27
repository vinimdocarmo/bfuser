#!/usr/bin/env bash
# Verify package.lock fields and repeat fetch/frozen-lock from a fresh cache.
# Never rewrites package.lock: lock generation is lock.sh.
set -euo pipefail

CANONICAL_URL="https://github.com/vinimdocarmo/bfuser.git"
CAPS_LINE="[.Env, .Fs, .Process, .Stdio]"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

usage() {
    cat >&2 <<'EOF'
usage: verify-lock.sh --tag vX.Y.Z | --rev <40-lower-hex> [--local-fixture-url FILE_URL]

--local-fixture-url is only for disposable local file:// fixture validation and
never counts as canonical release evidence.
EOF
}

selector_kind=""
selector_value=""
expected_url="$CANONICAL_URL"
local_fixture=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        --tag)
            [ "$#" -ge 2 ] || { usage; exit 2; }
            [ -z "$selector_kind" ] || { echo "verify-lock.sh: choose either --tag or --rev, not both" >&2; exit 2; }
            selector_kind=tag
            selector_value=$2
            shift 2
            ;;
        --rev)
            [ "$#" -ge 2 ] || { usage; exit 2; }
            [ -z "$selector_kind" ] || { echo "verify-lock.sh: choose either --tag or --rev, not both" >&2; exit 2; }
            selector_kind=rev
            selector_value=$2
            shift 2
            ;;
        --local-fixture-url)
            [ "$#" -ge 2 ] || { usage; exit 2; }
            case "$2" in
                file://*) ;;
                *)
                    echo "verify-lock.sh: --local-fixture-url must start with file://" >&2
                    exit 2
                    ;;
            esac
            expected_url=$2
            local_fixture=1
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "verify-lock.sh: unknown argument: $1" >&2
            usage
            exit 2
            ;;
    esac
done

if [ -z "$selector_kind" ]; then
    echo "verify-lock.sh: supply --tag vX.Y.Z or --rev <40-lower-hex>" >&2
    usage
    exit 2
fi

case "$selector_kind" in
    tag)
        [[ "$selector_value" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || {
            echo "verify-lock.sh: tag must be an exact semver tag vX.Y.Z: $selector_value" >&2
            exit 2
        }
        ;;
    rev)
        [[ "$selector_value" =~ ^[0-9a-f]{40}$ ]] || {
            echo "verify-lock.sh: rev must be a 40-character lowercase hex commit ID: $selector_value" >&2
            exit 2
        }
        ;;
esac

cd "$DIR"

fail() {
    echo "verify-lock.sh: $*" >&2
    exit 1
}

[ -f package.blood ] || fail "package.blood is missing"
[ -f package.lock ] || fail "package.lock is missing; run ./lock.sh first"
command -v blood >/dev/null 2>&1 || fail "blood is not on PATH"
command -v git >/dev/null 2>&1 || fail "git is not on PATH"

if [ "$local_fixture" -eq 1 ]; then
    echo "verify-lock.sh: LOCAL NON-RELEASE FIXTURE MODE ($expected_url)" >&2
fi

manifest_url="$(awk '
    /^[[:space:]]*url:[[:space:]]*"/ {
        line=$0
        sub(/^[[:space:]]*url:[[:space:]]*"/, "", line)
        sub(/".*$/, "", line)
        print line
        exit
    }' package.blood)"
[ "$manifest_url" = "$expected_url" ] || fail "manifest url is '$manifest_url', expected '$expected_url'"

if [ "$selector_kind" = "tag" ]; then
    grep -Fq "tag: \"$selector_value\"" package.blood || fail "manifest does not contain tag: \"$selector_value\""
    if grep -qE '^[[:space:]]+rev:[[:space:]]*"' package.blood; then
        fail "manifest must not also contain rev"
    fi
else
    grep -Fq "rev: \"$selector_value\"" package.blood || fail "manifest does not contain rev: \"$selector_value\""
    if grep -qE '^[[:space:]]+tag:[[:space:]]*"' package.blood; then
        fail "manifest must not also contain tag"
    fi
fi

lock_count="$(grep -c 'LockedDep {' package.lock || true)"
[ "$lock_count" -eq 1 ] || fail "expected exactly one LockedDep in package.lock, found $lock_count"

lock_field() {
    awk -v key="$1" '
        {
            line=$0
            sub(/^[[:space:]]*/, "", line)
            if (index(line, key ":") == 1) {
                sub("^" key ":", "", line)
                sub(/^[[:space:]]*/, "", line)
                if (substr(line, 1, 1) == "\"") {
                    sub(/^"/, "", line)
                    sub(/"$/, "", line)
                }
                print line
                exit
            }
        }' package.lock
}

name="$(lock_field name)"
url="$(lock_field url)"
ref="$(lock_field ref)"
version="$(lock_field version)"
commit="$(lock_field commit)"
hash="$(lock_field hash)"
caps="$(lock_field caps)"
allow_ffi="$(lock_field allow_ffi)"

[ "$name" = "bfuser" ] || fail "lock name is '$name'"
[ "$url" = "$expected_url" ] || fail "lock url is '$url', expected '$expected_url'"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([+-][0-9A-Za-z.-]+)?$ ]] || fail "lock version is not semver: '$version'"
[[ "$commit" =~ ^[0-9a-f]{40}$ ]] || fail "lock commit is not a 40-character lowercase hex SHA-1: '$commit'"
[[ "$hash" =~ ^blake3:[0-9a-f]{64}$ ]] || fail "lock hash is not blake3 followed by 64 lowercase hex digits: '$hash'"
[ "$caps" = "$CAPS_LINE" ] || fail "lock caps are '$caps', expected only needed '$CAPS_LINE'"
[ "$allow_ffi" = "true" ] || fail "lock allow_ffi is '$allow_ffi', expected true"

ref_present="$(grep -cE '^[[:space:]]+ref:' package.lock || true)"
if [ "$selector_kind" = "tag" ]; then
    [ "$ref" = "refs/tags/$selector_value" ] || fail "lock ref is '$ref', expected 'refs/tags/$selector_value'"
else
    [ "$ref_present" -eq 0 ] || fail "commit pin lock must not have a ref field"
    [ "$commit" = "$selector_value" ] || fail "lock commit '$commit' does not match pinned rev '$selector_value'"
fi

if [ "$selector_kind" = "tag" ]; then
    refs="$(git ls-remote "$expected_url" "refs/tags/$selector_value" "refs/tags/$selector_value^{}" 2>&1)" || fail "cannot resolve tag $selector_value from $expected_url: $refs"
    tag_commit="$(printf '%s\n' "$refs" | awk -v tag="refs/tags/$selector_value^{}" '$2 == tag { print $1; exit }')"
    if [ -z "$tag_commit" ]; then
        tag_commit="$(printf '%s\n' "$refs" | awk -v tag="refs/tags/$selector_value" '$2 == tag { print $1; exit }')"
    fi
    [ -n "$tag_commit" ] || fail "tag $selector_value did not resolve to a commit"
    [ "$tag_commit" = "$commit" ] || fail "lock commit '$commit' does not match tag $selector_value commit '$tag_commit'"
fi

work_dir="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-consumer-verify.XXXXXX")"
cache="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-consumer-verify-cache.XXXXXX")"
cleanup() {
    rm -rf "$work_dir" "$cache"
}
trap cleanup EXIT

cp package.lock "$work_dir/lock.before"

export BLOOD_PKG_CACHE="$cache"
blood pkg fetch
blood --frozen pkg lock
cmp -s "$work_dir/lock.before" package.lock || fail "--frozen pkg lock changed package.lock"
info="$(blood pkg info bfuser)"
info_version="$(printf '%s\n' "$info" | awk 'NR == 1 && $1 == "bfuser" { print $2 }')"
[ "$info_version" = "$version" ] || fail "pkg info version '$info_version' does not match lock version '$version'"
case "$info" in
    *"${commit:0:12}"*) ;;
    *) fail "pkg info does not report locked commit ${commit:0:12}" ;;
esac
case "$info" in
    *"$hash"*) ;;
    *) fail "pkg info does not report locked hash $hash" ;;
esac

echo "verify-lock.sh: verified $selector_kind $selector_value lock $commit $hash" >&2
