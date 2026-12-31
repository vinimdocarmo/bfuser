#!/usr/bin/env bash
# Tests for the live suite preparation. Uses mock commands and fixtures only;
# never executes real suite cases or touches a real mount.
set -u

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
LIVE_DIR="$REPO_ROOT/scripts/live"
LIB="$LIVE_DIR/lib/live-common.sh"

TMP_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/bfuser-live-tests.XXXXXX")" || exit 1
TMP_ROOT="$(cd "$TMP_ROOT" && pwd -P)"
trap 'rm -rf "$TMP_ROOT"' EXIT

# shellcheck source=../../scripts/live/lib/live-common.sh
. "$LIB"

TEST_COUNT=0
fail() {
    printf 'FAIL: %s\n' "$*" >&2
    exit 1
}

ok() {
    TEST_COUNT=$((TEST_COUNT + 1))
    printf 'ok %d - %s\n' "$TEST_COUNT" "$1"
}

assert_eq() {
    [ "$1" = "$2" ] || fail "${3:-values differ}: expected '$2', got '$1'"
}

assert_contains() {
    case "$1" in
        *"$2"*) ;;
        *) fail "${3:-missing text}: '$2' not in '$1'" ;;
    esac
}

assert_not_contains() {
    case "$1" in
        *"$2"*) fail "${3:-unexpected text}: '$2' in '$1'" ;;
        *) ;;
    esac
}

assert_file() {
    [ -f "$1" ] || fail "missing file: $1"
}

assert_no_file() {
    [ ! -e "$1" ] || fail "unexpected file: $1"
}

assert_empty_dir() {
    local first
    first=$(find "$1" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null) || first=""
    [ -z "$first" ] || fail "directory is not empty: $1 (found $first)"
}

# --- syntax checks ---------------------------------------------------------

