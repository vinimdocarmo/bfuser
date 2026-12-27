#!/usr/bin/env bash
# Materialize a standalone Blood v0.0.25 consumer of the canonical bfuser
# repository outside any bfuser checkout.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

usage() {
    cat >&2 <<'EOF'
usage: materialize.sh --tag vX.Y.Z | --rev <40-lower-hex> [--dest DIR]

Creates a standalone consumer package using the canonical HTTPS bfuser Git
source. DIR must be outside every bfuser checkout and is created when absent.
When --dest is omitted, a temporary directory outside the checkout is used.
The destination path is printed on stdout.
EOF
}

selector_kind=""
selector_value=""
dest=""

while [ "$#" -gt 0 ]; do
    case "$1" in
        --tag)
            [ "$#" -ge 2 ] || { usage; exit 2; }
            [ -z "$selector_kind" ] || { echo "materialize.sh: choose either --tag or --rev, not both" >&2; exit 2; }
            selector_kind=tag
            selector_value=$2
            shift 2
            ;;
        --rev)
            [ "$#" -ge 2 ] || { usage; exit 2; }
            [ -z "$selector_kind" ] || { echo "materialize.sh: choose either --tag or --rev, not both" >&2; exit 2; }
            selector_kind=rev
            selector_value=$2
            shift 2
            ;;
        --dest)
            [ "$#" -ge 2 ] || { usage; exit 2; }
            dest=$2
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "materialize.sh: unknown argument: $1" >&2
            usage
            exit 2
            ;;
    esac
done

if [ -z "$selector_kind" ]; then
    echo "materialize.sh: supply --tag vX.Y.Z or --rev <40-lower-hex>" >&2
    usage
    exit 2
fi

case "$selector_kind" in
    tag)
        if ! [[ "$selector_value" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
            echo "materialize.sh: tag must be an exact semver tag vX.Y.Z: $selector_value" >&2
            exit 2
        fi
        selector_line="tag: \"$selector_value\""
        ;;
    rev)
        if ! [[ "$selector_value" =~ ^[0-9a-f]{40}$ ]]; then
            echo "materialize.sh: rev must be a 40-character lowercase hex commit ID: $selector_value" >&2
            exit 2
        fi
        selector_line="rev: \"$selector_value\""
        ;;
esac

new_dest=0
if [ -z "$dest" ]; then
    dest="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-fetched-consumer.XXXXXX")"
    new_dest=1
else
    if [ -e "$dest" ]; then
        if [ ! -d "$dest" ] || [ -n "$(ls -A "$dest")" ]; then
            echo "materialize.sh: destination exists and is not empty: $dest" >&2
            exit 1
        fi
    else
        mkdir -p "$dest"
        new_dest=1
    fi
fi

dest_real="$(cd "$dest" && pwd -P)"
check_dir="$dest_real"
while :; do
    if [ -f "$check_dir/package.blood" ] && grep -qE '^[[:space:]]*name:[[:space:]]*"bfuser"[[:space:]]*$' "$check_dir/package.blood"; then
        echo "materialize.sh: destination must be outside every bfuser checkout: $dest_real" >&2
        if [ "$new_dest" -eq 1 ]; then
            rmdir "$dest_real" 2>/dev/null || true
        fi
        exit 1
    fi
    parent="$(dirname "$check_dir")"
    if [ "$parent" = "$check_dir" ]; then
        break
    fi
    check_dir="$parent"
done

cp "$SCRIPT_DIR/main.blood.template" "$dest_real/main.blood"
cp "$SCRIPT_DIR/smoke.sh" "$dest_real/smoke.sh"
cp "$SCRIPT_DIR/lock.sh" "$dest_real/lock.sh"
cp "$SCRIPT_DIR/verify-lock.sh" "$dest_real/verify-lock.sh"
chmod +x "$dest_real/smoke.sh" "$dest_real/lock.sh" "$dest_real/verify-lock.sh"
sed "s|__BFUSER_SELECTOR__|$selector_line|" "$SCRIPT_DIR/package.blood.template" > "$dest_real/package.blood"

cat > "$dest_real/README.md" <<EOF
# bfuser fetched consumer

Standalone Blood v0.0.25 consumer generated for the canonical source
\`https://github.com/vinimdocarmo/bfuser.git\` with selector \`$selector_kind $selector_value\`.

1. Generate \`package.lock\`: \`./lock.sh\`
2. Verify the lock from a fresh package cache: \`./verify-lock.sh --$selector_kind $selector_value\`
3. Build and run the protocol plus real-mount smoke: \`./smoke.sh\`
EOF

echo "materialized bfuser consumer at $dest_real" >&2
printf '%s\n' "$dest_real"
