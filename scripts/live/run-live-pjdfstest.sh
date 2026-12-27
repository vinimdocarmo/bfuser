#!/usr/bin/env bash
# Native privileged pjdfstest live CI runner through examples/simple.
#
# Run as root on GNU/Linux with /dev/fuse, a usable mount helper, the pinned
# built pjdfstest checkout, and examples/simple. Runs both required variants
# (sync and async-session-thread), each with a fresh disposable --data-dir and
# mount, invokes run-pjdfstest.sh, verifies a real no-skip PASS, unmounts and
# cleans up on success or failure, and records separate metadata/results/logs.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
. "$SCRIPT_DIR/lib/live-common.sh"

LIVE_DEV_FUSE="${BFUSER_LIVE_DEV_FUSE:-/dev/fuse}"
LIVE_PROC_STATUS="${BFUSER_LIVE_PROC_STATUS:-/proc/self/status}"
LIVE_PROC_FILESYSTEMS="${BFUSER_LIVE_PROC_FILESYSTEMS:-/proc/filesystems}"
LIVE_UID_MAP="${BFUSER_LIVE_UID_MAP:-/proc/self/uid_map}"
LIVE_GID_MAP="${BFUSER_LIVE_GID_MAP:-/proc/self/gid_map}"
LIVE_FUSE_CONF="${BFUSER_LIVE_FUSE_CONF:-/etc/fuse.conf}"

usage() {
    cat <<'EOF'
Usage: run-live-pjdfstest.sh --log-dir DIR --suite-dir DIR

Run both required pinned pjdfstest variants through examples/simple as root on
GNU/Linux. Each variant launches examples/simple with a fresh disposable
--data-dir and mount using --suid --dev --auto-unmount (plus --async for the
session-thread variant), runs run-pjdfstest.sh, validates a no-skip PASS,
unmounts and cleans up on success or failure, and writes pjdfstest metadata,
results, and logs under DIR. Missing prerequisites are not-verified; actual
test or launcher failures are fail. Neither ever counts as a pass.
EOF
}

