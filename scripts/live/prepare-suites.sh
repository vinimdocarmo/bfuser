#!/usr/bin/env bash
# Fetch and build the pinned live POSIX suites without running them.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$SCRIPT_DIR/lib/live-common.sh"

usage() {
    cat <<'EOF'
Usage: prepare-suites.sh --cache DIR [--suite all|pjdfstest|xfstests]

Fetch exact pinned revisions of pjdfstest and fuse-xfstests into DIR and
build them. Re-running verifies existing checkouts instead of moving them.
--suite pjdfstest builds only the pinned pjdfstest checkout and never clones
or builds fuse-xfstests. This script never mounts a filesystem and never runs
suite cases.
EOF
}

CACHE_DIR=""
SUITE="all"
while [ $# -gt 0 ]; do
    case "$1" in
        --cache)
            [ $# -ge 2 ] || die "--cache requires a directory"
            CACHE_DIR=$2
            shift 2
            ;;
        --suite)
            [ $# -ge 2 ] || die "--suite requires a value"
            SUITE=$2
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die "unknown argument: $1"
            ;;
    esac
done

[ -n "$CACHE_DIR" ] || die "--cache is required"
case "$CACHE_DIR" in
    /*) ;;
    *) die "--cache must be an absolute path: $CACHE_DIR" ;;
esac
case "$SUITE" in
    all|pjdfstest|xfstests) ;;
    *) die "--suite must be all, pjdfstest, or xfstests: $SUITE" ;;
esac

require_command git
require_command make
mkdir -p "$CACHE_DIR" || die "could not create cache directory: $CACHE_DIR"

fetch_pinned() {
    local dir=$1 repo=$2 revision=$3 label=$4 tmp
    if [ -e "$dir" ]; then
        verify_git_pin "$dir" "$revision" "$label"
        return 0
    fi
    tmp="${dir}.tmp.$$"
    mkdir "$tmp" || die "could not create temporary checkout $tmp"
    git -C "$tmp" init -q || die "could not initialize $label checkout"
    git -C "$tmp" remote add origin "$repo" || die "could not configure $label remote"
    git -C "$tmp" fetch --depth 1 origin "$revision" >/dev/null || die "could not fetch $label revision $revision"
    git -C "$tmp" checkout -q --detach FETCH_HEAD || die "could not check out $label revision $revision"
    verify_git_pin "$tmp" "$revision" "$label"
    mv "$tmp" "$dir" || die "could not move $label checkout into $dir"
}

require_autotools() {
    require_command autoreconf
    require_command aclocal
    require_command autoheader
    require_command autoconf
    require_command automake
}

require_pkg_config_macro() {
    local acdir
    require_command pkg-config
    acdir=$(aclocal --print-ac-dir 2>/dev/null) || die "could not locate the aclocal macro directory"
    [ -f "$acdir/pkg.m4" ] || die "pkg-config autoconf macro pkg.m4 is missing from $acdir; install pkg-config before building fuse-xfstests"
}

PJDFSTEST_DIR="$CACHE_DIR/pjdfstest"
XFSTESTS_DIR="$CACHE_DIR/fuse-xfstests"

if [ "$SUITE" = "all" ] || [ "$SUITE" = "pjdfstest" ]; then
    fetch_pinned "$PJDFSTEST_DIR" "$PJDFSTEST_REPO" "$PJDFSTEST_REVISION" pjdfstest
    if [ ! -x "$PJDFSTEST_DIR/pjdfstest" ]; then
        require_autotools
        (
            cd "$PJDFSTEST_DIR" || exit 1
            autoreconf -ifs && ./configure && make pjdfstest
        ) || die "failed to build pjdfstest at $PJDFSTEST_DIR"
    fi
    verify_pjdfstest_suite "$PJDFSTEST_DIR"
fi

if [ "$SUITE" = "all" ] || [ "$SUITE" = "xfstests" ]; then
    fetch_pinned "$XFSTESTS_DIR" "$XFSTESTS_REPO" "$XFSTESTS_REVISION" fuse-xfstests
    if [ ! -x "$XFSTESTS_DIR/check" ] || [ ! -f "$XFSTESTS_DIR/include/builddefs" ] || [ ! -f "$XFSTESTS_DIR/tests/generic/group.list" ]; then
        require_autotools
        require_command libtool
        require_command libtoolize
        require_pkg_config_macro
        (
            cd "$XFSTESTS_DIR" || exit 1
            make realclean && make
        ) || die "failed to build fuse-xfstests at $XFSTESTS_DIR"
    fi
    verify_xfstests_suite "$XFSTESTS_DIR"
fi

if [ "$SUITE" = "all" ] || [ "$SUITE" = "pjdfstest" ]; then
    printf 'pjdfstest_revision=%s\n' "$PJDFSTEST_REVISION"
    printf 'pjdfstest_dir=%s\n' "$PJDFSTEST_DIR"
fi
if [ "$SUITE" = "all" ] || [ "$SUITE" = "xfstests" ]; then
    printf 'xfstests_ref=%s\n' "$XFSTESTS_REF"
    printf 'xfstests_revision=%s\n' "$XFSTESTS_REVISION"
    printf 'xfstests_dir=%s\n' "$XFSTESTS_DIR"
fi