for script in "$LIVE_DIR"/*.sh "$LIVE_DIR/lib/live-common.sh" "$0"; do
    bash -n "$script" || fail "syntax error in $script"
done
ok "shell syntax checks"

# --- pure library guards ---------------------------------------------------

cat > "$TMP_ROOT/escaped-mountinfo" <<'EOF'
101 1 0:45 / /tmp/bfuser\040space rw - fuse.fuser fuser rw
EOF
fstype=$(mount_fstype_for "/tmp/bfuser space" "$TMP_ROOT/escaped-mountinfo") || fail "escaped mountinfo parse failed"
assert_eq "$fstype" "fuse.fuser" "escaped mountinfo fstype"
if mount_fstype_for "/tmp/other" "$TMP_ROOT/escaped-mountinfo" >/dev/null 2>&1; then
    fail "unexpected fstype for unmounted path"
fi
cat > "$TMP_ROOT/nested-mountinfo" <<'EOF'
101 1 0:45 / /run/tree rw - fuse.fuser fuser rw
102 1 0:46 / /run/tree/nested rw - tmpfs tmpfs rw
103 1 0:47 / /run/tree/bind/sub rw - fuse.fuser fuser rw
104 1 0:48 / /run/other rw - ext4 /dev/sda1 rw
EOF
mounts=$(mountpoints_under "/run/tree" "$TMP_ROOT/nested-mountinfo") || fail "nested mount inspection failed"
assert_contains "$mounts" "/run/tree" "base mount detected"
assert_contains "$mounts" "/run/tree/nested" "nested mount detected"
assert_contains "$mounts" "/run/tree/bind/sub" "bind mount detected"
assert_not_contains "$mounts" "/run/other" "unrelated mount ignored"
if (mountpoints_under "/run/tree" "$TMP_ROOT/does-not-exist" >/dev/null 2>&1); then
    fail "missing mountinfo should fail inspection"
fi
printf 'malformed line without separator\n' > "$TMP_ROOT/bad-mountinfo"
if (mountpoints_under "/run/tree" "$TMP_ROOT/bad-mountinfo" >/dev/null 2>&1); then
    fail "malformed mountinfo should fail inspection"
fi
ok "mountinfo parser handles escapes, nested mounts, bind mounts, and inspection failure"

if output=$(validate_variant async 2>&1); then
    assert_eq "$output" "async-session-thread" "async canonical variant"
else
    fail "async alias should canonicalize"
fi
if output=$(validate_variant sync 2>&1); then
    assert_eq "$output" "sync" "sync variant"
else
    fail "sync should be accepted"
fi
if output=$(validate_variant tokio 2>&1); then
    fail "tokio variant should be rejected"
else
    assert_contains "$output" "Tokio runtime variant is excluded" "tokio rejection message"
fi
if (validate_variant bogus >/dev/null 2>&1); then
    fail "unknown variant should be rejected"
fi
ok "variant validation rejects Tokio and unknown values"

EMPTY_ROOT="$TMP_ROOT/empty-root"
mkdir "$EMPTY_ROOT"
root=$(validate_disposable_root "$EMPTY_ROOT") || fail "empty disposable root rejected"
assert_eq "$root" "$EMPTY_ROOT" "canonical empty root"
if (validate_disposable_root "$TMP_ROOT" >/dev/null 2>&1); then
    fail "non-empty directory should be rejected as disposable root"
fi
ln -s "$EMPTY_ROOT" "$TMP_ROOT/symlink-root"
if (validate_disposable_root "$TMP_ROOT/symlink-root" >/dev/null 2>&1); then
    fail "symlink disposable root should be rejected"
fi
if (validate_disposable_root "/" >/dev/null 2>&1); then
    fail "/ should be rejected as disposable root"
fi
if (validate_disposable_root "relative/root" >/dev/null 2>&1); then
    fail "relative disposable root should be rejected"
fi
ok "disposable root guard requires an empty non-system directory"

# Real local git repo for pin verification.
GIT_REPO="$TMP_ROOT/git-pin-repo"
mkdir "$GIT_REPO"
git -C "$GIT_REPO" init -q || fail "git init failed"
printf 'hello\n' > "$GIT_REPO/file"
git -C "$GIT_REPO" add file || fail "git add failed"
git -C "$GIT_REPO" -c user.email=test@example.invalid -c user.name=test commit -q -m initial || fail "git commit failed"
GIT_SHA=$(git -C "$GIT_REPO" rev-parse HEAD)
verify_git_pin "$GIT_REPO" "$GIT_SHA" test || fail "matching git pin rejected"
if (verify_git_pin "$GIT_REPO" "0000000000000000000000000000000000000000" test >/dev/null 2>&1); then
    fail "mismatched git pin should be rejected"
fi
printf 'dirty\n' >> "$GIT_REPO/file"
if (verify_git_pin "$GIT_REPO" "$GIT_SHA" test >/dev/null 2>&1); then
    fail "dirty git checkout should be rejected"
fi
ok "git pin verification checks revision and tracked cleanliness"

# --- exclusion provenance --------------------------------------------------

EXCLUSIONS="$LIVE_DIR/xfstests-exclusions.txt"
assert_file "$EXCLUSIONS"
assert_eq "$(grep -Ec '^generic/[0-9]+$' "$EXCLUSIONS")" "58" "upstream exclusion count"
duplicates=$(grep -E '^generic/[0-9]+$' "$EXCLUSIONS" | sort | uniq -d)
assert_eq "$duplicates" "" "duplicate exclusions"
assert_contains "$(cat "$EXCLUSIONS")" "Writes directly to scratch block dev" "upstream reason preserved"
assert_contains "$(cat "$EXCLUSIONS")" "Too slow (>2min each)" "upstream reason preserved"
ok "exclusions preserve 58 pinned upstream entries and reasons"

# --- mock commands ---------------------------------------------------------

REAL_TEE="$(command -v tee)" || fail "real tee not found"
REAL_CP="$(command -v cp)" || fail "real cp not found"
export REAL_TEE REAL_CP

MOCKBIN="$TMP_ROOT/mockbin"
mkdir "$MOCKBIN"

cat > "$MOCKBIN/uname" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
    -s) printf 'Linux\n' ;;
    -m) printf 'x86_64\n' ;;
    -r) printf '6.12.0-test\n' ;;
    *) printf 'Linux\n' ;;
esac
EOF

cat > "$MOCKBIN/id" <<'EOF'
#!/usr/bin/env bash
uid="${MOCK_UID:-0}"
if [ "${1:-}" = "-u" ]; then
    printf '%s\n' "$uid"
else
    printf 'uid=%s gid=0\n' "$uid"
fi
EOF

cat > "$MOCKBIN/git" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" != "-C" ] || [ $# -lt 4 ]; then
    exit 1
fi
dir=$2
shift 2
sub=$1
case "$sub" in
    rev-parse)
        case "$dir" in
            *pjdfstest*) printf '%s\n' "${MOCK_PJDFS_REV:?}" ;;
            *fuse-xfstests*) printf '%s\n' "${MOCK_XFS_REV:?}" ;;
            *) exit 1 ;;
        esac
        ;;
    status)
        exit 0
        ;;
    *)
        exit 1
        ;;
esac
EOF

cat > "$MOCKBIN/prove" <<'EOF'
#!/usr/bin/env bash
printf 'cwd=%s\n' "$PWD" >> "${MOCK_PROVE_LOG:?}"
printf 'args=%s\n' "$*" >> "${MOCK_PROVE_LOG:?}"
printf 'mock prove output\n'
if [ -n "${MOCK_PROVE_SUMMARY:-}" ]; then
    printf '%s\n' "$MOCK_PROVE_SUMMARY"
fi
status="${MOCK_PROVE_EXIT:-0}"
case "$PWD" in
    *async*)
        if [ -n "${MOCK_PROVE_EXIT_ASYNC:-}" ]; then
            status="$MOCK_PROVE_EXIT_ASYNC"
        fi
        ;;
esac
exit "$status"
EOF

for cmd in bc openssl dd findmnt; do
    cat > "$MOCKBIN/$cmd" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
done

cat > "$MOCKBIN/mountpoint" <<'EOF'
#!/usr/bin/env bash
exit 1
EOF

cat > "$MOCKBIN/umount" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF

cat > "$MOCKBIN/mount" <<'EOF'
#!/usr/bin/env bash
printf 'mount %s\n' "$*" >> "${MOCK_MOUNT_LOG:-/dev/null}"
if [ "${MOCK_MOUNT_EXIT:-0}" = "0" ] && [ -n "${MOCK_MOUNTINFO:-}" ]; then
    mnt=""
    for arg in "$@"; do
        mnt=$arg
    done
    printf '901 1 0:90 / %s rw - tmpfs tmpfs rw\n' "$mnt" >> "$MOCK_MOUNTINFO"
fi
exit "${MOCK_MOUNT_EXIT:-0}"
EOF

cat > "$MOCKBIN/blood" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${MOCK_BLOOD_LOG:-/dev/null}"
case "${1:-}" in
    --version)
        printf 'blood 0.0.27 (test)\n'
        ;;
    test)
        output="${MOCK_BLOOD_TEST_OUTPUT:-}"
        case " $* " in
            *" --list "*)
                output="${output% native}"
                output="${output% vm}"
                ;;
        esac
        if [ -n "$output" ]; then
            printf '%s\n' "$output"
        fi
        if [ -n "${MOCK_BLOOD_TEST_SUMMARY:-}" ]; then
            printf '%s\n' "$MOCK_BLOOD_TEST_SUMMARY"
        else
            printf 'ok listed=0 picked=5 executed=5 passed=5 failed=0 skipped=0 refused=0\n'
        fi
        exit "${MOCK_BLOOD_TEST_EXIT:-0}"
        ;;
    build)
        if [ "${MOCK_BLOOD_BUILD_FAIL:-0}" = "1" ]; then
            exit "${MOCK_BLOOD_BUILD_EXIT:-3}"
        fi
        if [ -n "${MOCK_BLOOD_BUILD_STUB:-}" ]; then
            out=""
            prev=""
            for arg in "$@"; do
                if [ "$prev" = "-o" ]; then
                    out=$arg
                fi
                prev=$arg
            done
            [ -n "$out" ] || exit 9
            cat "$MOCK_BLOOD_BUILD_STUB" > "$out"
            chmod +x "$out"
        fi
        exit 0
        ;;
    *)
        exit 0
        ;;
esac
EOF

cat > "$MOCKBIN/timeout" <<'EOF'
#!/usr/bin/env bash
while [ $# -gt 0 ]; do
    case "$1" in
        --signal=*|--kill-after=*)
            shift
            ;;
        *)
            break
            ;;
    esac
done
[ $# -ge 1 ] || exit 125
shift
exec "$@"
EOF

cat > "$MOCKBIN/tee" <<'EOF'
#!/usr/bin/env bash
if [ "${MOCK_TEE_FAIL:-0}" = "1" ]; then
    exit 9
fi
exec "$REAL_TEE" "$@"
EOF

cat > "$MOCKBIN/cp" <<'EOF'
#!/usr/bin/env bash
if [ -n "${MOCK_CP_FAIL_MATCH:-}" ]; then
    for arg in "$@"; do
        case "$arg" in
            *"$MOCK_CP_FAIL_MATCH"*) exit 10 ;;
        esac
    done
fi
exec "$REAL_CP" "$@"
EOF

chmod +x "$MOCKBIN"/*
export PATH="$MOCKBIN:$PATH"

# Fake pjdfstest checkout.
PJDFS_SUITE="$TMP_ROOT/suites/pjdfstest"
mkdir -p "$PJDFS_SUITE/.git"
cat > "$PJDFS_SUITE/pjdfstest" <<'EOF'
#!/usr/bin/env bash
exit 0
EOF
chmod +x "$PJDFS_SUITE/pjdfstest"

# Fake fuse-xfstests checkout with a mock check script that records invocations.
XFS_SUITE="$TMP_ROOT/suites/fuse-xfstests"
mkdir -p "$XFS_SUITE/.git" "$XFS_SUITE/include" "$XFS_SUITE/tests/generic" "$XFS_SUITE/results/generic"
: > "$XFS_SUITE/include/builddefs"
: > "$XFS_SUITE/tests/generic/group.list"
printf 'stale suite result\n' > "$XFS_SUITE/results/generic/stale.result"
cat > "$XFS_SUITE/check" <<'EOF'
#!/usr/bin/env bash
set -u
tag=main
for arg in "$@"; do
    if [ "$arg" = "idmapped" ]; then
        tag=idmapped
    fi
    if [ "$arg" = "acl" ]; then
        tag=acl
    fi
done
{
    printf 'tag=%s\n' "$tag"
    printf 'pwd=%s\n' "$PWD"
    printf 'args=%s\n' "$*"
    printf 'FSTYP=%s\n' "${FSTYP:-}"
    printf 'TEST_DEV=%s\n' "${TEST_DEV:-}"
    printf 'TEST_DIR=%s\n' "${TEST_DIR:-}"
    printf 'SCRATCH_DEV=%s\n' "${SCRATCH_DEV:-}"
    printf 'SCRATCH_MNT=%s\n' "${SCRATCH_MNT:-}"
    printf 'FUSER_EXTRA_MOUNT_OPTIONS=%s\n' "${FUSER_EXTRA_MOUNT_OPTIONS:-}"
    printf 'HOST_OPTIONS=%s\n' "${HOST_OPTIONS:-}"
    printf 'RESULT_BASE=%s\n' "${RESULT_BASE:-}"
    printf 'PATH=%s\n' "${PATH:-}"
} >> "${MOCK_CHECK_LOG:?}"
results_base="${RESULT_BASE:-results}"
mkdir -p "$results_base/generic"
printf 'phase %s\n' "$tag" > "$results_base/generic/${tag}.result"
printf 'reason for %s\n' "$tag" > "$results_base/generic/${tag}.notrun"
if [ "${MOCK_LEFTOVER_MOUNT:-0}" = "1" ]; then
    run_root=$(dirname "$(dirname "$TEST_DEV")")
    printf '999 1 0:99 / %s/nested-mount rw - tmpfs tmpfs rw\n' "$run_root" >> "${BFUSER_LIVE_MOUNTINFO:?}"
    printf '1000 1 0:100 / %s/nested-bind rw - fuse.fuser fuser rw\n' "$run_root" >> "${BFUSER_LIVE_MOUNTINFO:?}"
fi
printf 'mock check %s\n' "$tag"
if [ "${MOCK_CHECK_STORE_LOCK_RACE:-0}" = "1" ] && [ "$tag" = main ]; then
    ready="$RESULT_BASE/store-lock-ready"
    (
        exec 9>"$SCRATCH_DEV/.simple-state.json.lock"
        flock -x 9
        : > "$ready"
        sleep 3
    ) &
    holder=$!
    while [ ! -f "$ready" ]; do sleep 0.01; done
    fuser --data-dir "$SCRATCH_DEV" --mount-point "$SCRATCH_MNT"
    mount_status=$?
    wait "$holder"
    [ "$mount_status" -eq 0 ] || exit "$mount_status"
fi
if [ "${MOCK_CHECK_PAUSE_TAG:-}" = "$tag" ]; then
    trap 'printf "terminated %s\n" "$tag" > "${MOCK_CHECK_TERMINATED_FILE:?}"; exit 143' TERM
    printf 'before-pause %s\n' "$tag"
    printf 'partial phase %s\n' "$tag" > "$results_base/generic/${tag}.partial"
    printf 'paused %s\n' "$tag" > "${MOCK_CHECK_READY_FILE:?}"
    while :; do :; done
fi
case "$tag" in
    main) exit "${MOCK_CHECK_EXIT_MAIN:-0}" ;;
    idmapped) exit "${MOCK_CHECK_EXIT_IDMAP:-0}" ;;
    acl) exit "${MOCK_CHECK_EXIT_ACL:-0}" ;;
esac
EOF
chmod +x "$XFS_SUITE/check"

# Fake compatible mount fixture command and logs directory.
FAKE_MOUNT="$TMP_ROOT/mock-mount-command"
cat > "$FAKE_MOUNT" <<'EOF'
#!/usr/bin/env bash
if [ "${MOCK_MOUNT_REQUIRE_UNLOCKED:-0}" = "1" ]; then
    data_dir=""
    while [ $# -gt 0 ]; do
        if [ "$1" = "--data-dir" ]; then
            data_dir=$2
            break
        fi
        shift
    done
    flock -n "$data_dir/.simple-state.json.lock" true || exit 9
fi
exit 0
EOF
chmod +x "$FAKE_MOUNT"
MOCK_LOGS="$TMP_ROOT/code-logs"
mkdir "$MOCK_LOGS"
FAKE_FUSE="$TMP_ROOT/fake-fuse"
: > "$FAKE_FUSE"
MOCK_ENV="MOCK_PJDFS_REV=$PJDFSTEST_REVISION MOCK_XFS_REV=$XFSTESTS_REVISION BFUSER_LIVE_DEV_FUSE=$FAKE_FUSE BFUSER_LIVE_CODE_LOGS_DIR=$MOCK_LOGS"

if output=$(env MOCK_PJDFS_REV="$PJDFSTEST_REVISION" MOCK_XFS_REV="$XFSTESTS_REVISION" \
    "$LIVE_DIR/prepare-suites.sh" --cache "$TMP_ROOT/suites" --suite pjdfstest 2>&1); then
    assert_contains "$output" "pjdfstest_revision=$PJDFSTEST_REVISION" "prepare pjdfstest-only revision"
    assert_contains "$output" "pjdfstest_dir=$PJDFS_SUITE" "prepare pjdfstest-only dir"
    assert_not_contains "$output" "xfstests" "prepare pjdfstest-only skips xfstests"
else
    fail "prepare-suites --suite pjdfstest failed: $output"
fi
if output=$("$LIVE_DIR/prepare-suites.sh" --cache "$TMP_ROOT/suites" --suite bogus 2>&1); then
    fail "prepare-suites should reject unknown --suite"
else
    assert_contains "$output" "--suite must be all, pjdfstest, or xfstests" "prepare suite validation"
fi
ok "prepare-suites --suite pjdfstest verifies only pjdfstest without xfstests"

# --- pjdfstest runner ------------------------------------------------------

MOUNT_DIR="$TMP_ROOT/mounted"
mkdir "$MOUNT_DIR"
MOUNT_CANONICAL="$(cd "$MOUNT_DIR" && pwd -P)"
MOUNTINFO="$TMP_ROOT/mountinfo"
printf '101 1 0:45 / %s rw - fuse.fuser fuser rw\n' "$MOUNT_CANONICAL" > "$MOUNTINFO"
RESULTS="$TMP_ROOT/pjdfs-results"
PROVE_LOG="$TMP_ROOT/prove.log"

if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_PROVE_LOG="$PROVE_LOG" \
    "$LIVE_DIR/run-pjdfstest.sh" --check --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$RESULTS" --variant tokio 2>&1); then
    fail "pjdfstest tokio variant should be rejected"
else
    assert_contains "$output" "Tokio runtime variant is excluded" "pjdfstest tokio message"
fi

if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_PROVE_LOG="$PROVE_LOG" \
    "$LIVE_DIR/run-pjdfstest.sh" --check --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$RESULTS" --variant sync 2>&1); then
    assert_contains "$output" "suite=pjdfstest" "pjdfstest check output"
    assert_contains "$output" "filters_and_exclusions=none" "pjdfstest no exclusions"
else
    fail "pjdfstest check failed: $output"
fi
assert_no_file "$RESULTS"
assert_no_file "$PROVE_LOG"
ok "pjdfstest --check validates plan without running cases"

if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$TMP_ROOT/no-mount-info" MOCK_PROVE_LOG="$PROVE_LOG" \
    "$LIVE_DIR/run-pjdfstest.sh" --check --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$RESULTS" --variant sync 2>&1); then
    fail "pjdfstest should reject unmounted path"
else
    assert_contains "$output" "not mounted" "unmounted rejection"
fi

printf '102 1 0:50 / %s rw - ext4 /dev/sda1 rw\n' "$MOUNT_CANONICAL" > "$TMP_ROOT/ext4-mountinfo"
if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$TMP_ROOT/ext4-mountinfo" MOCK_PROVE_LOG="$PROVE_LOG" \
    "$LIVE_DIR/run-pjdfstest.sh" --check --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$RESULTS" --variant sync 2>&1); then
    fail "pjdfstest should reject non-FUSE mount"
else
    assert_contains "$output" "non-FUSE mount" "non-FUSE rejection"
fi

if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_PROVE_LOG="$PROVE_LOG" \
    "$LIVE_DIR/run-pjdfstest.sh" --check --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$MOUNT_CANONICAL/results" --variant sync 2>&1); then
    fail "pjdfstest should reject results inside mount"
else
    assert_contains "$output" "results directory must be outside" "results containment rejection"
fi
ok "pjdfstest guards refuse unsafe mounts and results paths"

set +u
env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_PROVE_LOG="$PROVE_LOG" MOCK_PROVE_EXIT=5 \
    "$LIVE_DIR/run-pjdfstest.sh" --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$RESULTS" --variant async-session-thread >/dev/null 2>&1
status=$?
set -u
assert_eq "$status" "5" "pjdfstest exit propagation"
assert_file "$RESULTS/pjdfs.log"
assert_file "$RESULTS/metadata.txt"
assert_eq "$(cat "$RESULTS/exit_status")" "5" "pjdfstest exit status file"
assert_contains "$(cat "$RESULTS/pjdfs.log")" "mock prove output" "pjdfstest log"
assert_contains "$(cat "$PROVE_LOG")" "cwd=$MOUNT_CANONICAL" "prove runs from mount"
assert_contains "$(cat "$PROVE_LOG")" "args=-rf $PJDFS_SUITE/tests" "prove upstream arguments"
assert_contains "$(cat "$RESULTS/metadata.txt")" "variant=async-session-thread" "pjdfstest metadata variant"
assert_contains "$(cat "$RESULTS/metadata.txt")" "suite_revision=$PJDFSTEST_REVISION" "pjdfstest metadata pin"
ok "pjdfstest orchestration records logs, metadata, and exit status"

# Reusing a non-empty results directory must not replace or mix old evidence.
prove_count_before=$(grep -c '^cwd=' "$PROVE_LOG")
if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_PROVE_LOG="$PROVE_LOG" \
    "$LIVE_DIR/run-pjdfstest.sh" --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$RESULTS" --variant sync 2>&1); then
    fail "reusing non-empty pjdfstest results directory should fail"
else
    assert_contains "$output" "results directory is not empty" "pjdfstest fresh results refusal"
fi
assert_eq "$(grep -c '^cwd=' "$PROVE_LOG")" "$prove_count_before" "pjdfstest must not run on stale results"

stale_results="$TMP_ROOT/pjdfs-stale"
mkdir -p "$stale_results/results-main/generic"
printf 'old log\n' > "$stale_results/pjdfs.log"
printf 'old notrun\n' > "$stale_results/results-main/generic/old.notrun"
if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_PROVE_LOG="$PROVE_LOG" \
    "$LIVE_DIR/run-pjdfstest.sh" --check --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$stale_results" --variant sync 2>&1); then
    fail "pjdfstest --check should reject non-empty results directory"
else
    assert_contains "$output" "results directory is not empty" "pjdfstest check fresh results refusal"
fi
assert_eq "$(cat "$stale_results/pjdfs.log")" "old log" "old pjdfstest log preserved"
assert_eq "$(cat "$stale_results/results-main/generic/old.notrun")" "old notrun" "old pjdfstest notrun preserved"
assert_no_file "$stale_results/metadata.txt"
ok "pjdfstest refuses non-empty results directories without touching old evidence"

empty_results="$TMP_ROOT/pjdfs-empty-results"
mkdir "$empty_results"
if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_PROVE_LOG="$PROVE_LOG" \
    "$LIVE_DIR/run-pjdfstest.sh" --check --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$empty_results" --variant sync 2>&1); then
    assert_contains "$output" "suite=pjdfstest" "pjdfstest empty results check"
else
    fail "fresh empty results directory should be accepted: $output"
fi
assert_empty_dir "$empty_results"

tee_results="$TMP_ROOT/pjdfs-tee-fail"
tee_prove_log="$TMP_ROOT/prove-tee-fail.log"
set +u
output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_PROVE_LOG="$tee_prove_log" \
    MOCK_PROVE_EXIT=0 MOCK_TEE_FAIL=1 \
    "$LIVE_DIR/run-pjdfstest.sh" --mount "$MOUNT_DIR" --suite-dir "$PJDFS_SUITE" \
    --results-dir "$tee_results" --variant sync 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "pjdfstest must fail when tee fails"
fi
assert_eq "$status" "9" "pjdfstest tee status propagation"
assert_eq "$(cat "$tee_results/exit_status")" "9" "pjdfstest tee failure status file"
assert_no_file "$tee_results/pjdfs.log"
assert_contains "$output" "log is missing or empty" "pjdfstest missing log failure"
ok "pjdfstest tee failure cannot report a pass"

# --- xfstests fixture checks ----------------------------------------------

violating_root="$TMP_ROOT/populated-root"
mkdir "$violating_root"
: > "$violating_root/existing-file"

run_xfs_check() {
    local fixture=$1
    env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$TMP_ROOT/check.log" \
        "$LIVE_DIR/run-xfstests.sh" --check --fixture "$fixture" --suite-dir "$XFS_SUITE" \
        --results-dir "$TMP_ROOT/xfs-results" --variant sync
}

make_fixture() {
    local file=$1 root=$2 command=$3 extra=${4:-}
    {
        printf 'DISPOSABLE_ROOT=%s\n' "$root"
        printf 'MOUNT_COMMAND=%s\n' "$command"
        [ -z "$extra" ] || printf '%s\n' "$extra"
    } > "$file"
}

wait_for_file() {
    local file=$1 pid=$2 i=0
    while [ "$i" -lt 200 ]; do
        [ -f "$file" ] && return 0
        if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
            return 1
        fi
        sleep 0.05
        i=$((i + 1))
    done
    return 1
}

FIXTURE_ROOT="$TMP_ROOT/fixture-root"
mkdir "$FIXTURE_ROOT"
FIXTURE="$TMP_ROOT/fixture.conf"
make_fixture "$FIXTURE" "$FIXTURE_ROOT" "$FAKE_MOUNT" "MOUNT_MODE=direct"
if output=$(run_xfs_check "$FIXTURE" 2>&1); then
    assert_contains "$output" "suite=fuse-xfstests" "xfstests check suite"
    assert_contains "$output" "phase_main=./check -E" "xfstests main plan"
    assert_contains "$output" "phase_idmapped=./check -g idmapped -e generic/645" "xfstests idmap plan"
    assert_contains "$output" "phase_acl=./check -g acl" "xfstests acl plan"
else
    fail "xfstests check failed: $output"
fi
assert_empty_dir "$FIXTURE_ROOT"
assert_no_file "$TMP_ROOT/xfs-results"
assert_no_file "$TMP_ROOT/check.log"
ok "xfstests --check validates fixture and ordered phase plan"

make_fixture "$TMP_ROOT/bad-fixture-populated.conf" "$violating_root" "$FAKE_MOUNT"
if output=$(run_xfs_check "$TMP_ROOT/bad-fixture-populated.conf" 2>&1); then
    fail "non-empty fixture root should be rejected"
else
    assert_contains "$output" "empty dedicated directory" "non-empty fixture rejection"
fi

make_fixture "$TMP_ROOT/bad-fixture-root.conf" "/" "$FAKE_MOUNT"
if output=$(run_xfs_check "$TMP_ROOT/bad-fixture-root.conf" 2>&1); then
    fail "/ fixture root should be rejected"
else
    assert_contains "$output" "not a dedicated suite directory" "/ fixture rejection"
fi

make_fixture "$TMP_ROOT/bad-fixture-command.conf" "$FIXTURE_ROOT" "$TMP_ROOT/missing-command"
if output=$(run_xfs_check "$TMP_ROOT/bad-fixture-command.conf" 2>&1); then
    fail "missing mount command should be rejected"
else
    assert_contains "$output" "MOUNT_COMMAND does not exist" "missing mount command rejection"
fi

make_fixture "$TMP_ROOT/bad-fixture-key.conf" "$FIXTURE_ROOT" "$FAKE_MOUNT" "UNKNOWN=value"
if output=$(run_xfs_check "$TMP_ROOT/bad-fixture-key.conf" 2>&1); then
    fail "unknown fixture key should be rejected"
else
    assert_contains "$output" "unknown key" "unknown fixture key rejection"
fi

make_fixture "$TMP_ROOT/bad-fixture-mode.conf" "$FIXTURE_ROOT" "$FAKE_MOUNT" "MOUNT_MODE=bogus"
if output=$(run_xfs_check "$TMP_ROOT/bad-fixture-mode.conf" 2>&1); then
    fail "invalid mount mode should be rejected"
else
    assert_contains "$output" "invalid MOUNT_MODE" "invalid mount mode rejection"
fi
ok "xfstests fixture guard rejects unsafe or malformed fixtures"

# --- xfstests orchestration with mock suite --------------------------------

XFS_RESULTS="$TMP_ROOT/xfs-results"
CHECK_LOG="$TMP_ROOT/check.log"
set +u
env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$CHECK_LOG" \
    MOCK_CHECK_EXIT_MAIN=0 MOCK_CHECK_EXIT_IDMAP=0 MOCK_CHECK_EXIT_ACL=0 \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$FIXTURE" --suite-dir "$XFS_SUITE" \
    --results-dir "$XFS_RESULTS" --variant async-session-thread >/dev/null 2>&1
status=$?
set -u
assert_eq "$status" "0" "xfstests all-pass exit status"
assert_empty_dir "$FIXTURE_ROOT"
assert_file "$XFS_RESULTS/metadata.txt"
assert_file "$XFS_RESULTS/xfstests.log"
assert_file "$XFS_RESULTS/xfstests_idmap.log"
assert_file "$XFS_RESULTS/xfstests_acl.log"
assert_file "$XFS_RESULTS/xfstests_mount.log"
assert_file "$XFS_RESULTS/xfstests-exclusions.txt"
assert_file "$XFS_RESULTS/results-main/generic/main.result"
assert_file "$XFS_RESULTS/results-idmapped/generic/idmapped.result"
assert_file "$XFS_RESULTS/results-acl/generic/acl.result"
assert_file "$XFS_RESULTS/results-main/generic/main.notrun"
assert_file "$XFS_RESULTS/results-idmapped/generic/idmapped.notrun"
assert_file "$XFS_RESULTS/results-acl/generic/acl.notrun"
assert_no_file "$XFS_RESULTS/results-main/generic/idmapped.result"
assert_no_file "$XFS_RESULTS/results-main/generic/acl.result"
assert_no_file "$XFS_RESULTS/results-main/generic/idmapped.notrun"
assert_no_file "$XFS_RESULTS/results-idmapped/generic/main.result"
assert_no_file "$XFS_RESULTS/results-idmapped/generic/acl.result"
assert_no_file "$XFS_RESULTS/results-idmapped/generic/main.notrun"
assert_no_file "$XFS_RESULTS/results-acl/generic/main.result"
assert_no_file "$XFS_RESULTS/results-acl/generic/idmapped.result"
assert_no_file "$XFS_RESULTS/results-acl/generic/main.notrun"
assert_no_file "$XFS_RESULTS/results-main/generic/stale.result"
assert_no_file "$XFS_RESULTS/results-idmapped/generic/stale.result"
assert_no_file "$XFS_RESULTS/results-acl/generic/stale.result"
assert_eq "$(cat "$XFS_RESULTS/exit_status")" "0" "xfstests status file"
assert_contains "$(cat "$XFS_RESULTS/metadata.txt")" "variant=async-session-thread" "xfstests metadata variant"
assert_contains "$(cat "$XFS_RESULTS/metadata.txt")" "suite_revision=$XFSTESTS_REVISION" "xfstests metadata pin"
assert_eq "$(grep -c '^tag=' "$CHECK_LOG")" "3" "xfstests runs three phases"

check_text=$(cat "$CHECK_LOG")
assert_contains "$check_text" "tag=main" "xfstests main phase"
assert_contains "$check_text" "args=-E $EXCLUSIONS" "xfstests exclusions argument"
assert_contains "$check_text" "tag=idmapped" "xfstests idmap phase"
assert_contains "$check_text" "args=-g idmapped -e generic/645" "xfstests idmap arguments"
assert_contains "$check_text" "tag=acl" "xfstests acl phase"
assert_contains "$check_text" "args=-g acl" "xfstests acl arguments"
assert_contains "$check_text" "FSTYP=fuse.fuser" "xfstests FSTYP"
assert_contains "$check_text" "HOST_OPTIONS=/dev/null" "xfstests HOST_OPTIONS"
# Options appear in phase order: main, idmapped, acl.
main_block=$(awk '/tag=main/{f=1} /tag=idmapped/{f=0} f' "$CHECK_LOG")
idmap_block=$(awk '/tag=idmapped/{f=1} /tag=acl/{f=0} f' "$CHECK_LOG")
acl_block=$(awk '/tag=acl/{f=1} f' "$CHECK_LOG")
assert_contains "$main_block" "FUSER_EXTRA_MOUNT_OPTIONS=--auto-unmount --dev --async" "main mount options"
assert_contains "$idmap_block" "FUSER_EXTRA_MOUNT_OPTIONS=--auto-unmount --dev --idmap --async" "idmapped mount options"
assert_contains "$acl_block" "FUSER_EXTRA_MOUNT_OPTIONS=--auto-unmount --dev --posix-acl --async" "acl mount options"
assert_contains "$main_block" "TEST_DEV=$FIXTURE_ROOT/run." "main test data under fixture root"
assert_contains "$main_block" "SCRATCH_DEV=$FIXTURE_ROOT/run." "main scratch data under fixture root"
assert_contains "$main_block" "PATH=$FIXTURE_ROOT/run." "fixture bin on PATH"
assert_contains "$main_block" "RESULT_BASE=$FIXTURE_ROOT/run." "main result base under run root"
assert_contains "$main_block" "results-main" "main result base unique"
assert_contains "$idmap_block" "results-idmapped" "idmapped result base unique"
assert_contains "$acl_block" "results-acl" "acl result base unique"
ok "xfstests orchestration runs all phases with isolated results and pinned filters"

lock_results="$TMP_ROOT/xfs-lock-results"
set +u
env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$CHECK_LOG" \
    MOCK_CHECK_STORE_LOCK_RACE=1 MOCK_MOUNT_REQUIRE_UNLOCKED=1 \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$FIXTURE" --suite-dir "$XFS_SUITE" \
    --results-dir "$lock_results" --variant sync >/dev/null 2>&1
status=$?
set -u
assert_eq "$status" "0" "xfstests remount waits for previous store lease to release"
ok "xfstests remount waits for the previous store lease"

# Reusing a non-empty results directory must not replace or mix old evidence.
check_count_before=$(grep -c '^tag=' "$CHECK_LOG")
if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$CHECK_LOG" \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$FIXTURE" --suite-dir "$XFS_SUITE" \
    --results-dir "$XFS_RESULTS" --variant sync 2>&1); then
    fail "reusing non-empty xfstests results directory should fail"
else
    assert_contains "$output" "results directory is not empty" "xfstests fresh results refusal"
fi
assert_eq "$(grep -c '^tag=' "$CHECK_LOG")" "$check_count_before" "xfstests must not run on stale results"
assert_eq "$(cat "$XFS_RESULTS/exit_status")" "0" "old xfstests status preserved"

stale_xfs_results="$TMP_ROOT/xfs-stale"
mkdir -p "$stale_xfs_results/results-main/generic"
printf 'old log\n' > "$stale_xfs_results/xfstests.log"
printf 'old notrun\n' > "$stale_xfs_results/results-main/generic/old.notrun"
if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$CHECK_LOG" \
    "$LIVE_DIR/run-xfstests.sh" --check --fixture "$FIXTURE" --suite-dir "$XFS_SUITE" \
    --results-dir "$stale_xfs_results" --variant sync 2>&1); then
    fail "xfstests --check should reject non-empty results directory"
else
    assert_contains "$output" "results directory is not empty" "xfstests check fresh results refusal"
fi
assert_eq "$(cat "$stale_xfs_results/xfstests.log")" "old log" "old xfstests log preserved"
assert_eq "$(cat "$stale_xfs_results/results-main/generic/old.notrun")" "old notrun" "old xfstests notrun preserved"
assert_no_file "$stale_xfs_results/metadata.txt"
assert_empty_dir "$FIXTURE_ROOT"
ok "xfstests refuses non-empty results directories without touching old evidence"

tee_xfs_results="$TMP_ROOT/xfs-tee-fail"
tee_check_log="$TMP_ROOT/check-tee-fail.log"
set +u
output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$tee_check_log" \
    MOCK_TEE_FAIL=1 \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$FIXTURE" --suite-dir "$XFS_SUITE" \
    --results-dir "$tee_xfs_results" --variant sync 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "xfstests must fail when tee fails"
fi
assert_eq "$status" "9" "xfstests tee status propagation"
assert_eq "$(cat "$tee_xfs_results/exit_status")" "9" "xfstests tee failure status file"
assert_no_file "$tee_xfs_results/xfstests.log"
assert_no_file "$tee_xfs_results/xfstests_idmap.log"
assert_no_file "$tee_xfs_results/xfstests_acl.log"
assert_contains "$output" "log is missing or empty" "xfstests missing log failure"
assert_empty_dir "$FIXTURE_ROOT"
ok "xfstests tee failure cannot report a pass"

copy_xfs_results="$TMP_ROOT/xfs-copy-fail"
copy_check_log="$TMP_ROOT/check-copy-fail.log"
set +u
output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$copy_check_log" \
    MOCK_CP_FAIL_MATCH="results-main/" \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$FIXTURE" --suite-dir "$XFS_SUITE" \
    --results-dir "$copy_xfs_results" --variant sync 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "xfstests must fail when phase results copy fails"
fi
assert_eq "$status" "1" "xfstests copy failure status"
assert_eq "$(cat "$copy_xfs_results/exit_status")" "1" "xfstests copy failure status file"
assert_contains "$output" "could not copy phase main results" "xfstests copy failure warning"
assert_no_file "$copy_xfs_results/results-main/generic/main.result"
assert_empty_dir "$FIXTURE_ROOT"
ok "xfstests result copy failure cannot report a pass"

# Cleanup of fake run root and first-failure status precedence.
rm -rf "$XFS_RESULTS" "$CHECK_LOG"
XFS_RESULTS="$TMP_ROOT/xfs-results-fail"
set +u
env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$CHECK_LOG" \
    MOCK_CHECK_EXIT_MAIN=4 MOCK_CHECK_EXIT_IDMAP=5 MOCK_CHECK_EXIT_ACL=6 \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$FIXTURE" --suite-dir "$XFS_SUITE" \
    --results-dir "$XFS_RESULTS" --variant sync >/dev/null 2>&1
status=$?
set -u
assert_eq "$status" "4" "xfstests first failure wins"
assert_eq "$(cat "$XFS_RESULTS/exit_status")" "4" "xfstests failure status file"
assert_eq "$(grep -c '^tag=' "$CHECK_LOG")" "3" "xfstests still runs all phases after failure"
assert_empty_dir "$FIXTURE_ROOT"
ok "xfstests combines phase failures in upstream order and cleans up"

# Signal during the main phase must copy the partial phase results/logs,
# record the terminated phase honestly, avoid stale suite results, and exit
# nonzero even when TERM is delivered more than once.
signal_fixture_root="$TMP_ROOT/signal-fixture-root"
mkdir "$signal_fixture_root"
make_fixture "$TMP_ROOT/signal-fixture.conf" "$signal_fixture_root" "$FAKE_MOUNT" "MOUNT_MODE=direct"
signal_results="$TMP_ROOT/xfs-signal-results"
signal_check_log="$TMP_ROOT/signal-check.log"
signal_ready="$TMP_ROOT/signal-main.ready"
signal_terminated="$TMP_ROOT/signal-main.terminated"
set +u
env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$signal_check_log" \
    MOCK_CHECK_PAUSE_TAG=main MOCK_CHECK_READY_FILE="$signal_ready" \
    MOCK_CHECK_TERMINATED_FILE="$signal_terminated" \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$TMP_ROOT/signal-fixture.conf" --suite-dir "$XFS_SUITE" \
    --results-dir "$signal_results" --variant sync >"$TMP_ROOT/signal-main.out" 2>&1 &
signal_pid=$!
set -u
if ! wait_for_file "$signal_ready" "$signal_pid"; then
    kill -KILL "$signal_pid" 2>/dev/null || true
    wait "$signal_pid" 2>/dev/null || true
    cat "$TMP_ROOT/signal-main.out" >&2 || true
    fail "signal test mock phase never became ready"
fi
sleep 0.1
kill -TERM "$signal_pid" 2>/dev/null || true
kill -TERM "$signal_pid" 2>/dev/null || true
set +u
wait "$signal_pid"
status=$?
set -u
assert_eq "$status" "143" "xfstests signal exit status"
assert_file "$signal_results/metadata.txt"
assert_file "$signal_results/terminated.txt"
assert_file "$signal_results/exit_status"
assert_eq "$(cat "$signal_results/exit_status")" "143" "xfstests signal status file"
terminated_text=$(cat "$signal_results/terminated.txt")
assert_contains "$terminated_text" "phase=main" "signal terminated phase"
assert_contains "$terminated_text" "signal=TERM" "signal terminated signal"
assert_contains "$terminated_text" "exit_status=143" "signal terminated status"
assert_contains "$terminated_text" "phase_completed=no" "signal terminated completion"
assert_contains "$terminated_text" "phase_status=terminated" "signal terminated status label"
assert_contains "$terminated_text" "phase_results_copied=yes" "signal partial results copied"
assert_contains "$terminated_text" "mount_log_copied=yes" "signal mount log copied"
assert_contains "$(cat "$signal_terminated")" "terminated main" "mock check received termination"
metadata_text=$(cat "$signal_results/metadata.txt")
assert_contains "$metadata_text" "terminated=yes" "signal metadata terminated"
assert_contains "$metadata_text" "terminated_phase=main" "signal metadata phase"
assert_contains "$metadata_text" "terminated_signal=TERM" "signal metadata signal"
assert_contains "$metadata_text" "terminated_exit_status=143" "signal metadata status"
assert_file "$signal_results/xfstests.log"
assert_file "$signal_results/xfstests_mount.log"
assert_contains "$(cat "$signal_results/xfstests.log")" "before-pause main" "signal partial phase log"
assert_file "$signal_results/results-main/generic/main.result"
assert_file "$signal_results/results-main/generic/main.notrun"
assert_file "$signal_results/results-main/generic/main.partial"
assert_eq "$(cat "$signal_results/results-main/generic/main.result")" "phase main" "signal partial result content"
assert_eq "$(grep -c '^tag=' "$signal_check_log")" "1" "signal stops before later phases"
assert_no_file "$signal_results/results-idmapped/generic/idmapped.result"
assert_no_file "$signal_results/results-acl/generic/acl.result"
assert_no_file "$signal_results/xfstests_idmap.log"
assert_no_file "$signal_results/xfstests_acl.log"
assert_no_file "$signal_results/results-main/generic/stale.result"
assert_empty_dir "$signal_fixture_root"
ok "xfstests signal copies partial current phase results and records termination"

# The terminated results directory is non-empty and must remain isolated from
# stale reruns, preserving the copied partial evidence.
signal_terminated_before=$(cat "$signal_results/terminated.txt")
signal_partial_before=$(cat "$signal_results/results-main/generic/main.partial")
if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$signal_check_log" \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$TMP_ROOT/signal-fixture.conf" --suite-dir "$XFS_SUITE" \
    --results-dir "$signal_results" --variant sync 2>&1); then
    fail "reusing signaled results directory should fail"
else
    assert_contains "$output" "results directory is not empty" "signal fresh results refusal"
fi
assert_eq "$(grep -c '^tag=' "$signal_check_log")" "1" "signal stale reuse must not run suite"
assert_eq "$(cat "$signal_results/terminated.txt")" "$signal_terminated_before" "signal terminated record preserved"
assert_eq "$(cat "$signal_results/results-main/generic/main.partial")" "$signal_partial_before" "signal partial result preserved"
assert_empty_dir "$signal_fixture_root"
ok "xfstests signal partial results remain isolated from stale reruns"

# Signal during the second phase must keep already-completed main results and
# copy the partial idmapped phase into its own results directory.
second_fixture_root="$TMP_ROOT/signal-second-fixture-root"
mkdir "$second_fixture_root"
make_fixture "$TMP_ROOT/signal-second-fixture.conf" "$second_fixture_root" "$FAKE_MOUNT" "MOUNT_MODE=direct"
second_results="$TMP_ROOT/xfs-signal-second-results"
second_check_log="$TMP_ROOT/signal-second-check.log"
second_ready="$TMP_ROOT/signal-idmapped.ready"
second_terminated="$TMP_ROOT/signal-idmapped.terminated"
set +u
env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$second_check_log" \
    MOCK_CHECK_PAUSE_TAG=idmapped MOCK_CHECK_READY_FILE="$second_ready" \
    MOCK_CHECK_TERMINATED_FILE="$second_terminated" \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$TMP_ROOT/signal-second-fixture.conf" --suite-dir "$XFS_SUITE" \
    --results-dir "$second_results" --variant sync >"$TMP_ROOT/signal-second.out" 2>&1 &
second_pid=$!
set -u
if ! wait_for_file "$second_ready" "$second_pid"; then
    kill -KILL "$second_pid" 2>/dev/null || true
    wait "$second_pid" 2>/dev/null || true
    cat "$TMP_ROOT/signal-second.out" >&2 || true
    fail "signal second-phase mock never became ready"
fi
kill -TERM "$second_pid" 2>/dev/null || true
set +u
wait "$second_pid"
status=$?
set -u
assert_eq "$status" "143" "signal second-phase exit status"
assert_eq "$(cat "$second_results/exit_status")" "143" "signal second-phase status file"
assert_file "$second_results/results-main/generic/main.result"
assert_file "$second_results/results-main/generic/main.notrun"
assert_eq "$(cat "$second_results/results-main/generic/main.result")" "phase main" "completed main result preserved"
assert_file "$second_results/results-idmapped/generic/idmapped.result"
assert_file "$second_results/results-idmapped/generic/idmapped.notrun"
assert_file "$second_results/results-idmapped/generic/idmapped.partial"
assert_file "$second_results/xfstests.log"
assert_file "$second_results/xfstests_idmap.log"
assert_contains "$(cat "$second_results/terminated.txt")" "phase=idmapped" "second-phase terminated phase"
assert_contains "$(cat "$second_results/metadata.txt")" "terminated_phase=idmapped" "second-phase metadata phase"
assert_no_file "$second_results/results-acl/generic/acl.result"
assert_no_file "$second_results/xfstests_acl.log"
assert_no_file "$second_results/results-idmapped/generic/stale.result"
assert_eq "$(grep -c '^tag=' "$second_check_log")" "2" "signal during second phase runs main then idmapped only"
assert_empty_dir "$second_fixture_root"
ok "xfstests signal during later phase preserves completed phase results"

# Results inside disposable root are refused before creating run state.
mkdir -p "$TMP_ROOT/empty-fixture-root2"
make_fixture "$TMP_ROOT/fixture2.conf" "$TMP_ROOT/empty-fixture-root2" "$FAKE_MOUNT"
if output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$MOUNTINFO" MOCK_CHECK_LOG="$CHECK_LOG" \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$TMP_ROOT/fixture2.conf" --suite-dir "$XFS_SUITE" \
    --results-dir "$TMP_ROOT/empty-fixture-root2/results" --variant sync 2>&1); then
    fail "results inside fixture root should be rejected"
else
    assert_contains "$output" "results directory must be outside" "xfstests results containment"
fi
assert_empty_dir "$TMP_ROOT/empty-fixture-root2"
ok "xfstests refuses results inside disposable root"

# Cleanup must leave the run tree if any mount (including a bind mount) is
# listed under it in mountinfo, and must not recurse if inspection fails.
nested_fixture_root="$TMP_ROOT/nested-fixture-root"
mkdir "$nested_fixture_root"
make_fixture "$TMP_ROOT/nested-fixture.conf" "$nested_fixture_root" "$FAKE_MOUNT"
nested_mountinfo="$TMP_ROOT/nested-run-mountinfo"
cp "$MOUNTINFO" "$nested_mountinfo"
nested_results="$TMP_ROOT/xfs-nested-results"
nested_check_log="$TMP_ROOT/nested-check.log"
set +u
output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$nested_mountinfo" MOCK_CHECK_LOG="$nested_check_log" \
    MOCK_LEFTOVER_MOUNT=1 \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$TMP_ROOT/nested-fixture.conf" --suite-dir "$XFS_SUITE" \
    --results-dir "$nested_results" --variant sync 2>&1)
status=$?
set -u
assert_eq "$status" "0" "nested-mount run suite status"
assert_contains "$output" "mounts remain under the run tree" "nested mount cleanup warning"
assert_contains "$output" "nested-bind" "bind mount detected under run tree"
remaining=$(find "$nested_fixture_root" -mindepth 1 -maxdepth 1 -type d -name 'run.*' -print -quit)
[ -n "$remaining" ] || fail "cleanup deleted run tree despite nested/bind mount"
rm -rf "$nested_fixture_root"

inspect_fixture_root="$TMP_ROOT/inspect-fail-fixture-root"
mkdir "$inspect_fixture_root"
make_fixture "$TMP_ROOT/inspect-fail-fixture.conf" "$inspect_fixture_root" "$FAKE_MOUNT"
inspect_results="$TMP_ROOT/xfs-inspect-fail-results"
inspect_check_log="$TMP_ROOT/inspect-fail-check.log"
set +u
output=$(env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$TMP_ROOT/missing-inspection-mountinfo" \
    MOCK_CHECK_LOG="$inspect_check_log" \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$TMP_ROOT/inspect-fail-fixture.conf" --suite-dir "$XFS_SUITE" \
    --results-dir "$inspect_results" --variant sync 2>&1)
status=$?
set -u
assert_eq "$status" "0" "inspection-failure run suite status"
assert_contains "$output" "could not inspect mountinfo" "inspection failure warning"
remaining=$(find "$inspect_fixture_root" -mindepth 1 -maxdepth 1 -type d -name 'run.*' -print -quit)
[ -n "$remaining" ] || fail "cleanup deleted run tree after mountinfo inspection failure"
rm -rf "$inspect_fixture_root"

signal_nested_root="$TMP_ROOT/signal-nested-fixture-root"
mkdir "$signal_nested_root"
make_fixture "$TMP_ROOT/signal-nested-fixture.conf" "$signal_nested_root" "$FAKE_MOUNT"
signal_nested_mountinfo="$TMP_ROOT/signal-nested-run-mountinfo"
cp "$MOUNTINFO" "$signal_nested_mountinfo"
signal_nested_results="$TMP_ROOT/xfs-signal-nested-results"
signal_nested_log="$TMP_ROOT/signal-nested-check.log"
signal_nested_ready="$TMP_ROOT/signal-nested.ready"
signal_nested_terminated="$TMP_ROOT/signal-nested.terminated"
set +u
env $MOCK_ENV BFUSER_LIVE_MOUNTINFO="$signal_nested_mountinfo" \
    MOCK_CHECK_LOG="$signal_nested_log" MOCK_LEFTOVER_MOUNT=1 \
    MOCK_CHECK_PAUSE_TAG=main MOCK_CHECK_READY_FILE="$signal_nested_ready" \
    MOCK_CHECK_TERMINATED_FILE="$signal_nested_terminated" \
    "$LIVE_DIR/run-xfstests.sh" --fixture "$TMP_ROOT/signal-nested-fixture.conf" --suite-dir "$XFS_SUITE" \
    --results-dir "$signal_nested_results" --variant sync >"$TMP_ROOT/signal-nested.out" 2>&1 &
signal_nested_pid=$!
set -u
if ! wait_for_file "$signal_nested_ready" "$signal_nested_pid"; then
    kill -KILL "$signal_nested_pid" 2>/dev/null || true
    wait "$signal_nested_pid" 2>/dev/null || true
    cat "$TMP_ROOT/signal-nested.out" >&2 || true
    fail "signal nested-mount mock never became ready"
fi
kill -TERM "$signal_nested_pid" 2>/dev/null || true
set +u
wait "$signal_nested_pid"
status=$?
set -u
assert_eq "$status" "143" "signal nested-mount exit status"
assert_eq "$(cat "$signal_nested_results/exit_status")" "143" "signal nested-mount status file"
assert_contains "$(cat "$TMP_ROOT/signal-nested.out")" "mounts remain under the run tree" "signal nested mount cleanup warning"
assert_contains "$(cat "$TMP_ROOT/signal-nested.out")" "nested-bind" "signal bind mount detected under run tree"
assert_file "$signal_nested_results/results-main/generic/main.result"
assert_file "$signal_nested_results/results-main/generic/main.notrun"
assert_file "$signal_nested_results/results-main/generic/main.partial"
assert_file "$signal_nested_results/terminated.txt"
remaining=$(find "$signal_nested_root" -mindepth 1 -maxdepth 1 -type d -name 'run.*' -print -quit)
[ -n "$remaining" ] || fail "signal cleanup deleted run tree despite nested/bind mount"
rm -rf "$signal_nested_root"
ok "xfstests signal cleanup preserves nested/bind mounts and retains partial results"

# --- live CI lane and workflow guards --------------------------------------

LIVE_CI_REPO="$TMP_ROOT/live-ci-repo"
mkdir -p "$LIVE_CI_REPO/scripts/live/lib" \
    "$LIVE_CI_REPO/examples/hello" "$LIVE_CI_REPO/examples/async_hello" \
    "$LIVE_CI_REPO/examples/null" "$LIVE_CI_REPO/examples/simple" \
    "$LIVE_CI_REPO/examples/ioctl" \
    "$LIVE_CI_REPO/examples/poll" "$LIVE_CI_REPO/examples/poll_client" \
    "$LIVE_CI_REPO/examples/notify_inval_inode" \
    "$LIVE_CI_REPO/examples/notify_inval_entry" \
    "$LIVE_CI_REPO/examples/passthrough" "$LIVE_CI_REPO/examples/passthrough_fork"
cp "$LIVE_DIR/run-live-ci.sh" "$LIVE_CI_REPO/scripts/live/run-live-ci.sh"
cp "$LIVE_DIR/run-live-ci-unprivileged.sh" "$LIVE_CI_REPO/scripts/live/run-live-ci-unprivileged.sh"
cp "$LIVE_DIR/lib/live-common.sh" "$LIVE_CI_REPO/scripts/live/lib/live-common.sh"
for smoke in \
    examples/hello/smoke.sh \
    examples/async_hello/smoke.sh \
    examples/null/smoke.sh \
    examples/simple/smoke.sh \
    examples/simple/persistence_smoke.sh \
    examples/simple/symlink_smoke.sh \
    examples/simple/hardlink_smoke.sh \
    examples/ioctl/smoke.sh \
    examples/poll_client/smoke.sh \
    examples/poll/smoke.sh \
    examples/notify_inval_inode/smoke.sh \
    examples/notify_inval_entry/smoke.sh \
    examples/passthrough/smoke.sh \
    examples/passthrough_fork/smoke.sh; do
    cat > "$LIVE_CI_REPO/$smoke" <<'EOF'
#!/usr/bin/env bash
printf '%s %s\n' "$0" "$*" >> "${SMOKE_CALL_LOG:?}"
case "$0 $*" in
    *"${SMOKE_FAIL_MATCH:-__never__}"*) exit 7 ;;
esac
exit 0
EOF
    chmod +x "$LIVE_CI_REPO/$smoke"
done
cat > "$LIVE_CI_REPO/scripts/live/probe-fuse-passthrough.sh" <<'EOF'
#!/usr/bin/env bash
mode="${MOCK_PASSTHROUGH_PROBE_MODE:-supported}"
case "$mode" in
    supported)
        printf 'probe: fuse_passthrough_offered=yes\n'
        printf 'probe: backing_open=ok id=1\n'
        printf 'probe: result=supported\n'
        exit 0
        ;;
    unsupported)
        printf 'probe: fuse_passthrough_offered=no\n'
        printf 'probe: result=unsupported reason=fuse_passthrough_not_offered\n'
        exit 2
        ;;
    *)
        printf 'probe: result=error reason=synthetic\n'
        exit 1
        ;;
esac
EOF
chmod +x "$LIVE_CI_REPO/scripts/live/probe-fuse-passthrough.sh"

CI_STATUS_OK="$TMP_ROOT/ci-status-ok"
cat > "$CI_STATUS_OK" <<'EOF'
Name:	test
Uid:	0	0	0	0
Gid:	0	0	0	0
CapEff:	000001ffffffffff
CapBnd:	000001ffffffffff
EOF
CI_STATUS_NOCAP="$TMP_ROOT/ci-status-nocap"
cat > "$CI_STATUS_NOCAP" <<'EOF'
Name:	test
Uid:	0	0	0	0
Gid:	0	0	0	0
CapEff:	0000000000000000
CapBnd:	0000000000000000
EOF
CI_STATUS_UNPRIV="$TMP_ROOT/ci-status-unpriv"
cat > "$CI_STATUS_UNPRIV" <<'EOF'
Name:	test
Uid:	1001	1001	1001	1001
Gid:	1001	1001	1001	1001
CapEff:	0000000000000000
CapBnd:	000001ffffffffff
EOF
CI_STATUS_UNPRIV_EUID0="$TMP_ROOT/ci-status-unpriv-euid0"
cat > "$CI_STATUS_UNPRIV_EUID0" <<'EOF'
Name:	test
Uid:	1001	0	1001	1001
Gid:	1001	1001	1001	1001
CapEff:	0000000000000000
CapBnd:	000001ffffffffff
EOF
CI_FILESYSTEMS="$TMP_ROOT/ci-filesystems"
printf 'nodev\tfuse\n' > "$CI_FILESYSTEMS"
CI_UID_MAP="$TMP_ROOT/ci-uid-map"
printf '         0          0 4294967295\n' > "$CI_UID_MAP"
CI_GID_MAP="$TMP_ROOT/ci-gid-map"
printf '         0          0 4294967295\n' > "$CI_GID_MAP"
CI_FUSE_CONF="$TMP_ROOT/ci-fuse-conf"
printf '#user_allow_other\n' > "$CI_FUSE_CONF"
CI_HELPER="$TMP_ROOT/ci-fusermount3"
cat > "$CI_HELPER" <<'EOF'
#!/usr/bin/env bash
if [ "${1:-}" = "-V" ]; then
    printf 'fusermount3 version: 3.14.0\n'
fi
exit 0
EOF
chmod +x "$CI_HELPER"

run_live_ci() {
    local log_dir=$1 status_file=$2
    env \
        GITHUB_SHA=testsha \
        EXPECTED_MACHINE="${CI_EXPECTED_MACHINE:-x86_64}" \
        EXPECTED_TARGET="${CI_EXPECTED_TARGET:-linux-x64}" \
        EXPECTED_BLOOD_VERSION=0.0.27 \
        RUNNER_LABEL=ubuntu-24.04 \
        RUNNER_NAME=test-runner \
        RUNNER_OS=Linux \
        RUNNER_ARCH=X64 \
        RUNNER_ENVIRONMENT=github-hosted \
        ImageOS=ubuntu24 \
        ImageVersion=test \
        BFUSER_LIVE_DEV_FUSE="${CI_DEV_FUSE:-/dev/null}" \
        BFUSER_LIVE_PROC_STATUS="$status_file" \
        BFUSER_LIVE_PROC_FILESYSTEMS="$CI_FILESYSTEMS" \
        BFUSER_LIVE_UID_MAP="$CI_UID_MAP" \
        BFUSER_LIVE_GID_MAP="$CI_GID_MAP" \
        BFUSER_LIVE_FUSE_CONF="$CI_FUSE_CONF" \
        BFUSER_LIVE_MOUNTINFO="${CI_MOUNTINFO:?}" \
        FUSERMOUNT_PATH="${CI_HELPER_PATH:-$CI_HELPER}" \
        MOCK_MOUNT_EXIT="${MOCK_MOUNT_EXIT:-0}" \
        MOCK_MOUNT_LOG="${MOCK_MOUNT_LOG:-/dev/null}" \
        MOCK_MOUNTINFO="${CI_MOUNTINFO:?}" \
        SMOKE_CALL_LOG="${SMOKE_CALL_LOG:?}" \
        MOCK_BLOOD_LOG="${MOCK_BLOOD_LOG:?}" \
        MOCK_BLOOD_TEST_OUTPUT="${MOCK_BLOOD_TEST_OUTPUT:-}" \
        MOCK_BLOOD_TEST_SUMMARY="${MOCK_BLOOD_TEST_SUMMARY:-}" \
        MOCK_BLOOD_TEST_EXIT="${MOCK_BLOOD_TEST_EXIT:-0}" \
        SMOKE_FAIL_MATCH="${SMOKE_FAIL_MATCH:-}" \
        MOCK_PASSTHROUGH_PROBE_MODE="${MOCK_PASSTHROUGH_PROBE_MODE:-supported}" \
        MOCK_UID="${MOCK_UID:-0}" \
        bash "$LIVE_CI_REPO/scripts/live/run-live-ci.sh" --log-dir "$log_dir"
}

run_live_ci_unprivileged() {
    local log_dir=$1 status_file=$2
    env \
        GITHUB_SHA=testsha \
        EXPECTED_MACHINE="${CI_EXPECTED_MACHINE:-x86_64}" \
        EXPECTED_TARGET="${CI_EXPECTED_TARGET:-linux-x64}" \
        EXPECTED_BLOOD_VERSION=0.0.27 \
        RUNNER_LABEL=ubuntu-24.04 \
        RUNNER_NAME=test-runner \
        RUNNER_OS=Linux \
        RUNNER_ARCH=X64 \
        RUNNER_ENVIRONMENT=github-hosted \
        ImageOS=ubuntu24 \
        ImageVersion=test \
        BFUSER_LIVE_DEV_FUSE="${CI_DEV_FUSE:-/dev/null}" \
        BFUSER_LIVE_PROC_STATUS="$status_file" \
        BFUSER_LIVE_PROC_FILESYSTEMS="$CI_FILESYSTEMS" \
        BFUSER_LIVE_UID_MAP="$CI_UID_MAP" \
        BFUSER_LIVE_GID_MAP="$CI_GID_MAP" \
        BFUSER_LIVE_FUSE_CONF="$CI_FUSE_CONF" \
        FUSERMOUNT_PATH="${CI_HELPER_PATH:-$CI_HELPER}" \
        MOCK_BLOOD_LOG="${MOCK_BLOOD_LOG:?}" \
        MOCK_BLOOD_TEST_OUTPUT="${MOCK_BLOOD_TEST_OUTPUT:-}" \
        MOCK_BLOOD_TEST_SUMMARY="${MOCK_BLOOD_TEST_SUMMARY:-}" \
        MOCK_BLOOD_TEST_EXIT="${MOCK_BLOOD_TEST_EXIT:-0}" \
        MOCK_UID="${MOCK_UID:-1001}" \
        bash "$LIVE_CI_REPO/scripts/live/run-live-ci-unprivileged.sh" --log-dir "$log_dir"
}

ci_ok_logs="$TMP_ROOT/ci-ok-logs"
ci_ok_mountinfo="$TMP_ROOT/ci-ok-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-ok-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-ok-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-ok-mount.log"
CI_MOUNTINFO="$ci_ok_mountinfo"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
CI_EXPECTED_MACHINE=x86_64
CI_EXPECTED_TARGET=linux-x64
MOCK_BLOOD_TEST_OUTPUT="bfuser-live-notifier entry-invalidation: negotiated=7.45 offered_flags=1 reply_flags=2 negotiated_flags=3 kernel_capabilities=4"
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_ok_mountinfo"
set +u
output=$(run_live_ci "$ci_ok_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
assert_eq "$status" "0" "live CI success exit status"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "outcome=pass" "live CI success metadata outcome"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "target=linux-x64" "live CI target metadata"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "kernel=Linux 6.12.0-test x86_64" "live CI kernel metadata"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "runner_name=test-runner" "live CI runner metadata"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "fuse_helper_version=fusermount3 version: 3.14.0" "live CI helper metadata"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "privilege=uid=0 euid=0 cap_eff=000001ffffffffff" "live CI privilege metadata"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "mount_permission=ok" "live CI mount probe metadata"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "fuse_filesystem=nodev fuse" "live CI FUSE filesystem metadata"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "posix_suites_status=pjdfstest-separate;fuse-xfstests-separate" "live CI POSIX status separate"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "posix_suites_reason=pjdfstest and fuse-xfstests are bound in separate required CI steps" "live CI POSIX reason current"
assert_contains "$(cat "$ci_ok_logs/posix-suites.txt")" "suite=pjdfstest status=separate-pjdfstest-step" "live CI pjdfstest status separate"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "root_live_negotiated_output=bfuser-live-notifier entry-invalidation: negotiated=7.45" "live CI raw negotiated output metadata"
assert_contains "$(cat "$ci_ok_logs/root-live-tests.log")" "negotiated=7.45" "live CI root log keeps live output"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'root-live-tests\tblood test --no-color --show-output --tag live --skip-tag live-unprivileged\tpass\t0' "live CI root test row"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "passthrough_prerequisite=supported" "live CI passthrough probe supported"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "optional_not_applicable_cases=0" "live CI optional not-applicable count"
assert_contains "$(cat "$ci_ok_logs/metadata.txt")" "passthrough_probe_evidence=" "live CI passthrough probe evidence"
assert_file "$ci_ok_logs/passthrough-probe.log"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'async-hello-default\tbash examples/async_hello/smoke.sh\tpass\t0' "live CI async_hello default row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'async-hello-cloned-workers\tbash examples/async_hello/smoke.sh --n-threads 2 --clone-fd\tpass\t0' "live CI async_hello cloned workers row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'async-hello-auto-unmount\tbash examples/async_hello/smoke.sh --auto-unmount --allow-root\tpass\t0' "live CI async_hello auto-unmount row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'simple-persistence-sync\tbash examples/simple/persistence_smoke.sh\tpass\t0' "live CI persistence sync row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'simple-persistence-async\tbash examples/simple/persistence_smoke.sh --async\tpass\t0' "live CI persistence async row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'simple-symlink-sync\tbash examples/simple/symlink_smoke.sh\tpass\t0' "live CI symlink sync row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'simple-hardlink-async\tbash examples/simple/hardlink_smoke.sh --async\tpass\t0' "live CI hardlink async row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'ioctl-auto-unmount\tbash examples/ioctl/smoke.sh --auto-unmount\tpass\t0' "live CI ioctl auto-unmount row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'poll-client\tbash examples/poll_client/smoke.sh\tpass\t0' "live CI poll_client row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'poll-auto-unmount\tbash examples/poll/smoke.sh --auto-unmount\tpass\t0' "live CI poll auto-unmount row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'notify-inval-inode-store\tbash examples/notify_inval_inode/smoke.sh --notify-store\tpass\t0' "live CI notify inode store row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'notify-inval-entry-auto-unmount-only-expire\tbash examples/notify_inval_entry/smoke.sh --auto-unmount --only-expire\tpass\t0' "live CI notify entry expire auto-unmount row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'passthrough-async\tbash examples/passthrough/smoke.sh --async\tpass\t0' "live CI passthrough async row"
assert_contains "$(cat "$ci_ok_logs/results.tsv")" $'passthrough-fork-sync\tbash examples/passthrough_fork/smoke.sh\tpass\t0' "live CI passthrough_fork sync row"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$ci_ok_logs/results.tsv")" "46" "live CI all forty-six cases pass"
assert_contains "$(cat "$MOCK_BLOOD_LOG")" "test --no-color --show-output --tag live --skip-tag live-unprivileged" "live CI root test command"
assert_eq "$(wc -l < "$SMOKE_CALL_LOG" | tr -d ' ')" "45" "live CI runs forty-five smoke commands"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/hello/smoke.sh --async" "live CI hello async smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/async_hello/smoke.sh --n-threads 2" "live CI async_hello shared workers smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/async_hello/smoke.sh --n-threads 2 --clone-fd" "live CI async_hello cloned workers smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/async_hello/smoke.sh --auto-unmount --allow-root" "live CI async_hello auto-unmount smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/hello/smoke.sh --n-threads 2 --clone-fd" "live CI hello cloned workers smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/null/smoke.sh --n-threads 2" "live CI null shared workers smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/simple/smoke.sh --n-threads 2 --clone-fd" "live CI simple cloned workers smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/simple/smoke.sh --suid --dev" "live CI simple suid dev flag smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/simple/smoke.sh --auto-unmount" "live CI simple auto-unmount smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/simple/persistence_smoke.sh" "live CI persistence sync smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/simple/persistence_smoke.sh --async" "live CI persistence async smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/simple/symlink_smoke.sh --async" "live CI symlink async smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/simple/hardlink_smoke.sh" "live CI hardlink sync smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/ioctl/smoke.sh --auto-unmount" "live CI ioctl auto-unmount smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/poll_client/smoke.sh" "live CI poll_client smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/poll/smoke.sh --auto-unmount" "live CI poll auto-unmount smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/notify_inval_inode/smoke.sh --no-notify" "live CI notify inode no-notify smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/notify_inval_entry/smoke.sh --only-expire" "live CI notify entry expire smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/passthrough/smoke.sh --async" "live CI passthrough async smoke"
assert_contains "$(cat "$SMOKE_CALL_LOG")" "examples/passthrough_fork/smoke.sh --auto-unmount --allow-root" "live CI passthrough_fork auto-unmount smoke"
MOCK_BLOOD_TEST_OUTPUT=""
ok "live CI records metadata, root live tests, and all forty-five smoke outcomes"

ci_missing_logs="$TMP_ROOT/ci-missing-fuse-logs"
ci_missing_mountinfo="$TMP_ROOT/ci-missing-fuse-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-missing-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-missing-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-missing-mount.log"
CI_MOUNTINFO="$ci_missing_mountinfo"
CI_DEV_FUSE="$TMP_ROOT/ci-missing-dev-fuse"
CI_HELPER_PATH="$CI_HELPER"
CI_EXPECTED_MACHINE=x86_64
CI_EXPECTED_TARGET=linux-x64
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_missing_mountinfo"
set +u
output=$(run_live_ci "$ci_missing_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "live CI missing /dev/fuse must fail"
fi
assert_contains "$(cat "$ci_missing_logs/metadata.txt")" "outcome=not-verified" "missing /dev/fuse outcome"
assert_contains "$(cat "$ci_missing_logs/metadata.txt")" "dev_fuse=missing" "missing /dev/fuse metadata"
assert_contains "$(cat "$ci_missing_logs/metadata.txt")" "outcome_reason=missing prerequisite" "missing /dev/fuse reason"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$ci_missing_logs/results.tsv")" "0" "missing /dev/fuse cannot record a pass"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "not-verified" { n++ } END { print n + 0 }' "$ci_missing_logs/results.tsv")" "46" "missing /dev/fuse records all forty-six cases not-verified"
assert_not_contains "$(cat "$MOCK_BLOOD_LOG")" "test" "missing /dev/fuse does not run blood test"
assert_eq "$(wc -l < "$SMOKE_CALL_LOG" | tr -d ' ')" "0" "missing /dev/fuse does not run smoke"
CI_DEV_FUSE=/dev/null
ok "live CI missing /dev/fuse fails as not-verified without skips or passes"

ci_nocap_logs="$TMP_ROOT/ci-nocap-logs"
ci_nocap_mountinfo="$TMP_ROOT/ci-nocap-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-nocap-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-nocap-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-nocap-mount.log"
CI_MOUNTINFO="$ci_nocap_mountinfo"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_nocap_mountinfo"
set +u
output=$(run_live_ci "$ci_nocap_logs" "$CI_STATUS_NOCAP" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "live CI without CAP_SYS_ADMIN must fail"
fi
assert_contains "$(cat "$ci_nocap_logs/metadata.txt")" "cap_sys_admin=no" "missing capability metadata"
assert_contains "$(cat "$ci_nocap_logs/metadata.txt")" "outcome=not-verified" "missing capability outcome"
assert_not_contains "$(cat "$MOCK_BLOOD_LOG")" "test" "missing capability does not run blood test"
ok "live CI missing CAP_SYS_ADMIN fails as not-verified"

ci_mount_logs="$TMP_ROOT/ci-mountfail-logs"
ci_mount_mountinfo="$TMP_ROOT/ci-mountfail-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-mountfail-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-mountfail-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-mountfail-mount.log"
CI_MOUNTINFO="$ci_mount_mountinfo"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
MOCK_MOUNT_EXIT=1
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_mount_mountinfo"
set +u
output=$(run_live_ci "$ci_mount_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
MOCK_MOUNT_EXIT=0
if [ "$status" -eq 0 ]; then
    fail "live CI mount permission failure must fail"
fi
assert_contains "$(cat "$ci_mount_logs/metadata.txt")" "mount_permission=denied" "mount permission denied metadata"
assert_contains "$(cat "$ci_mount_logs/metadata.txt")" "outcome=not-verified" "mount permission denied outcome"
assert_not_contains "$(cat "$MOCK_BLOOD_LOG")" "test" "mount permission denied does not run blood test"
ok "live CI mount permission denial fails as not-verified"

ci_helper_logs="$TMP_ROOT/ci-helper-logs"
ci_helper_mountinfo="$TMP_ROOT/ci-helper-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-helper-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-helper-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-helper-mount.log"
CI_MOUNTINFO="$ci_helper_mountinfo"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$TMP_ROOT/ci-missing-helper"
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_helper_mountinfo"
set +u
output=$(run_live_ci "$ci_helper_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "live CI missing helper must fail"
fi
assert_contains "$(cat "$ci_helper_logs/metadata.txt")" "fuse_helper=missing" "missing helper metadata"
assert_contains "$(cat "$ci_helper_logs/metadata.txt")" "outcome=not-verified" "missing helper outcome"
assert_not_contains "$(cat "$MOCK_BLOOD_LOG")" "test" "missing helper does not run blood test"
ok "live CI missing FUSE helper fails as not-verified"

ci_skip_logs="$TMP_ROOT/ci-skip-logs"
ci_skip_mountinfo="$TMP_ROOT/ci-skip-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-skip-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-skip-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-skip-mount.log"
CI_MOUNTINFO="$ci_skip_mountinfo"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
MOCK_BLOOD_TEST_SUMMARY="ok listed=0 picked=5 executed=5 passed=4 failed=0 skipped=1 refused=0"
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_skip_mountinfo"
set +u
output=$(run_live_ci "$ci_skip_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
MOCK_BLOOD_TEST_SUMMARY=""
if [ "$status" -eq 0 ]; then
    fail "live CI skipped blood test must not pass"
fi
assert_contains "$(cat "$ci_skip_logs/metadata.txt")" "outcome=not-verified" "skipped live test outcome"
assert_contains "$(cat "$ci_skip_logs/results.tsv")" $'root-live-tests\tblood test --no-color --show-output --tag live --skip-tag live-unprivileged\tnot-verified' "skipped live test row is not pass"
ok "live CI treats skipped live tests as not-verified, never pass"

ci_smoke_logs="$TMP_ROOT/ci-smokefail-logs"
ci_smoke_mountinfo="$TMP_ROOT/ci-smokefail-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-smokefail-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-smokefail-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-smokefail-mount.log"
CI_MOUNTINFO="$ci_smoke_mountinfo"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
SMOKE_FAIL_MATCH="--direct-io"
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_smoke_mountinfo"
set +u
output=$(run_live_ci "$ci_smoke_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
SMOKE_FAIL_MATCH=""
if [ "$status" -eq 0 ]; then
    fail "live CI failed smoke command must fail"
fi
assert_contains "$(cat "$ci_smoke_logs/metadata.txt")" "outcome=fail" "failed smoke outcome"
assert_contains "$(cat "$ci_smoke_logs/results.tsv")" $'simple-direct-io\tbash examples/simple/smoke.sh --direct-io\tfail\t7' "failed smoke row"
ok "live CI smoke failure is recorded as failure"

ci_wrong_logs="$TMP_ROOT/ci-wrongmachine-logs"
ci_wrong_mountinfo="$TMP_ROOT/ci-wrongmachine-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-wrong-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-wrong-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-wrong-mount.log"
CI_MOUNTINFO="$ci_wrong_mountinfo"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
CI_EXPECTED_MACHINE=aarch64
CI_EXPECTED_TARGET=linux-arm64
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_wrong_mountinfo"
set +u
output=$(run_live_ci "$ci_wrong_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
CI_EXPECTED_MACHINE=x86_64
CI_EXPECTED_TARGET=linux-x64
if [ "$status" -eq 0 ]; then
    fail "live CI wrong native machine must fail"
fi
assert_contains "$(cat "$ci_wrong_logs/metadata.txt")" "machine_check=failed" "wrong machine metadata"
assert_contains "$(cat "$ci_wrong_logs/metadata.txt")" "target_check=failed" "wrong target metadata"
assert_not_contains "$(cat "$MOCK_BLOOD_LOG")" "test" "wrong machine does not run blood test"
ok "live CI rejects a non-native machine/target mismatch"

ci_passthrough_na_logs="$TMP_ROOT/ci-passthrough-na-logs"
ci_passthrough_na_mountinfo="$TMP_ROOT/ci-passthrough-na-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-passthrough-na-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-passthrough-na-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-passthrough-na-mount.log"
CI_MOUNTINFO="$ci_passthrough_na_mountinfo"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
CI_EXPECTED_MACHINE=x86_64
CI_EXPECTED_TARGET=linux-x64
MOCK_BLOOD_TEST_OUTPUT=""
MOCK_BLOOD_TEST_SUMMARY=""
SMOKE_FAIL_MATCH=""
MOCK_PASSTHROUGH_PROBE_MODE=unsupported
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_passthrough_na_mountinfo"
set +u
output=$(run_live_ci "$ci_passthrough_na_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
assert_eq "$status" "0" "live CI passthrough not-applicable still exits 0"
assert_contains "$(cat "$ci_passthrough_na_logs/metadata.txt")" "outcome=pass" "passthrough not-applicable overall outcome"
assert_contains "$(cat "$ci_passthrough_na_logs/metadata.txt")" "passthrough_prerequisite=not-applicable" "passthrough not-applicable metadata"
assert_contains "$(cat "$ci_passthrough_na_logs/metadata.txt")" "optional_not_applicable_cases=6" "passthrough not-applicable count"
assert_contains "$(cat "$ci_passthrough_na_logs/metadata.txt")" "fuse_passthrough_offered=no" "passthrough probe evidence recorded"
assert_contains "$(cat "$ci_passthrough_na_logs/results.tsv")" $'passthrough-sync\tbash examples/passthrough/smoke.sh\tnot-applicable\t-' "passthrough sync not-applicable row"
assert_contains "$(cat "$ci_passthrough_na_logs/results.tsv")" $'passthrough-fork-auto-unmount\tbash examples/passthrough_fork/smoke.sh --auto-unmount --allow-root\tnot-applicable\t-' "passthrough_fork auto-unmount not-applicable row"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$ci_passthrough_na_logs/results.tsv")" "40" "passthrough not-applicable required pass count"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "not-applicable" { n++ } END { print n + 0 }' "$ci_passthrough_na_logs/results.tsv")" "6" "passthrough not-applicable row count"
assert_eq "$(wc -l < "$SMOKE_CALL_LOG" | tr -d ' ')" "39" "passthrough not-applicable skips only the six feature smokes"
assert_not_contains "$(cat "$SMOKE_CALL_LOG")" "examples/passthrough/smoke.sh" "passthrough smoke not run when unavailable"
assert_not_contains "$(cat "$SMOKE_CALL_LOG")" "examples/passthrough_fork/smoke.sh" "passthrough_fork smoke not run when unavailable"
assert_contains "$(cat "$ci_passthrough_na_logs/passthrough-probe.log")" "result=unsupported" "passthrough probe log retained"
MOCK_PASSTHROUGH_PROBE_MODE=supported
ok "live CI reports unavailable passthrough as not-applicable without failing a valid kernel"

ci_passthrough_err_logs="$TMP_ROOT/ci-passthrough-err-logs"
ci_passthrough_err_mountinfo="$TMP_ROOT/ci-passthrough-err-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-passthrough-err-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-passthrough-err-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-passthrough-err-mount.log"
CI_MOUNTINFO="$ci_passthrough_err_mountinfo"
MOCK_PASSTHROUGH_PROBE_MODE=error
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_passthrough_err_mountinfo"
set +u
output=$(run_live_ci "$ci_passthrough_err_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
MOCK_PASSTHROUGH_PROBE_MODE=supported
if [ "$status" -eq 0 ]; then
    fail "live CI passthrough probe error must fail as not-verified"
fi
assert_contains "$(cat "$ci_passthrough_err_logs/metadata.txt")" "outcome=not-verified" "passthrough probe error outcome"
assert_contains "$(cat "$ci_passthrough_err_logs/metadata.txt")" "passthrough_prerequisite=not-verified" "passthrough probe error metadata"
assert_contains "$(cat "$ci_passthrough_err_logs/results.tsv")" $'passthrough-sync\tbash examples/passthrough/smoke.sh\tnot-verified\t-' "passthrough probe error row"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "not-verified" { n++ } END { print n + 0 }' "$ci_passthrough_err_logs/results.tsv")" "6" "passthrough probe error six not-verified rows"
assert_not_contains "$(cat "$SMOKE_CALL_LOG")" "examples/passthrough/smoke.sh" "passthrough smoke not run on probe error"
ok "live CI reports passthrough probe errors as not-verified, never pass"

ci_passthrough_fail_logs="$TMP_ROOT/ci-passthrough-fail-logs"
ci_passthrough_fail_mountinfo="$TMP_ROOT/ci-passthrough-fail-mountinfo"
SMOKE_CALL_LOG="$TMP_ROOT/ci-passthrough-fail-smoke.log"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-passthrough-fail-blood.log"
MOCK_MOUNT_LOG="$TMP_ROOT/ci-passthrough-fail-mount.log"
CI_MOUNTINFO="$ci_passthrough_fail_mountinfo"
MOCK_PASSTHROUGH_PROBE_MODE=supported
SMOKE_FAIL_MATCH="examples/passthrough/smoke.sh --async"
: > "$SMOKE_CALL_LOG"
: > "$MOCK_BLOOD_LOG"
: > "$MOCK_MOUNT_LOG"
: > "$ci_passthrough_fail_mountinfo"
set +u
output=$(run_live_ci "$ci_passthrough_fail_logs" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
SMOKE_FAIL_MATCH=""
if [ "$status" -eq 0 ]; then
    fail "supported passthrough smoke failure must fail"
fi
assert_contains "$(cat "$ci_passthrough_fail_logs/metadata.txt")" "outcome=fail" "supported passthrough smoke failure outcome"
assert_contains "$(cat "$ci_passthrough_fail_logs/results.tsv")" $'passthrough-async\tbash examples/passthrough/smoke.sh --async\tfail\t7' "supported passthrough smoke failure row"
ok "live CI preserves real passthrough smoke failure semantics"

CI_NATIVE_LINE="bfuser.linux.Linux unprivileged unified mount falls back to helper and unmounts through helper (depth 0, Direct) native"
ci_unpriv_ok_logs="$TMP_ROOT/ci-unpriv-ok-logs"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-unpriv-ok-blood.log"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
CI_EXPECTED_MACHINE=x86_64
CI_EXPECTED_TARGET=linux-x64
MOCK_BLOOD_TEST_OUTPUT="$CI_NATIVE_LINE"
MOCK_BLOOD_TEST_SUMMARY="ok listed=0 picked=1 executed=1 passed=1 failed=0 skipped=0 refused=0"
MOCK_BLOOD_TEST_EXIT=0
MOCK_UID=1001
: > "$MOCK_BLOOD_LOG"
set +u
output=$(run_live_ci_unprivileged "$ci_unpriv_ok_logs" "$CI_STATUS_UNPRIV" 2>&1)
status=$?
set -u
assert_eq "$status" "0" "unprivileged live CI success exit status"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "outcome=pass" "unprivileged success metadata outcome"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "non_root_check=ok" "unprivileged non-root check"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "privilege=uid=1001 euid=1001 gid=1001 egid=1001" "unprivileged identity metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "cap_eff=0000000000000000" "unprivileged capability metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "cap_sys_admin=no" "unprivileged no CAP_SYS_ADMIN"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "fuse_helper_version=fusermount3 version: 3.14.0" "unprivileged helper version metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "ci-fusermount3" "unprivileged helper info metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "fuse_conf=user_allow_other-commented" "unprivileged fuse.conf metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "mount_mode=helper (unprivileged fallback)" "unprivileged mount mode metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "test_selection_picked=1" "unprivileged selected count metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "test_selection_skipped=0" "unprivileged skipped count metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "test_selection_native=yes" "unprivileged native selection metadata"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-metadata.txt")" "posix_suites_status=pjdfstest-separate;fuse-xfstests-separate" "unprivileged POSIX status separate"
assert_contains "$(cat "$ci_unpriv_ok_logs/unprivileged-results.tsv")" $'unprivileged-helper-tests\tblood test --no-color --format=tty --show-output --engine native --tag live-unprivileged\tpass\t0' "unprivileged result row"
assert_contains "$(cat "$MOCK_BLOOD_LOG")" "test --no-color --format=tty --show-output --engine native --tag live-unprivileged" "unprivileged test command"
assert_no_file "$ci_unpriv_ok_logs/metadata.txt"
MOCK_BLOOD_TEST_OUTPUT=""
MOCK_BLOOD_TEST_SUMMARY=""
ok "live CI runs non-root unprivileged helper case with separate metadata and outcome"

ci_unpriv_euid0_logs="$TMP_ROOT/ci-unpriv-euid0-logs"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-unpriv-euid0-blood.log"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
MOCK_BLOOD_TEST_OUTPUT="$CI_NATIVE_LINE"
MOCK_BLOOD_TEST_SUMMARY="ok listed=0 picked=1 executed=1 passed=1 failed=0 skipped=0 refused=0"
: > "$MOCK_BLOOD_LOG"
set +u
output=$(run_live_ci_unprivileged "$ci_unpriv_euid0_logs" "$CI_STATUS_UNPRIV_EUID0" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "unprivileged live CI must reject effective uid 0"
fi
assert_contains "$(cat "$ci_unpriv_euid0_logs/unprivileged-metadata.txt")" "outcome=not-verified" "euid 0 outcome not-verified"
assert_contains "$(cat "$ci_unpriv_euid0_logs/unprivileged-metadata.txt")" "non_root_check=failed" "euid 0 check failed"
assert_contains "$(cat "$ci_unpriv_euid0_logs/unprivileged-metadata.txt")" "privilege=uid=1001 euid=0" "euid 0 recorded"
assert_contains "$(cat "$ci_unpriv_euid0_logs/unprivileged-metadata.txt")" "outcome_reason=missing prerequisite: real non-root uid/euid" "euid 0 reason"
assert_contains "$(cat "$ci_unpriv_euid0_logs/unprivileged-results.tsv")" $'unprivileged-helper-tests\tblood test --no-color --format=tty --show-output --engine native --tag live-unprivileged\tnot-verified' "euid 0 result not-verified"
assert_not_contains "$(cat "$MOCK_BLOOD_LOG")" "test" "euid 0 does not run blood test"
ok "live CI unprivileged case requires a real non-root effective UID"

ci_unpriv_helper_logs="$TMP_ROOT/ci-unpriv-helper-logs"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-unpriv-helper-blood.log"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$TMP_ROOT/ci-missing-unprivileged-helper"
: > "$MOCK_BLOOD_LOG"
set +u
output=$(run_live_ci_unprivileged "$ci_unpriv_helper_logs" "$CI_STATUS_UNPRIV" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "unprivileged live CI missing helper must fail"
fi
assert_contains "$(cat "$ci_unpriv_helper_logs/unprivileged-metadata.txt")" "fuse_helper=missing" "unprivileged missing helper metadata"
assert_contains "$(cat "$ci_unpriv_helper_logs/unprivileged-metadata.txt")" "outcome=not-verified" "unprivileged missing helper outcome"
assert_contains "$(cat "$ci_unpriv_helper_logs/unprivileged-results.tsv")" "not-verified" "unprivileged missing helper result"
assert_not_contains "$(cat "$MOCK_BLOOD_LOG")" "test" "unprivileged missing helper does not run blood test"
ok "live CI unprivileged case reports missing helper as not-verified"

ci_unpriv_fuse_logs="$TMP_ROOT/ci-unpriv-fuse-logs"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-unpriv-fuse-blood.log"
CI_DEV_FUSE="$TMP_ROOT/ci-missing-unprivileged-dev-fuse"
CI_HELPER_PATH="$CI_HELPER"
: > "$MOCK_BLOOD_LOG"
set +u
output=$(run_live_ci_unprivileged "$ci_unpriv_fuse_logs" "$CI_STATUS_UNPRIV" 2>&1)
status=$?
set -u
CI_DEV_FUSE=/dev/null
if [ "$status" -eq 0 ]; then
    fail "unprivileged live CI missing /dev/fuse must fail"
fi
assert_contains "$(cat "$ci_unpriv_fuse_logs/unprivileged-metadata.txt")" "dev_fuse=missing" "unprivileged missing /dev/fuse metadata"
assert_contains "$(cat "$ci_unpriv_fuse_logs/unprivileged-metadata.txt")" "outcome=not-verified" "unprivileged missing /dev/fuse outcome"
assert_contains "$(cat "$ci_unpriv_fuse_logs/unprivileged-results.tsv")" "not-verified" "unprivileged missing /dev/fuse result"
assert_not_contains "$(cat "$MOCK_BLOOD_LOG")" "test" "unprivileged missing /dev/fuse does not run blood test"
ok "live CI unprivileged case reports missing /dev/fuse as not-verified"

ci_unpriv_skip_logs="$TMP_ROOT/ci-unpriv-skip-logs"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-unpriv-skip-blood.log"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
MOCK_BLOOD_TEST_OUTPUT="$CI_NATIVE_LINE"
MOCK_BLOOD_TEST_SUMMARY="ok listed=0 picked=1 executed=1 passed=0 failed=0 skipped=1 refused=0"
: > "$MOCK_BLOOD_LOG"
set +u
output=$(run_live_ci_unprivileged "$ci_unpriv_skip_logs" "$CI_STATUS_UNPRIV" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "unprivileged live CI skipped selection must fail"
fi
assert_contains "$(cat "$ci_unpriv_skip_logs/unprivileged-metadata.txt")" "outcome=not-verified" "unprivileged skipped outcome"
assert_contains "$(cat "$ci_unpriv_skip_logs/unprivileged-metadata.txt")" "test_selection_skipped=1" "unprivileged skipped count"
assert_contains "$(cat "$ci_unpriv_skip_logs/unprivileged-results.tsv")" $'unprivileged-helper-tests\tblood test --no-color --format=tty --show-output --engine native --tag live-unprivileged\tnot-verified' "unprivileged skipped result not-verified"
MOCK_BLOOD_TEST_OUTPUT=""
MOCK_BLOOD_TEST_SUMMARY=""
ok "live CI unprivileged case never passes a skipped selection"

ci_unpriv_empty_logs="$TMP_ROOT/ci-unpriv-empty-logs"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-unpriv-empty-blood.log"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
MOCK_BLOOD_TEST_OUTPUT=""
MOCK_BLOOD_TEST_SUMMARY="ok listed=0 picked=0 executed=0 passed=0 failed=0 skipped=0 refused=0"
: > "$MOCK_BLOOD_LOG"
set +u
output=$(run_live_ci_unprivileged "$ci_unpriv_empty_logs" "$CI_STATUS_UNPRIV" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "unprivileged live CI empty selection must fail"
fi
assert_contains "$(cat "$ci_unpriv_empty_logs/unprivileged-metadata.txt")" "outcome=fail" "unprivileged empty outcome fail"
assert_contains "$(cat "$ci_unpriv_empty_logs/unprivileged-metadata.txt")" "test_selection_picked=0" "unprivileged empty picked count"
assert_contains "$(cat "$ci_unpriv_empty_logs/unprivileged-results.tsv")" $'unprivileged-helper-tests\tblood test --no-color --format=tty --show-output --engine native --tag live-unprivileged\tfail' "unprivileged empty result fail"
MOCK_BLOOD_TEST_SUMMARY=""
ok "live CI unprivileged case rejects an empty test selection"

ci_unpriv_vm_logs="$TMP_ROOT/ci-unpriv-vm-logs"
MOCK_BLOOD_LOG="$TMP_ROOT/ci-unpriv-vm-blood.log"
CI_DEV_FUSE=/dev/null
CI_HELPER_PATH="$CI_HELPER"
MOCK_BLOOD_TEST_OUTPUT="bfuser.linux.Linux unprivileged unified mount falls back to helper and unmounts through helper (depth 0, Direct) vm"
MOCK_BLOOD_TEST_SUMMARY="ok listed=0 picked=1 executed=1 passed=1 failed=0 skipped=0 refused=0"
: > "$MOCK_BLOOD_LOG"
set +u
output=$(run_live_ci_unprivileged "$ci_unpriv_vm_logs" "$CI_STATUS_UNPRIV" 2>&1)
status=$?
set -u
MOCK_BLOOD_TEST_OUTPUT=""
MOCK_BLOOD_TEST_SUMMARY=""
if [ "$status" -eq 0 ]; then
    fail "unprivileged live CI non-native selection must fail"
fi
assert_contains "$(cat "$ci_unpriv_vm_logs/unprivileged-metadata.txt")" "outcome=fail" "unprivileged non-native outcome"
assert_contains "$(cat "$ci_unpriv_vm_logs/unprivileged-metadata.txt")" "test_selection_native=no" "unprivileged non-native metadata"
assert_contains "$(cat "$ci_unpriv_vm_logs/unprivileged-results.tsv")" $'unprivileged-helper-tests\tblood test --no-color --format=tty --show-output --engine native --tag live-unprivileged\tfail' "unprivileged non-native result fail"
ok "live CI unprivileged case requires a native test selection"

PJDFS_HELPER_DIR="$TMP_ROOT/pjdfs-bin"
mkdir -p "$PJDFS_HELPER_DIR"
PJDFS_HELPER="$PJDFS_HELPER_DIR/fusermount3"
cat > "$PJDFS_HELPER" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${MOCK_PJDFS_HELPER_LOG:-/dev/null}"
case "${1:-}" in
    -h) exit 0 ;;
    -V) printf 'fusermount3 version: 3.14.0\n'; exit 0 ;;
    -u)
        mnt=""
        for arg in "$@"; do
            mnt=$arg
        done
        if [ -n "${BFUSER_LIVE_MOUNTINFO:-}" ] && [ -f "${BFUSER_LIVE_MOUNTINFO}" ]; then
            tmp="${BFUSER_LIVE_MOUNTINFO}.tmp.$$"
            awk -v mnt="$mnt" '$5 != mnt { print }' "$BFUSER_LIVE_MOUNTINFO" > "$tmp" && mv "$tmp" "$BFUSER_LIVE_MOUNTINFO"
        fi
        exit 0
        ;;
esac
exit 0
EOF
chmod +x "$PJDFS_HELPER"

PJDFS_SIMPLE_STUB="$TMP_ROOT/pjdfs-simple-stub.sh"
cat > "$PJDFS_SIMPLE_STUB" <<'EOF'
#!/usr/bin/env bash
set -u
printf '%s\n' "$*" >> "${MOCK_SIMPLE_CALL_LOG:?}"
data=""
mnt=""
while [ $# -gt 0 ]; do
    case "$1" in
        --data-dir)
            data=$2
            shift 2
            ;;
        --mount-point)
            mnt=$2
            shift 2
            ;;
        *)
            shift
            ;;
    esac
done
[ -z "$data" ] || mkdir -p "$data"
[ -n "$mnt" ] || exit 2
printf '801 1 0:80 / %s rw - fuse.fuser fuser rw\n' "$mnt" >> "${BFUSER_LIVE_MOUNTINFO:?}"
trap 'exit 0' TERM INT
for _ in $(seq 1 5000); do
    if ! grep -Fq " $mnt " "${BFUSER_LIVE_MOUNTINFO}" 2>/dev/null; then
        exit 0
    fi
    sleep 0.01
done
exit 0
EOF
chmod +x "$PJDFS_SIMPLE_STUB"

run_live_pjdfs() {
    local log_dir=$1 suite_dir=$2 status_file=${3:-$CI_STATUS_OK}
    env \
        GITHUB_SHA=testsha \
        EXPECTED_MACHINE="${CI_EXPECTED_MACHINE:-x86_64}" \
        EXPECTED_TARGET="${CI_EXPECTED_TARGET:-linux-x64}" \
        EXPECTED_BLOOD_VERSION=0.0.27 \
        RUNNER_LABEL=ubuntu-24.04 \
        RUNNER_NAME=test-runner \
        RUNNER_OS=Linux \
        RUNNER_ARCH=X64 \
        RUNNER_ENVIRONMENT=github-hosted \
        ImageOS=ubuntu24 \
        ImageVersion=test \
        MOCK_PJDFS_REV="$PJDFSTEST_REVISION" \
        MOCK_XFS_REV="$XFSTESTS_REVISION" \
        TMPDIR="$TMP_ROOT" \
        BFUSER_LIVE_DEV_FUSE="${PJDFS_DEV_FUSE:-/dev/null}" \
        BFUSER_LIVE_PROC_STATUS="$status_file" \
        BFUSER_LIVE_PROC_FILESYSTEMS="$CI_FILESYSTEMS" \
        BFUSER_LIVE_UID_MAP="$CI_UID_MAP" \
        BFUSER_LIVE_GID_MAP="$CI_GID_MAP" \
        BFUSER_LIVE_FUSE_CONF="$CI_FUSE_CONF" \
        BFUSER_LIVE_MOUNTINFO="${PJDFS_MOUNTINFO:?}" \
        FUSERMOUNT_PATH="${PJDFS_HELPER_PATH:-$PJDFS_HELPER}" \
        MOCK_PJDFS_HELPER_LOG="${PJDFS_HELPER_LOG:?}" \
        MOCK_SIMPLE_CALL_LOG="${PJDFS_SIMPLE_LOG:?}" \
        MOCK_PROVE_LOG="${PJDFS_PROVE_LOG:?}" \
        MOCK_PROVE_EXIT="${MOCK_PROVE_EXIT:-0}" \
        MOCK_PROVE_EXIT_ASYNC="${MOCK_PROVE_EXIT_ASYNC:-}" \
        MOCK_PROVE_SUMMARY="${MOCK_PROVE_SUMMARY:-}" \
        MOCK_BLOOD_BUILD_STUB="$PJDFS_SIMPLE_STUB" \
        MOCK_BLOOD_BUILD_FAIL="${MOCK_BLOOD_BUILD_FAIL:-0}" \
        MOCK_UID=0 \
        bash "$LIVE_DIR/run-live-pjdfstest.sh" --log-dir "$log_dir" --suite-dir "$suite_dir"
}

CI_EXPECTED_MACHINE=x86_64
CI_EXPECTED_TARGET=linux-x64
PJDFS_PROVE_SUMMARY_OK=$'tests/t1.t .......... ok\nAll tests successful.\nFiles=1, Tests=2, 0 wallclock secs\nResult: PASS'

pjdfs_ok_logs="$TMP_ROOT/pjdfs-ok-logs"
PJDFS_MOUNTINFO="$TMP_ROOT/pjdfs-ok-mountinfo"
PJDFS_HELPER_LOG="$TMP_ROOT/pjdfs-ok-helper.log"
PJDFS_SIMPLE_LOG="$TMP_ROOT/pjdfs-ok-simple.log"
PJDFS_PROVE_LOG="$TMP_ROOT/pjdfs-ok-prove.log"
PJDFS_DEV_FUSE=/dev/null
PJDFS_HELPER_PATH="$PJDFS_HELPER"
MOCK_PROVE_EXIT=0
MOCK_PROVE_EXIT_ASYNC=""
MOCK_PROVE_SUMMARY="$PJDFS_PROVE_SUMMARY_OK"
MOCK_BLOOD_BUILD_FAIL=0
: > "$PJDFS_MOUNTINFO"
: > "$PJDFS_HELPER_LOG"
: > "$PJDFS_SIMPLE_LOG"
: > "$PJDFS_PROVE_LOG"
set +u
output=$(run_live_pjdfs "$pjdfs_ok_logs" "$PJDFS_SUITE" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
assert_eq "$status" "0" "pjdfstest live runner success exit status"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-metadata.txt")" "outcome=pass" "pjdfstest success outcome"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-metadata.txt")" "pjdfstest_suite_check=ok" "pjdfstest suite check"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-metadata.txt")" "pjdfstest_sync_files=1" "pjdfstest sync file count metadata"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-metadata.txt")" "pjdfstest_async_assertions=2" "pjdfstest async assertion count metadata"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-metadata.txt")" "pjdfstest_sync_cleanup_ok=yes" "pjdfstest sync cleanup metadata"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-metadata.txt")" "pjdfstest_async_server_exit_status=0" "pjdfstest async server exit metadata"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-metadata.txt")" "posix_suites_status=pjdfstest-bound" "pjdfstest POSIX status"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-results.tsv")" $'pjdfstest-sync\trun-pjdfstest.sh --variant sync' "pjdfstest sync row command"
assert_contains "$(cat "$pjdfs_ok_logs/pjdfstest-results.tsv")" $'pjdfstest-async-session-thread\trun-pjdfstest.sh --variant async-session-thread' "pjdfstest async row command"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$pjdfs_ok_logs/pjdfstest-results.tsv")" "2" "pjdfstest both variants pass rows"
assert_file "$pjdfs_ok_logs/results-sync/pjdfs.log"
assert_file "$pjdfs_ok_logs/results-async-session-thread/pjdfs.log"
assert_contains "$(cat "$pjdfs_ok_logs/results-sync/metadata.txt")" "variant=sync" "pjdfstest sync results metadata"
assert_contains "$(cat "$pjdfs_ok_logs/results-async-session-thread/metadata.txt")" "variant=async-session-thread" "pjdfstest async results metadata"
assert_contains "$(cat "$pjdfs_ok_logs/results-sync/metadata.txt")" "mount_mode=fusermount3" "pjdfstest sync mount mode metadata"
assert_eq "$(wc -l < "$PJDFS_SIMPLE_LOG" | tr -d ' ')" "2" "pjdfstest launches both variants"
assert_contains "$(cat "$PJDFS_SIMPLE_LOG")" "--data-dir" "pjdfstest launcher uses disposable data dir"
assert_contains "$(cat "$PJDFS_SIMPLE_LOG")" "--suid --dev --auto-unmount" "pjdfstest launcher mount flags"
assert_contains "$(cat "$PJDFS_SIMPLE_LOG")" "--async --data-dir" "pjdfstest async launcher flag"
assert_contains "$(cat "$PJDFS_HELPER_LOG")" "-u -q -z --" "pjdfstest helper unmount invoked"
assert_eq "$(cat "$PJDFS_MOUNTINFO")" "" "pjdfstest cleanup leaves no mountinfo entry"
leftover=$(find "$TMP_ROOT" -maxdepth 1 -type d -name 'bfuser-pjdfs-*' -print -quit)
assert_eq "$leftover" "" "pjdfstest cleanup leaves no disposable run dirs"
ok "live pjdfstest runner launches both variants, records metadata, and cleans up"

pjdfs_missing_logs="$TMP_ROOT/pjdfs-missing-logs"
PJDFS_MOUNTINFO="$TMP_ROOT/pjdfs-missing-mountinfo"
PJDFS_HELPER_LOG="$TMP_ROOT/pjdfs-missing-helper.log"
PJDFS_SIMPLE_LOG="$TMP_ROOT/pjdfs-missing-simple.log"
PJDFS_PROVE_LOG="$TMP_ROOT/pjdfs-missing-prove.log"
MOCK_PROVE_SUMMARY="$PJDFS_PROVE_SUMMARY_OK"
: > "$PJDFS_MOUNTINFO"
: > "$PJDFS_HELPER_LOG"
: > "$PJDFS_SIMPLE_LOG"
: > "$PJDFS_PROVE_LOG"
set +u
output=$(run_live_pjdfs "$pjdfs_missing_logs" "$TMP_ROOT/no-such-pjdfstest" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "pjdfstest missing suite must fail"
fi
assert_contains "$(cat "$pjdfs_missing_logs/pjdfstest-metadata.txt")" "outcome=not-verified" "pjdfstest missing suite outcome"
assert_contains "$(cat "$pjdfs_missing_logs/pjdfstest-metadata.txt")" "outcome_reason=missing prerequisite" "pjdfstest missing suite reason"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "not-verified" { n++ } END { print n + 0 }' "$pjdfs_missing_logs/pjdfstest-results.tsv")" "2" "pjdfstest missing suite both variants not-verified"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$pjdfs_missing_logs/pjdfstest-results.tsv")" "0" "pjdfstest missing suite no passes"
assert_eq "$(wc -l < "$PJDFS_SIMPLE_LOG" | tr -d ' ')" "0" "pjdfstest missing suite does not launch simple"
ok "live pjdfstest runner reports missing prerequisites as not-verified"

pjdfs_skip_logs="$TMP_ROOT/pjdfs-skip-logs"
PJDFS_MOUNTINFO="$TMP_ROOT/pjdfs-skip-mountinfo"
PJDFS_HELPER_LOG="$TMP_ROOT/pjdfs-skip-helper.log"
PJDFS_SIMPLE_LOG="$TMP_ROOT/pjdfs-skip-simple.log"
PJDFS_PROVE_LOG="$TMP_ROOT/pjdfs-skip-prove.log"
MOCK_PROVE_SUMMARY=$'tests/skip.t .......... skipped: unsupported\nAll tests successful.\nFiles=1, Tests=1, 0 wallclock secs\nResult: PASS'
: > "$PJDFS_MOUNTINFO"
: > "$PJDFS_HELPER_LOG"
: > "$PJDFS_SIMPLE_LOG"
: > "$PJDFS_PROVE_LOG"
set +u
output=$(run_live_pjdfs "$pjdfs_skip_logs" "$PJDFS_SUITE" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
MOCK_PROVE_SUMMARY="$PJDFS_PROVE_SUMMARY_OK"
if [ "$status" -eq 0 ]; then
    fail "pjdfstest skipped output must not pass"
fi
assert_contains "$(cat "$pjdfs_skip_logs/pjdfstest-metadata.txt")" "outcome=fail" "pjdfstest skipped outcome fail"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$pjdfs_skip_logs/pjdfstest-results.tsv")" "0" "pjdfstest skipped output no pass rows"
assert_eq "$(cat "$PJDFS_MOUNTINFO")" "" "pjdfstest skipped run still cleans up mount"
ok "live pjdfstest runner never counts skipped output as pass"

pjdfs_fail_logs="$TMP_ROOT/pjdfs-fail-logs"
PJDFS_MOUNTINFO="$TMP_ROOT/pjdfs-fail-mountinfo"
PJDFS_HELPER_LOG="$TMP_ROOT/pjdfs-fail-helper.log"
PJDFS_SIMPLE_LOG="$TMP_ROOT/pjdfs-fail-simple.log"
PJDFS_PROVE_LOG="$TMP_ROOT/pjdfs-fail-prove.log"
MOCK_PROVE_SUMMARY="$PJDFS_PROVE_SUMMARY_OK"
MOCK_PROVE_EXIT_ASYNC=5
: > "$PJDFS_MOUNTINFO"
: > "$PJDFS_HELPER_LOG"
: > "$PJDFS_SIMPLE_LOG"
: > "$PJDFS_PROVE_LOG"
set +u
output=$(run_live_pjdfs "$pjdfs_fail_logs" "$PJDFS_SUITE" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
MOCK_PROVE_EXIT_ASYNC=""
if [ "$status" -eq 0 ]; then
    fail "pjdfstest async test failure must fail lane"
fi
assert_contains "$(cat "$pjdfs_fail_logs/pjdfstest-metadata.txt")" "outcome=fail" "pjdfstest async failure outcome"
assert_contains "$(cat "$pjdfs_fail_logs/pjdfstest-results.tsv")" $'pjdfstest-sync\trun-pjdfstest.sh --variant sync' "pjdfstest sync still recorded"
assert_eq "$(awk -F '\t' 'NR > 1 && $1 == "pjdfstest-sync" && $3 == "pass" { n++ } END { print n + 0 }' "$pjdfs_fail_logs/pjdfstest-results.tsv")" "1" "pjdfstest sync passes independently"
assert_eq "$(awk -F '\t' 'NR > 1 && $1 == "pjdfstest-async-session-thread" && $3 == "fail" && $4 == "5" { n++ } END { print n + 0 }' "$pjdfs_fail_logs/pjdfstest-results.tsv")" "1" "pjdfstest async failure recorded separately"
assert_eq "$(cat "$PJDFS_MOUNTINFO")" "" "pjdfstest async failure cleans up mount"
leftover=$(find "$TMP_ROOT" -maxdepth 1 -type d -name 'bfuser-pjdfs-*' -print -quit)
assert_eq "$leftover" "" "pjdfstest async failure cleans disposable run dirs"
ok "live pjdfstest runner records per-variant failures and cleans up on failure"

pjdfs_build_logs="$TMP_ROOT/pjdfs-build-logs"
PJDFS_MOUNTINFO="$TMP_ROOT/pjdfs-build-mountinfo"
PJDFS_HELPER_LOG="$TMP_ROOT/pjdfs-build-helper.log"
PJDFS_SIMPLE_LOG="$TMP_ROOT/pjdfs-build-simple.log"
PJDFS_PROVE_LOG="$TMP_ROOT/pjdfs-build-prove.log"
MOCK_PROVE_SUMMARY="$PJDFS_PROVE_SUMMARY_OK"
MOCK_BLOOD_BUILD_FAIL=1
: > "$PJDFS_MOUNTINFO"
: > "$PJDFS_HELPER_LOG"
: > "$PJDFS_SIMPLE_LOG"
: > "$PJDFS_PROVE_LOG"
set +u
output=$(run_live_pjdfs "$pjdfs_build_logs" "$PJDFS_SUITE" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
MOCK_BLOOD_BUILD_FAIL=0
if [ "$status" -eq 0 ]; then
    fail "pjdfstest simple build failure must fail"
fi
assert_contains "$(cat "$pjdfs_build_logs/pjdfstest-metadata.txt")" "outcome=fail" "pjdfstest build failure outcome"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "fail" { n++ } END { print n + 0 }' "$pjdfs_build_logs/pjdfstest-results.tsv")" "2" "pjdfstest build failure both variants fail"
assert_eq "$(wc -l < "$PJDFS_SIMPLE_LOG" | tr -d ' ')" "0" "pjdfstest build failure does not launch simple"
ok "live pjdfstest runner reports simple build failure as fail"

# --- live xfstests runner --------------------------------------------------

LIVE_XFS_SUITE="$TMP_ROOT/live-suites/fuse-xfstests"
mkdir -p "$LIVE_XFS_SUITE/.git" "$LIVE_XFS_SUITE/include" "$LIVE_XFS_SUITE/tests/generic"
: > "$LIVE_XFS_SUITE/include/builddefs"
: > "$LIVE_XFS_SUITE/tests/generic/group.list"
cat > "$LIVE_XFS_SUITE/check" <<'EOF'
#!/usr/bin/env bash
set -u
tag=main
for arg in "$@"; do
    [ "$arg" = "idmapped" ] && tag=idmapped
    [ "$arg" = "acl" ] && tag=acl
done
results_base="${RESULT_BASE:-results}"
mkdir -p "$results_base/generic"
mode="${MOCK_XFS_MODE:-known-limitations}"
case "$mode" in
    all-pass)
        printf 'Ran: generic/001 generic/002\n'
        printf 'Passed all 2 tests\n'
        printf 'ok\n' > "$results_base/generic/001.out"
        exit 0
        ;;
    port-failure)
        if [ "$tag" = "main" ]; then
            printf 'Ran: generic/999\n'
            printf 'Failures: generic/999\n'
            printf 'Failed 1 of 1 tests\n'
            printf 'unexpected fixture failure\n' > "$results_base/generic/999.full"
            exit 1
        fi
        printf 'Ran: generic/001\n'
        printf 'Passed all 1 tests\n'
        exit 0
        ;;
    missing-summary)
        printf 'check: failed before summary for %s\n' "$tag"
        exit 1
        ;;
    *)
        case "$tag" in
            main)
                printf 'Reflink not supported by test filesystem type: fuse.fuser\n' > "$results_base/generic/001.notrun"
                printf 'require /tmp/fixture/scratchdev to be valid block disk\n' > "$results_base/generic/002.notrun"
                printf 'Ran: generic/001 generic/002 generic/633\n'
                printf 'Not run: generic/001 generic/002\n'
                printf 'Failures: generic/633\n'
                printf 'Failed 1 of 3 tests\n'
                printf 'vfstest: fscaps - Invalid argument - failure: expected_dummy_vfs_caps_uid\n' > "$results_base/generic/633.full"
                exit 1
                ;;
            idmapped)
                printf 'overlayfs layer setup unavailable\n' > "$results_base/generic/699.notrun"
                printf 'Ran: generic/656 generic/696 generic/697 generic/699\n'
                printf 'Not run: generic/699\n'
                printf 'Failures: generic/696 generic/697\n'
                printf 'Failed 2 of 4 tests\n'
                printf 'openat_tmpfile_supported - Value too large for defined data type - failure: create\n' > "$results_base/generic/696.full"
                printf 'openat_tmpfile_supported - Value too large for defined data type - failure: create\n' > "$results_base/generic/697.full"
                exit 1
                ;;
            acl)
                printf 'ACLs not supported by this filesystem type: fuse.fuser\n' > "$results_base/generic/026.notrun"
                printf 'Ran: generic/026 generic/697\n'
                printf 'Not run: generic/026\n'
                printf 'Passed all 2 tests\n'
                exit 0
                ;;
        esac
        ;;
esac
exit 1
EOF
chmod +x "$LIVE_XFS_SUITE/check"

run_live_xfs() {
    local log_dir=$1 suite_dir=$2 status_file=${3:-$CI_STATUS_OK}
    env \
        GITHUB_SHA=testsha \
        EXPECTED_MACHINE="${CI_EXPECTED_MACHINE:-x86_64}" \
        EXPECTED_TARGET="${CI_EXPECTED_TARGET:-linux-x64}" \
        EXPECTED_BLOOD_VERSION=0.0.27 \
        RUNNER_LABEL=ubuntu-24.04 \
        RUNNER_NAME=test-runner \
        RUNNER_OS=Linux \
        RUNNER_ARCH=X64 \
        RUNNER_ENVIRONMENT=github-hosted \
        ImageOS=ubuntu24 \
        ImageVersion=test \
        MOCK_PJDFS_REV="$PJDFSTEST_REVISION" \
        MOCK_XFS_REV="$XFSTESTS_REVISION" \
        TMPDIR="$TMP_ROOT" \
        BFUSER_LIVE_DEV_FUSE="${LIVE_XFS_DEV_FUSE:-/dev/null}" \
        BFUSER_LIVE_PROC_STATUS="$status_file" \
        BFUSER_LIVE_PROC_FILESYSTEMS="$CI_FILESYSTEMS" \
        BFUSER_LIVE_UID_MAP="$CI_UID_MAP" \
        BFUSER_LIVE_GID_MAP="$CI_GID_MAP" \
        BFUSER_LIVE_FUSE_CONF="$CI_FUSE_CONF" \
        BFUSER_LIVE_MOUNTINFO="${LIVE_XFS_MOUNTINFO:?}" \
        BFUSER_LIVE_CODE_LOGS_DIR="${LIVE_XFS_LOGS_DIR:?}" \
        FUSERMOUNT_PATH="${LIVE_XFS_HELPER_PATH:-$PJDFS_HELPER}" \
        MOCK_CHECK_LOG="${LIVE_XFS_CHECK_LOG:-/dev/null}" \
        MOCK_XFS_MODE="${MOCK_XFS_MODE:-known-limitations}" \
        MOCK_BLOOD_BUILD_STUB="$PJDFS_SIMPLE_STUB" \
        MOCK_BLOOD_BUILD_FAIL="${MOCK_BLOOD_BUILD_FAIL:-0}" \
        MOCK_UID=0 \
        bash "$LIVE_DIR/run-live-xfstests.sh" --log-dir "$log_dir" --suite-dir "$suite_dir"
}

LIVE_XFS_MOUNTINFO="$TMP_ROOT/live-xfs-mountinfo"
LIVE_XFS_LOGS_DIR="$TMP_ROOT/live-xfs-code-logs"
LIVE_XFS_CHECK_LOG="$TMP_ROOT/live-xfs-check.log"
mkdir -p "$LIVE_XFS_LOGS_DIR"
: > "$LIVE_XFS_MOUNTINFO"
: > "$LIVE_XFS_CHECK_LOG"
MOCK_XFS_MODE=known-limitations
LIVE_XFS_DEV_FUSE=/dev/null
LIVE_XFS_HELPER_PATH="$PJDFS_HELPER"
MOCK_BLOOD_BUILD_FAIL=0

xfs_known_logs="$TMP_ROOT/xfs-known-logs"
set +u
output=$(run_live_xfs "$xfs_known_logs" "$LIVE_XFS_SUITE" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
assert_eq "$status" "0" "live xfstests known-limitations runs exit 0"
assert_contains "$(cat "$xfs_known_logs/xfstests-metadata.txt")" "outcome=known-limitations" "live xfstests known limitations outcome"
assert_contains "$(cat "$xfs_known_logs/xfstests-metadata.txt")" "gate_outcome=pass" "live xfstests classification gate outcome"
assert_contains "$(cat "$xfs_known_logs/xfstests-metadata.txt")" "mount_mode=fusermount3" "live xfstests mount mode metadata"
assert_contains "$(cat "$xfs_known_logs/xfstests-metadata.txt")" "xfstests_suite_revision=$XFSTESTS_REVISION" "live xfstests suite revision metadata"
assert_contains "$(cat "$xfs_known_logs/xfstests-metadata.txt")" "fuse_xfstests_sync_main_outcome=environment-limited" "live xfstests sync main outcome metadata"
assert_contains "$(cat "$xfs_known_logs/xfstests-metadata.txt")" "fuse_xfstests_sync_idmapped_outcome=upstream-unsupported" "live xfstests sync idmapped outcome metadata"
assert_contains "$(cat "$xfs_known_logs/xfstests-metadata.txt")" "fuse_xfstests_sync_acl_outcome=pass" "live xfstests sync acl outcome metadata"
assert_contains "$(cat "$xfs_known_logs/xfstests-results.tsv")" $'fuse-xfstests-sync-main\t./check phase main (variant sync)\tenvironment-limited\t1\tran=3 passed=0 not_run=2 failures=1' "live xfstests sync main row"
assert_contains "$(cat "$xfs_known_logs/xfstests-results.tsv")" $'fuse-xfstests-sync-main-generic/633\tupstream xfstests case generic/633\tenvironment-limited' "live xfstests env-limited case row"
assert_contains "$(cat "$xfs_known_logs/xfstests-results.tsv")" $'fuse-xfstests-sync-idmapped-generic/696\tupstream xfstests case generic/696\tupstream-unsupported' "live xfstests upstream case row"
assert_contains "$(cat "$xfs_known_logs/xfstests-results.tsv")" $'fuse-xfstests-async-session-thread-acl\t./check phase acl (variant async-session-thread)\tpass\t0' "live xfstests async acl row"
assert_contains "$(cat "$xfs_known_logs/xfstests-results.tsv")" $'fuse-xfstests-sync-main-exclusions\t./check -E' "live xfstests exclusions row"
assert_contains "$(cat "$xfs_known_logs/xfstests-not-run.tsv")" $'sync\tmain\tgeneric/001\tupstream-unsupported\tReflink not supported' "live xfstests not-run reason row"
assert_contains "$(cat "$xfs_known_logs/xfstests-not-run.tsv")" $'sync\tmain\tgeneric/002\texpected-difference\trequire /tmp/fixture/scratchdev to be valid block disk' "live xfstests expected-difference not-run row"
assert_contains "$(cat "$xfs_known_logs/xfstests-not-run.tsv")" $'sync\tidmapped\tgeneric/699\tunavailable\toverlayfs layer setup unavailable' "live xfstests unavailable not-run row"
assert_file "$xfs_known_logs/results-sync/xfstests.log"
assert_file "$xfs_known_logs/results-sync/results-main/generic/001.notrun"
assert_file "$xfs_known_logs/results-async-session-thread/xfstests_acl.log"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$xfs_known_logs/xfstests-results.tsv")" "2" "live xfstests only fully passing phase rows count as pass"
ok "live xfstests runner records known limitations and Not run records without counting them as passes"

xfs_pass_logs="$TMP_ROOT/xfs-pass-logs"
MOCK_XFS_MODE=all-pass
set +u
output=$(run_live_xfs "$xfs_pass_logs" "$LIVE_XFS_SUITE" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
assert_eq "$status" "0" "live xfstests all-pass exit status"
assert_contains "$(cat "$xfs_pass_logs/xfstests-metadata.txt")" "outcome=pass" "live xfstests all-pass outcome"
assert_contains "$(cat "$xfs_pass_logs/xfstests-results.tsv")" $'fuse-xfstests-sync\trun-xfstests.sh --variant sync\tpass\t0' "live xfstests sync summary row"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$xfs_pass_logs/xfstests-results.tsv")" "8" "live xfstests all-pass phase and variant rows"
ok "live xfstests runner reports fully passing phases as pass"

xfs_port_logs="$TMP_ROOT/xfs-port-logs"
MOCK_XFS_MODE=port-failure
set +u
output=$(run_live_xfs "$xfs_port_logs" "$LIVE_XFS_SUITE" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
MOCK_XFS_MODE=known-limitations
if [ "$status" -eq 0 ]; then
    fail "live xfstests unexpected fixture failure must fail"
fi
assert_contains "$(cat "$xfs_port_logs/xfstests-metadata.txt")" "outcome=fail" "live xfstests port failure outcome"
assert_contains "$(cat "$xfs_port_logs/xfstests-results.tsv")" $'fuse-xfstests-sync-main-generic/999\tupstream xfstests case generic/999\tport-failure' "live xfstests port failure case row"
ok "live xfstests runner fails unexpected fixture/toolchain failures as port-failure"

xfs_missing_logs="$TMP_ROOT/xfs-missing-logs"
MOCK_XFS_MODE=missing-summary
set +u
output=$(run_live_xfs "$xfs_missing_logs" "$LIVE_XFS_SUITE" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
MOCK_XFS_MODE=known-limitations
if [ "$status" -eq 0 ]; then
    fail "live xfstests missing phase summary must be not-verified"
fi
assert_contains "$(cat "$xfs_missing_logs/xfstests-metadata.txt")" "outcome=not-verified" "live xfstests missing summary outcome"
assert_contains "$(cat "$xfs_missing_logs/xfstests-results.tsv")" "produced no xfstests summary line" "live xfstests missing summary note"
ok "live xfstests runner reports missing phase summaries as not-verified"

xfs_prereq_logs="$TMP_ROOT/xfs-prereq-logs"
set +u
output=$(run_live_xfs "$xfs_prereq_logs" "$TMP_ROOT/no-such-fuse-xfstests" "$CI_STATUS_OK" 2>&1)
status=$?
set -u
if [ "$status" -eq 0 ]; then
    fail "live xfstests missing suite must be not-verified"
fi
assert_contains "$(cat "$xfs_prereq_logs/xfstests-metadata.txt")" "outcome=not-verified" "live xfstests missing suite outcome"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "not-verified" { n++ } END { print n + 0 }' "$xfs_prereq_logs/xfstests-results.tsv")" "2" "live xfstests missing suite both variants not-verified"
assert_eq "$(awk -F '\t' 'NR > 1 && $3 == "pass" { n++ } END { print n + 0 }' "$xfs_prereq_logs/xfstests-results.tsv")" "0" "live xfstests missing suite records no pass"
ok "live xfstests runner reports missing prerequisites as not-verified"

WORKFLOW="$REPO_ROOT/.github/workflows/live-linux.yml"
assert_file "$WORKFLOW"
if grep -Eq '^[[:space:]]*pull_request:' "$WORKFLOW"; then
    fail "live workflow must not run on pull_request"
fi
if grep -Eq 'secrets\.' "$WORKFLOW"; then
    fail "live workflow must not reference secrets"
fi
assert_contains "$(cat "$WORKFLOW")" "workflow_dispatch:" "live workflow dispatch trigger"
assert_contains "$(cat "$WORKFLOW")" "- task/parity-integration" "live workflow integration-branch trigger"
assert_contains "$(cat "$WORKFLOW")" "ubuntu-24.04-arm" "live workflow arm64 runner"
assert_contains "$(cat "$WORKFLOW")" "cf8ed8424b7a6bf28425c3464ba9f4d4c005bd0a3c424a14df612ece0e28878a" "live workflow x64 Blood checksum"
assert_contains "$(cat "$WORKFLOW")" "ad4bcbe4fe12e65ca046b0d20f3ee0da6071c7149c9a466cf1626da9133971a8" "live workflow arm64 Blood checksum"
assert_contains "$(cat "$WORKFLOW")" "actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1" "live workflow checkout pin"
assert_contains "$(cat "$WORKFLOW")" "sudo -n env" "live workflow privileged root lane"
assert_contains "$(cat "$WORKFLOW")" "run-live-ci-unprivileged.sh" "live workflow unprivileged case"
assert_contains "$(cat "$WORKFLOW")" "continue-on-error: true" "live workflow unprivileged failure does not skip root"
assert_contains "$(cat "$WORKFLOW")" 'if: ${{ !cancelled() }}' "live workflow root lane still runs"
assert_contains "$(cat "$WORKFLOW")" "Enforce live lane outcomes" "live workflow combines both outcomes"
assert_contains "$(cat "$WORKFLOW")" "unprivileged-metadata.txt" "live workflow publishes unprivileged metadata"
assert_contains "$(cat "$WORKFLOW")" "unprivileged-results.tsv" "live workflow publishes unprivileged results"
unpriv_line=$(grep -n 'run-live-ci-unprivileged.sh' "$WORKFLOW" | head -n 1 | cut -d: -f1)
root_line=$(grep -n 'sudo -n env' "$WORKFLOW" | head -n 1 | cut -d: -f1)
if [ -z "$unpriv_line" ] || [ -z "$root_line" ] || [ "$unpriv_line" -ge "$root_line" ]; then
    fail "unprivileged case must run before the privileged root lane"
fi
assert_contains "$(cat "$WORKFLOW")" "Create ephemeral host-suite users" "live workflow creates host-suite users"
assert_contains "$(cat "$WORKFLOW")" "useradd -m" "live workflow creates ephemeral users with useradd"
assert_contains "$(cat "$WORKFLOW")" "fusertest1 fusertest2 fusertestnoallow" "live workflow creates all host-suite users"
assert_contains "$(cat "$WORKFLOW")" "Run privileged host suite config-absent phase" "live workflow has config-absent phase"
assert_contains "$(cat "$WORKFLOW")" "Run privileged host suite config-active phase" "live workflow has config-active phase"
assert_contains "$(cat "$WORKFLOW")" "run-host-suite.sh" "live workflow binds host suite script"
assert_contains "$(cat "$WORKFLOW")" "host-absent" "live workflow hosts config-absent logs"
assert_contains "$(cat "$WORKFLOW")" "host-active" "live workflow hosts config-active logs"
assert_contains "$(cat "$WORKFLOW")" "host-suite-absent-" "live workflow publishes separate absent artifact"
assert_contains "$(cat "$WORKFLOW")" "host-suite-active-" "live workflow publishes separate active artifact"
assert_contains "$(cat "$WORKFLOW")" "Host suite config-absent metadata" "live workflow publishes absent metadata"
assert_contains "$(cat "$WORKFLOW")" "Host suite config-absent results" "live workflow publishes absent results"
assert_contains "$(cat "$WORKFLOW")" "Host suite config-active metadata" "live workflow publishes active metadata"
assert_contains "$(cat "$WORKFLOW")" "Host suite config-active results" "live workflow publishes active results"
assert_contains "$(cat "$WORKFLOW")" "HOST_ABSENT_OUTCOME" "live workflow enforces absent outcome"
assert_contains "$(cat "$WORKFLOW")" "HOST_ACTIVE_OUTCOME" "live workflow enforces active outcome"
assert_contains "$(cat "$WORKFLOW")" "HOST_USERS_OUTCOME" "live workflow enforces user setup outcome"

host_absent_block=$(awk '/name: Run privileged host suite config-absent phase/{flag=1} flag{print} /name: Run privileged host suite config-active phase/{if(flag) exit}' "$WORKFLOW")
host_active_block=$(awk '/name: Run privileged host suite config-active phase/{flag=1} flag{print} /name: Publish live CI metadata/{if(flag) exit}' "$WORKFLOW")
for case_name in direct-no-helper helper-auto-exit no-user-allow-other-sync no-user-allow-other-async; do
    assert_contains "$host_absent_block" "--case $case_name" "config-absent phase selects $case_name"
done
for case_name in allow-root-sync allow-root-async acl-all-helper; do
    assert_contains "$host_active_block" "--case $case_name" "config-active phase selects $case_name"
done
assert_contains "$host_absent_block" "user_allow_other" "config-absent phase checks user_allow_other absence"
assert_not_contains "$host_absent_block" ">> \"\$conf\"" "config-absent phase does not edit fuse.conf"
assert_contains "$host_active_block" "cp -a \"\$conf\" \"\$backup\"" "config-active phase backs up fuse.conf"
assert_contains "$host_active_block" "cp -a \"\$backup\" \"\$conf\"" "config-active phase restores fuse.conf"
assert_contains "$host_active_block" "trap restore EXIT" "config-active phase restores with trap cleanup"
assert_contains "$host_active_block" "user_allow_other" "config-active phase enables user_allow_other"
users_line=$(grep -n 'Create ephemeral host-suite users' "$WORKFLOW" | head -n 1 | cut -d: -f1)
host_absent_line=$(grep -n 'Run privileged host suite config-absent phase' "$WORKFLOW" | head -n 1 | cut -d: -f1)
host_active_line=$(grep -n 'Run privileged host suite config-active phase' "$WORKFLOW" | head -n 1 | cut -d: -f1)
if [ -z "$users_line" ] || [ -z "$host_absent_line" ] || [ -z "$host_active_line" ] || \
   [ "$users_line" -ge "$host_absent_line" ] || [ "$host_absent_line" -ge "$host_active_line" ]; then
    fail "host suite users and config-absent/config-active phases must run in order"
fi
assert_contains "$(cat "$WORKFLOW")" "Ensure pjdfstest prerequisites" "live workflow checks pjdfstest prerequisites"
assert_contains "$(cat "$WORKFLOW")" "Prepare pinned pjdfstest suite" "live workflow prepares pinned pjdfstest"
assert_contains "$(cat "$WORKFLOW")" "prepare-suites.sh --cache \"\$PJDFSTEST_CACHE\" --suite pjdfstest" "live workflow prepares pjdfstest only"
assert_contains "$(cat "$WORKFLOW")" "Run pinned pjdfstest sync and async variants" "live workflow runs pjdfstest variants"
assert_contains "$(cat "$WORKFLOW")" "run-live-pjdfstest.sh" "live workflow binds pjdfstest runner"
assert_contains "$(cat "$WORKFLOW")" "Pinned pjdfstest metadata" "live workflow publishes pjdfstest metadata"
assert_contains "$(cat "$WORKFLOW")" "Pinned pjdfstest results" "live workflow publishes pjdfstest results"
assert_contains "$(cat "$WORKFLOW")" "pjdfstest-\${{ matrix.target }}" "live workflow publishes separate pjdfstest artifact"
assert_contains "$(cat "$WORKFLOW")" "PJDFSTEST_OUTCOME" "live workflow enforces pjdfstest outcome"
assert_contains "$(cat "$WORKFLOW")" "PREPARE_PJDFSTEST_OUTCOME" "live workflow enforces pjdfstest prepare outcome"
assert_contains "$(cat "$WORKFLOW")" "PJDFSTEST_PREREQS_OUTCOME" "live workflow enforces pjdfstest prerequisite outcome"
assert_contains "$(cat "$WORKFLOW")" "Create ephemeral xfstests users" "live workflow creates xfstests users"
assert_contains "$(cat "$WORKFLOW")" "for user in fsgqa fsgqa2" "live workflow creates fsgqa users"
assert_contains "$(cat "$WORKFLOW")" "XFSTESTS_USERS_OUTCOME" "live workflow enforces xfstests user setup"
assert_contains "$(cat "$WORKFLOW")" "Ensure xfstests prerequisites" "live workflow checks xfstests prerequisites"
assert_contains "$(cat "$WORKFLOW")" "Prepare pinned fuse-xfstests suite" "live workflow prepares pinned xfstests"
assert_contains "$(cat "$WORKFLOW")" 'prepare-suites.sh --cache "$XFSTESTS_CACHE" --suite xfstests' "live workflow prepares xfstests only"
assert_contains "$(cat "$WORKFLOW")" "Run pinned xfstests sync and async variants" "live workflow runs xfstests variants"
assert_contains "$(cat "$WORKFLOW")" "run-live-xfstests.sh" "live workflow binds xfstests runner"
assert_contains "$(cat "$WORKFLOW")" "Pinned fuse-xfstests metadata" "live workflow publishes xfstests metadata"
assert_contains "$(cat "$WORKFLOW")" "Pinned fuse-xfstests results" "live workflow publishes xfstests results"
assert_contains "$(cat "$WORKFLOW")" "Pinned fuse-xfstests Not run outcome counts" "live workflow publishes xfstests not-run counts"
assert_contains "$(cat "$WORKFLOW")" "xfstests-\${{ matrix.target }}" "live workflow publishes separate xfstests artifact"
assert_contains "$(cat "$WORKFLOW")" "XFSTESTS_OUTCOME" "live workflow enforces xfstests outcome"
assert_contains "$(cat "$WORKFLOW")" "PREPARE_XFSTESTS_OUTCOME" "live workflow enforces xfstests prepare outcome"
assert_contains "$(cat "$WORKFLOW")" "XFSTESTS_PREREQS_OUTCOME" "live workflow enforces xfstests prerequisite outcome"
assert_contains "$(cat "$WORKFLOW")" "/code/logs" "live workflow prepares upstream xfstests mount log directory"
assert_contains "$(cat "$WORKFLOW")" "Install legacy fusermount helper" "live workflow installs legacy fusermount helper"
assert_contains "$(cat "$WORKFLOW")" "libfuse2t64" "live workflow installs legacy helper runtime library"
assert_contains "$(cat "$WORKFLOW")" "/usr/local/libexec/bfuser-legacy-fuse/fusermount" "live workflow uses extracted legacy helper path"
assert_contains "$(cat "$WORKFLOW")" "LEGACY_FUSERMOUNT_OUTCOME" "live workflow enforces legacy helper install outcome"
assert_contains "$(cat "$WORKFLOW")" "Run legacy fusermount host-suite cases" "live workflow runs legacy fusermount cases"
assert_contains "$(cat "$WORKFLOW")" "--case legacy-helper-sync" "live workflow selects legacy helper sync"
assert_contains "$(cat "$WORKFLOW")" "--case legacy-helper-async" "live workflow selects legacy helper async"
assert_contains "$(cat "$WORKFLOW")" "host-legacy" "live workflow hosts legacy helper logs"
assert_contains "$(cat "$WORKFLOW")" "Host suite legacy fusermount metadata" "live workflow publishes legacy metadata"
assert_contains "$(cat "$WORKFLOW")" "Host suite legacy fusermount results" "live workflow publishes legacy results"
assert_contains "$(cat "$WORKFLOW")" "host-suite-legacy-" "live workflow publishes separate legacy artifact"
assert_contains "$(cat "$WORKFLOW")" "HOST_LEGACY_OUTCOME" "live workflow enforces legacy helper outcome"
prepare_line=$(grep -n 'Prepare pinned pjdfstest suite' "$WORKFLOW" | head -n 1 | cut -d: -f1)
pjdfs_line=$(grep -n 'Run pinned pjdfstest sync and async variants' "$WORKFLOW" | head -n 1 | cut -d: -f1)
if [ -z "$prepare_line" ] || [ -z "$pjdfs_line" ] || [ "$prepare_line" -ge "$pjdfs_line" ]; then
    fail "pjdfstest prepare must run before pjdfstest variants"
fi
if grep -q 'prepare-suites.sh.*--suite pjdfstest.*xfstests' "$WORKFLOW"; then
    fail "pjdfstest prepare step must not build xfstests"
fi
xfstests_prereqs_line=$(grep -n 'Ensure xfstests prerequisites' "$WORKFLOW" | head -n 1 | cut -d: -f1)
legacy_fuse_line=$(grep -n 'Install legacy fusermount helper' "$WORKFLOW" | head -n 1 | cut -d: -f1)
host_legacy_line=$(grep -n 'Run legacy fusermount host-suite cases' "$WORKFLOW" | head -n 1 | cut -d: -f1)
prepare_xfs_line=$(grep -n 'Prepare pinned fuse-xfstests suite' "$WORKFLOW" | head -n 1 | cut -d: -f1)
xfs_line=$(grep -n 'Run pinned xfstests sync and async variants' "$WORKFLOW" | head -n 1 | cut -d: -f1)
if [ -z "$xfstests_prereqs_line" ] || [ -z "$legacy_fuse_line" ] || [ -z "$host_legacy_line" ] || [ -z "$prepare_xfs_line" ] || [ -z "$xfs_line" ] || \
   [ "$xfstests_prereqs_line" -ge "$legacy_fuse_line" ] || [ "$legacy_fuse_line" -ge "$host_legacy_line" ] || \
   [ "$host_legacy_line" -ge "$prepare_xfs_line" ] || [ "$prepare_xfs_line" -ge "$xfs_line" ]; then
    fail "xfstests prerequisites, legacy helper install/run, xfstests prepare, and xfstests run must run in order"
fi
ok "live workflow is dispatch/integration-branch scoped, pinned, secret-free, and preserves both lanes, host-suite phases, legacy helper, pjdfstest, and xfstests"

# --- help and preparation script checks ------------------------------------

for script in "$LIVE_DIR/prepare-suites.sh" "$LIVE_DIR/run-pjdfstest.sh" "$LIVE_DIR/run-xfstests.sh" "$LIVE_DIR/run-live-ci.sh" "$LIVE_DIR/probe-fuse-passthrough.sh" "$LIVE_DIR/run-host-suite.sh" "$LIVE_DIR/run-live-pjdfstest.sh" "$LIVE_DIR/run-live-xfstests.sh"; do
    "$script" --help >/dev/null || fail "--help failed for $script"
done
host_case_list=$("$LIVE_DIR/run-host-suite.sh" --list)
for case_name in direct-no-helper helper-auto-exit legacy-helper-sync legacy-helper-async allow-root-sync allow-root-async acl-all-helper no-user-allow-other-sync no-user-allow-other-async; do
    assert_contains "$host_case_list" "$case_name" "host suite lists $case_name"
done
if "$LIVE_DIR/run-host-suite.sh" --case bogus >/dev/null 2>&1; then
    fail "host suite should reject an unknown case"
fi
ok "runners expose help text and host-suite case listing"

printf 'all %d checks passed\n' "$TEST_COUNT"