LOG_DIR=""
SUITE_DIR=""
while [ $# -gt 0 ]; do
    case "$1" in
        --log-dir)
            [ $# -ge 2 ] || die "--log-dir requires a directory"
            LOG_DIR=$2
            shift 2
            ;;
        --suite-dir)
            [ $# -ge 2 ] || die "--suite-dir requires a directory"
            SUITE_DIR=$2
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

if [ -z "$LOG_DIR" ]; then
    LOG_DIR="${RUNNER_TEMP:-/tmp}/bfuser-pjdfstest"
fi
case "$LOG_DIR" in
    /*) ;;
    *) die "--log-dir must be an absolute path: $LOG_DIR" ;;
esac
mkdir -p "$LOG_DIR" || die "could not create log directory: $LOG_DIR"

METADATA="$LOG_DIR/pjdfstest-metadata.txt"
RESULTS="$LOG_DIR/pjdfstest-results.tsv"
: > "$METADATA"
printf 'case\tcommand\toutcome\texit_status\tnotes\n' > "$RESULTS"

sanitize_one_line() {
    printf '%s' "$1" | tr '\n\r\t' '   ' | sed 's/[[:space:]]*$//'
}

meta() {
    local key=$1 value=${2:-}
    value=$(sanitize_one_line "$value")
    printf '%s=%s\n' "$key" "$value" >> "$METADATA"
}

record_result() {
    local name=$1 command=$2 outcome=$3 exit_status=$4 notes=${5:-}
    printf '%s\t%s\t%s\t%s\t%s\n' \
        "$(sanitize_one_line "$name")" \
        "$(sanitize_one_line "$command")" \
        "$outcome" \
        "$exit_status" \
        "$(sanitize_one_line "$notes")" >> "$RESULTS"
}

case_command() {
    local variant=$1 api=""
    if [ "$variant" = "async-session-thread" ]; then
        api=" --async"
    fi
    printf 'run-pjdfstest.sh --variant %s (examples/simple --data-dir DATA --mount-point MNT --suid --dev --auto-unmount%s)' "$variant" "$api"
}

print_and_finish() {
    local outcome=$1 rc=$2
    meta finished_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    meta runtime_seconds "${TOTAL_RUNTIME_SECONDS:-0}"
    meta outcome "$outcome"
    printf '\n--- pjdfstest live CI metadata ---\n'
    cat "$METADATA"
    printf '\n--- pjdfstest live CI results ---\n'
    cat "$RESULTS"
    exit "$rc"
}

HELPER=""
HELPER_SOURCE=""
CURRENT_PID=""
CURRENT_MNT=""
CURRENT_RUN_ROOT=""

helper_unmount() {
    local mnt=$1
    if [ -n "$HELPER" ] && [ -x "$HELPER" ]; then
        "$HELPER" -u -q -z -- "$mnt" >>"$LOG_DIR/helper.log" 2>&1 || true
    fi
    if mount_fstype_for "$mnt" >/dev/null 2>&1 && command -v umount >/dev/null 2>&1; then
        umount -l -- "$mnt" >>"$LOG_DIR/helper.log" 2>&1 || true
    fi
}

cleanup_current() {
    local i
    if [ -n "$CURRENT_MNT" ] && mount_fstype_for "$CURRENT_MNT" >/dev/null 2>&1; then
        helper_unmount "$CURRENT_MNT"
    fi
    if [ -n "$CURRENT_PID" ] && kill -0 "$CURRENT_PID" 2>/dev/null; then
        for i in $(seq 1 100); do
            kill -0 "$CURRENT_PID" 2>/dev/null || break
            sleep 0.02
        done
        if kill -0 "$CURRENT_PID" 2>/dev/null; then
            kill "$CURRENT_PID" 2>/dev/null || true
        fi
        wait "$CURRENT_PID" 2>/dev/null || true
    fi
    if [ -n "$CURRENT_RUN_ROOT" ] && [ -d "$CURRENT_RUN_ROOT" ]; then
        if [ -n "$CURRENT_MNT" ] && mount_fstype_for "$CURRENT_MNT" >/dev/null 2>&1; then
            warn "leaving mounted pjdfstest run directory in place: $CURRENT_RUN_ROOT"
        else
            rm -rf "$CURRENT_RUN_ROOT" || true
        fi
    fi
    CURRENT_PID=""
    CURRENT_MNT=""
    CURRENT_RUN_ROOT=""
}
trap cleanup_current EXIT

STARTED_EPOCH=$(date +%s)
TOTAL_RUNTIME_SECONDS=0
meta started_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
meta run_id "${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-0}"
meta workflow "${GITHUB_WORKFLOW:-local}"
meta job "${GITHUB_JOB:-local}"
meta runner_label "${RUNNER_LABEL:-unknown}"
meta runner_name "${RUNNER_NAME:-unknown}"
meta runner_os "${RUNNER_OS:-unknown}"
meta runner_arch "${RUNNER_ARCH:-unknown}"
meta runner_environment "${RUNNER_ENVIRONMENT:-unknown}"
meta runner_image_os "${ImageOS:-unknown}"
meta runner_image_version "${ImageVersion:-unknown}"

repo_revision="${GITHUB_SHA:-}"
if [ -z "$repo_revision" ]; then
    repo_revision=$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || true)
fi
[ -n "$repo_revision" ] || repo_revision=unknown
meta bfuser_revision "$repo_revision"

actual_system=$(uname -s 2>/dev/null || printf unknown)
actual_machine=$(uname -m 2>/dev/null || printf unknown)
kernel_release=$(uname -r 2>/dev/null || printf unknown)
meta target "$(target_slug)"
meta expected_target "${EXPECTED_TARGET:-unspecified}"
meta machine "$actual_machine"
meta expected_machine "${EXPECTED_MACHINE:-unspecified}"
meta kernel "$actual_system $kernel_release $actual_machine"
meta kernel_release "$kernel_release"
if command -v ldd >/dev/null 2>&1; then
    meta libc "$(ldd --version 2>&1 | head -n 1)"
else
    meta libc unavailable
fi
if [ -r /etc/os-release ]; then
    meta os_release "$(grep -E '^PRETTY_NAME=' /etc/os-release 2>/dev/null | head -n 1 | sed 's/^PRETTY_NAME=//; s/^"//; s/"$//')"
else
    meta os_release unavailable
fi

PREREQ_OK=1
PREREQ_REASONS=""
prereq_fail() {
    PREREQ_OK=0
    if [ -n "$PREREQ_REASONS" ]; then
        PREREQ_REASONS="$PREREQ_REASONS; $1"
    else
        PREREQ_REASONS=$1
    fi
}

if [ "$actual_system" != "Linux" ]; then
    meta linux_host no
    prereq_fail "missing prerequisite: native GNU/Linux host (got ${actual_system})"
else
    meta linux_host yes
fi
if [ -n "${EXPECTED_MACHINE:-}" ] && [ "$actual_machine" != "$EXPECTED_MACHINE" ]; then
    meta machine_check failed
    prereq_fail "machine mismatch: expected $EXPECTED_MACHINE, got $actual_machine"
else
    meta machine_check ok
fi
if [ -n "${EXPECTED_TARGET:-}" ] && [ "$(target_slug)" != "$EXPECTED_TARGET" ]; then
    meta target_check failed
    prereq_fail "target mismatch: expected $EXPECTED_TARGET, got $(target_slug)"
else
    meta target_check ok
fi

blood_path=$(command -v blood 2>/dev/null || true)
meta blood_path "${blood_path:-missing}"
if [ -z "$blood_path" ]; then
    meta blood_version missing
    prereq_fail "missing prerequisite: blood command"
else
    blood_version=$(blood --version 2>&1 | head -n 1 || true)
    [ -n "$blood_version" ] || blood_version=unknown
    meta blood_version "$blood_version"
    if [ -n "${EXPECTED_BLOOD_VERSION:-}" ]; then
        case "$blood_version" in
            "blood ${EXPECTED_BLOOD_VERSION} "*) meta blood_version_check ok ;;
            *)
                meta blood_version_check failed
                prereq_fail "unexpected Blood version: $blood_version (expected $EXPECTED_BLOOD_VERSION)"
                ;;
        esac
    else
        meta blood_version_check not-configured
    fi
fi

if [ ! -e "$LIVE_DEV_FUSE" ]; then
    meta dev_fuse missing
    meta dev_fuse_open missing
    prereq_fail "missing prerequisite: $LIVE_DEV_FUSE is missing"
elif [ ! -c "$LIVE_DEV_FUSE" ]; then
    meta dev_fuse not-character-device
    meta dev_fuse_open failed
    prereq_fail "missing prerequisite: $LIVE_DEV_FUSE is not a character device"
elif ! ( exec 9<>"$LIVE_DEV_FUSE" ) 2>/dev/null; then
    meta dev_fuse open-failed
    meta dev_fuse_open failed
    prereq_fail "missing prerequisite: $LIVE_DEV_FUSE could not be opened"
else
    meta dev_fuse "character-device; $(ls -l "$LIVE_DEV_FUSE" 2>/dev/null || true)"
    meta dev_fuse_open ok
fi
if [ -r "$LIVE_PROC_FILESYSTEMS" ] && grep -Eq '[[:space:]]fuse([[:space:]]|$)' "$LIVE_PROC_FILESYSTEMS"; then
    meta fuse_filesystem "$(grep -E '[[:space:]]fuse([[:space:]]|$)' "$LIVE_PROC_FILESYSTEMS" | head -n 1 || true)"
    meta fuse_filesystem_check ok
else
    meta fuse_filesystem missing
    meta fuse_filesystem_check failed
    prereq_fail "missing prerequisite: fuse not listed in $LIVE_PROC_FILESYSTEMS"
fi

real_uid=$(id -u 2>/dev/null || printf unknown)
uid_line=""
cap_eff=""
cap_bnd=""
if [ -r "$LIVE_PROC_STATUS" ]; then
    uid_line=$(grep '^Uid:' "$LIVE_PROC_STATUS" | head -n 1 || true)
    cap_eff=$(awk '/^CapEff:/ { print $2; exit }' "$LIVE_PROC_STATUS" 2>/dev/null || true)
    cap_bnd=$(awk '/^CapBnd:/ { print $2; exit }' "$LIVE_PROC_STATUS" 2>/dev/null || true)
    meta proc_uid "$uid_line"
else
    meta proc_uid unreadable
fi
effective_uid=$(printf '%s\n' "$uid_line" | awk '{ print $3 }' 2>/dev/null || true)
[ -n "$effective_uid" ] || effective_uid=unknown
meta privilege_uid "$real_uid"
meta privilege_euid "$effective_uid"
meta cap_eff "${cap_eff:-missing}"
meta cap_bnd "${cap_bnd:-missing}"
uid_map_text=$(tr '\n' ';' < "$LIVE_UID_MAP" 2>/dev/null || true)
gid_map_text=$(tr '\n' ';' < "$LIVE_GID_MAP" 2>/dev/null || true)
uid_map_text=$(printf '%s' "$uid_map_text" | sed 's/;*$//')
gid_map_text=$(printf '%s' "$gid_map_text" | sed 's/;*$//')
meta uid_map "${uid_map_text:-missing}"
meta gid_map "${gid_map_text:-missing}"
user_namespace=custom
if [ -r "$LIVE_UID_MAP" ] && [ -r "$LIVE_GID_MAP" ] &&
   awk 'NF == 3 && $1 == 0 && $2 == 0 && $3 == 4294967295 { found = 1 } END { exit !(found && NR == 1) }' "$LIVE_UID_MAP" 2>/dev/null &&
   awk 'NF == 3 && $1 == 0 && $2 == 0 && $3 == 4294967295 { found = 1 } END { exit !(found && NR == 1) }' "$LIVE_GID_MAP" 2>/dev/null; then
    user_namespace=initial
fi
meta user_namespace "$user_namespace"
if [ "$real_uid" != "0" ] || [ "$effective_uid" != "0" ]; then
    meta root_check failed
    prereq_fail "missing prerequisite: uid 0/euid 0 (got uid=$real_uid euid=$effective_uid)"
else
    meta root_check ok
fi
meta privilege "uid=$real_uid euid=$effective_uid cap_eff=${cap_eff:-missing} cap_bnd=${cap_bnd:-missing} user_namespace=$user_namespace"

if [ -n "${FUSERMOUNT_PATH:-}" ]; then
    HELPER=$FUSERMOUNT_PATH
    HELPER_SOURCE=FUSERMOUNT_PATH
else
    for candidate in fusermount3 fusermount /sbin/fusermount3 /sbin/fusermount /bin/fusermount3 /bin/fusermount; do
        case "$candidate" in
            /*)
                if [ -x "$candidate" ]; then HELPER=$candidate; HELPER_SOURCE=path; break; fi
                ;;
            *)
                resolved=$(command -v "$candidate" 2>/dev/null || true)
                if [ -n "$resolved" ] && [ -x "$resolved" ]; then HELPER=$resolved; HELPER_SOURCE=path; break; fi
                ;;
        esac
    done
fi
if [ -z "$HELPER" ]; then
    meta fuse_helper missing
    meta fuse_helper_path missing
    prereq_fail "missing prerequisite: no FUSE mount helper (fusermount3/fusermount)"
elif [ ! -x "$HELPER" ]; then
    meta fuse_helper missing
    meta fuse_helper_path "$HELPER"
    meta fuse_helper_detail not-executable
    prereq_fail "missing prerequisite: FUSE mount helper is not executable: $HELPER"
else
    "$HELPER" -h >/dev/null 2>&1
    helper_probe_rc=$?
    if [ "$helper_probe_rc" -eq 126 ] || [ "$helper_probe_rc" -eq 127 ]; then
        meta fuse_helper spawn-failed
        meta fuse_helper_path "$HELPER"
        meta fuse_helper_detail execution-failed
        prereq_fail "missing prerequisite: FUSE mount helper could not be executed: $HELPER"
    else
        helper_version=$("$HELPER" -V 2>&1 | head -n 1 || true)
        [ -n "$helper_version" ] || helper_version=unknown
        meta fuse_helper_path "$HELPER"
        meta fuse_helper_source "$HELPER_SOURCE"
        meta fuse_helper_version "$helper_version"
        meta fuse_helper_probe ok
    fi
fi

if [ -r "$LIVE_FUSE_CONF" ]; then
    if grep -Eq '^[[:space:]]*user_allow_other([[:space:]]|$)' "$LIVE_FUSE_CONF"; then
        meta fuse_conf user_allow_other-enabled
    elif grep -Eq '^[[:space:]]*#[[:space:]]*user_allow_other' "$LIVE_FUSE_CONF"; then
        meta fuse_conf user_allow_other-commented
    else
        meta fuse_conf user_allow_other-absent
    fi
else
    meta fuse_conf absent
fi

for cmd in git prove bc openssl dd; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        prereq_fail "missing prerequisite: required command $cmd"
        meta "prerequisite_command_$cmd" missing
    else
        meta "prerequisite_command_$cmd" ok
    fi
done

if [ -n "$SUITE_DIR" ]; then
    export GIT_CONFIG_COUNT=1
    export GIT_CONFIG_KEY_0=safe.directory
    export GIT_CONFIG_VALUE_0="$SUITE_DIR"
fi

meta suite_dir "${SUITE_DIR:-missing}"
if [ -z "$SUITE_DIR" ]; then
    prereq_fail "missing prerequisite: --suite-dir is required"
elif [ ! -d "$SUITE_DIR" ]; then
    prereq_fail "missing prerequisite: pjdfstest suite directory does not exist: $SUITE_DIR"
else
    suite_error=$( (verify_git_pin "$SUITE_DIR" "$PJDFSTEST_REVISION" pjdfstest && [ -x "$SUITE_DIR/pjdfstest" ]) 2>&1 ) || suite_error="${suite_error:-pjdfstest checkout is invalid}"
    if [ -n "${suite_error:-}" ]; then
        meta pjdfstest_suite_check failed
        prereq_fail "missing prerequisite: pinned pjdfstest checkout invalid ($suite_error)"
    else
        meta pjdfstest_suite_check ok
        meta pjdfstest_suite_revision "$PJDFSTEST_REVISION"
    fi
fi

meta suite_revisions "pjdfstest $PJDFSTEST_REVISION; reference $FUSER_REFERENCE_REVISION; no upstream suite edits"
meta filters_and_exclusions "none (upstream Linux pjdfs.sh runs prove -rf over all tests)"
meta mount_mode "helper (AutoUnmount; --suid --dev)"
meta workers "1 default"
meta descriptor_mode "shared (clone_fd false)"
meta connection_kind "owned mount through bfuser.linux.mount_and_serve"
meta backing_mode "none (examples/simple --data-dir uses Blood-native JSON snapshot)"
meta launcher_flags "--data-dir DATA --mount-point MNT --suid --dev --auto-unmount; --async only for async-session-thread"
meta required_variants "sync,async-session-thread"
meta posix_suites_status "pjdfstest-bound"
meta command "$0 --log-dir $LOG_DIR --suite-dir ${SUITE_DIR:-missing}"

record_both_not_verified() {
    local reason=$1
    record_result "pjdfstest-sync" "$(case_command sync)" not-verified - "$reason"
    record_result "pjdfstest-async-session-thread" "$(case_command async-session-thread)" not-verified - "$reason"
}

if [ "$PREREQ_OK" -ne 1 ]; then
    meta prerequisite_result not-verified
    meta outcome_reason "$PREREQ_REASONS"
    record_both_not_verified "$PREREQ_REASONS"
    TOTAL_RUNTIME_SECONDS=$(( $(date +%s) - STARTED_EPOCH ))
    print_and_finish not-verified 1
fi
meta prerequisite_result ok

BUILD_DIR=$(mktemp -d "${TMPDIR:-/tmp}/bfuser-pjdfs-build.XXXXXX" 2>/dev/null || true)
if [ -z "$BUILD_DIR" ]; then
    meta outcome_reason "could not create disposable build directory"
    record_both_not_verified "could not create disposable build directory"
    TOTAL_RUNTIME_SECONDS=$(( $(date +%s) - STARTED_EPOCH ))
    print_and_finish not-verified 1
fi
BIN="$BUILD_DIR/bfuser-example-simple"
meta build_command "blood build bfuser_example_simple.main -o $BIN"
(cd "$REPO_ROOT" && blood build bfuser_example_simple.main -o "$BIN") >"$LOG_DIR/build.log" 2>&1
build_rc=$?
cat "$LOG_DIR/build.log" || true
if [ "$build_rc" -ne 0 ] || [ ! -x "$BIN" ]; then
    rm -rf "$BUILD_DIR" || true
    meta outcome_reason "examples/simple build failed with exit $build_rc"
    record_result "pjdfstest-sync" "$(case_command sync)" fail "$build_rc" "examples/simple build failed"
    record_result "pjdfstest-async-session-thread" "$(case_command async-session-thread)" fail "$build_rc" "examples/simple build failed"
    TOTAL_RUNTIME_SECONDS=$(( $(date +%s) - STARTED_EPOCH ))
    print_and_finish fail 1
fi

validate_pjdfs_log() {
    local log=$1 files tests ok_count
    [ -s "$log" ] || return 1
    grep -Fq 'All tests successful.' "$log" || return 1
    grep -Fq 'Result: PASS' "$log" || return 1
    if grep -Eqi '(^|[[:space:]])not ok([[:space:]]|$)|# *skip|(^|[[:space:]])skipped([[:space:]:]|$)|skipped=|Result: (FAIL|NOTESTS|NO TESTS)' "$log"; then
        return 1
    fi
    files=$(sed -n 's/.*Files=\([0-9][0-9]*\), Tests=\([0-9][0-9]*\).*/\1/p' "$log" | tail -n 1)
    tests=$(sed -n 's/.*Files=\([0-9][0-9]*\), Tests=\([0-9][0-9]*\).*/\2/p' "$log" | tail -n 1)
    ok_count=$(grep -Ec ' ok$' "$log" || true)
    [ -n "$files" ] && [ "$files" -gt 0 ] || return 1
    [ -n "$tests" ] && [ "$tests" -gt 0 ] || return 1
    [ "$ok_count" -eq "$files" ] || return 1
    printf '%s %s %s\n' "$files" "$tests" "$ok_count"
}

mount_mode_for_helper() {
    local name
    name=$(basename "${HELPER:-unknown}" 2>/dev/null || printf unknown)
    case "$name" in
        fusermount3) printf 'fusermount3\n' ;;
        fusermount) printf 'fusermount\n' ;;
        *) printf 'external_fd\n' ;;
    esac
}

OVERALL_FAILED=0
OVERALL_NOT_VERIFIED=0

run_variant() {
    local variant=$1 suffix=$2 api_opt="" results_dir server_out server_err runner_log launched_at duration
    local run_root data mnt fstype mounted rc validation suite_stats files tests ok_count
    local server_rc cleanup_failed outcome notes
    local launcher
    if [ "$variant" = "async-session-thread" ]; then
        api_opt="--async"
    fi
    results_dir="$LOG_DIR/results-$variant"
    server_out="$LOG_DIR/$variant-server.out"
    server_err="$LOG_DIR/$variant-server.err"
    runner_log="$LOG_DIR/$variant-runner.log"
    launched_at=$(date +%s)

    if [ -e "$results_dir" ] || [ -L "$results_dir" ]; then
        if [ ! -d "$results_dir" ] || [ -L "$results_dir" ] || [ -n "$(find "$results_dir" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]; then
            record_result "pjdfstest-$variant" "$(case_command "$variant")" fail - "results directory is not fresh: $results_dir"
            OVERALL_FAILED=1
            return
        fi
    fi
    run_root=$(mktemp -d "${TMPDIR:-/tmp}/bfuser-pjdfs-${variant}.XXXXXX" 2>/dev/null || true)
    if [ -z "$run_root" ]; then
        record_result "pjdfstest-$variant" "$(case_command "$variant")" fail - "could not create disposable run directory"
        OVERALL_FAILED=1
        return
    fi
    data="$run_root/data"
    mnt="$run_root/mnt"
    mkdir -p "$mnt" || {
        rm -rf "$run_root" || true
        record_result "pjdfstest-$variant" "$(case_command "$variant")" fail - "could not create disposable mountpoint"
        OVERALL_FAILED=1
        return
    }
    mnt=$(cd "$mnt" && pwd -P)
    CURRENT_RUN_ROOT=$run_root
    CURRENT_MNT=$mnt
    CURRENT_PID=""

    launcher=("$BIN")
    if [ -n "$api_opt" ]; then
        launcher+=("$api_opt")
    fi
    launcher+=("--data-dir" "$data" "--mount-point" "$mnt" "--suid" "--dev" "--auto-unmount")
    printf '=== pjdfstest-%s launcher: %s\n' "$variant" "${launcher[*]}"
    "${launcher[@]}" >"$server_out" 2>"$server_err" &
    CURRENT_PID=$!

    mounted=0
    for _ in $(seq 1 100); do
        if mount_fstype_for "$mnt" >/dev/null 2>&1; then
            mounted=1
            break
        fi
        if ! kill -0 "$CURRENT_PID" 2>/dev/null; then
            break
        fi
        sleep 0.05
    done
    if [ "$mounted" -ne 1 ]; then
        cat "$server_out" 2>/dev/null || true
        cat "$server_err" 2>/dev/null || true
        cleanup_current
        record_result "pjdfstest-$variant" "$(case_command "$variant")" fail - "examples/simple mount did not appear"
        OVERALL_FAILED=1
        return
    fi
    fstype=$(mount_fstype_for "$mnt" 2>/dev/null || true)
    case "$fstype" in
        fuse|fuse.*|fuseblk) ;;
        *)
            cleanup_current
            record_result "pjdfstest-$variant" "$(case_command "$variant")" fail - "launcher mounted unexpected fstype: ${fstype:-unknown}"
            OVERALL_FAILED=1
            return
            ;;
    esac

    printf '=== pjdfstest-%s suite: run-pjdfstest.sh --mount %s --variant %s\n' "$variant" "$mnt" "$variant"
    bash "$SCRIPT_DIR/run-pjdfstest.sh" --mount "$mnt" --suite-dir "$SUITE_DIR" --results-dir "$results_dir" --variant "$variant" --mount-mode "$(mount_mode_for_helper)" >"$runner_log" 2>&1
    rc=$?
    cat "$runner_log" || true

    validation=1
    suite_stats=$(validate_pjdfs_log "$results_dir/pjdfs.log") || validation=0
    files="?"
    tests="?"
    ok_count="?"
    if [ "$validation" -eq 1 ]; then
        files=$(printf '%s\n' "$suite_stats" | awk '{ print $1 }')
        tests=$(printf '%s\n' "$suite_stats" | awk '{ print $2 }')
        ok_count=$(printf '%s\n' "$suite_stats" | awk '{ print $3 }')
    fi

    cleanup_failed=0
    helper_unmount "$mnt"
    server_rc=0
    if [ -n "$CURRENT_PID" ]; then
        for _ in $(seq 1 200); do
            kill -0 "$CURRENT_PID" 2>/dev/null || break
            sleep 0.025
        done
        if kill -0 "$CURRENT_PID" 2>/dev/null; then
            cleanup_failed=1
            kill "$CURRENT_PID" 2>/dev/null || true
        fi
        if wait "$CURRENT_PID" 2>/dev/null; then
            server_rc=0
        else
            server_rc=$?
        fi
        CURRENT_PID=""
    fi
    if mount_fstype_for "$mnt" >/dev/null 2>&1; then
        cleanup_failed=1
    fi
    duration=$(( $(date +%s) - launched_at ))
    meta "pjdfstest_${suffix}_runtime_seconds" "$duration"
    meta "pjdfstest_${suffix}_suite_exit_status" "$rc"
    meta "pjdfstest_${suffix}_server_exit_status" "$server_rc"
    meta "pjdfstest_${suffix}_cleanup_ok" "$([ "$cleanup_failed" -eq 0 ] && printf yes || printf no)"
    if [ "$validation" -eq 1 ]; then
        meta "pjdfstest_${suffix}_files" "$files"
        meta "pjdfstest_${suffix}_assertions" "$tests"
        meta "pjdfstest_${suffix}_ok_files" "$ok_count"
    fi

    outcome=pass
    notes="pinned pjdfstest passed: files=$files assertions=$tests ok_files=$ok_count runtime=${duration}s server_exit=$server_rc"
    if [ "$rc" -ne 0 ]; then
        outcome=fail
        notes="run-pjdfstest exited $rc; see results-$variant/pjdfs.log"
    elif [ "$validation" -ne 1 ]; then
        outcome=fail
        notes="pjdfstest log missing PASS, contains skips/failures, or file/assertion counts invalid"
    elif [ "$cleanup_failed" -ne 0 ]; then
        outcome=fail
        notes="unmount or server cleanup failed after suite run; server_exit=$server_rc"
    elif [ "$server_rc" -ne 0 ]; then
        outcome=fail
        notes="examples/simple server exited $server_rc after external unmount"
    fi
    record_result "pjdfstest-$variant" "$(case_command "$variant")" "$outcome" "$rc" "$notes"
    if [ "$outcome" != "pass" ]; then
        OVERALL_FAILED=1
    fi
    cleanup_current
}

run_variant sync sync
run_variant async-session-thread async

rm -rf "$BUILD_DIR" || true
TOTAL_RUNTIME_SECONDS=$(( $(date +%s) - STARTED_EPOCH ))

if [ "$OVERALL_FAILED" -ne 0 ]; then
    meta outcome_reason "one or more required pjdfstest variants failed"
    print_and_finish fail 1
fi
if [ "$OVERALL_NOT_VERIFIED" -ne 0 ]; then
    meta outcome_reason "one or more required pjdfstest variants were not verified"
    print_and_finish not-verified 1
fi
print_and_finish pass 0
