#!/usr/bin/env bash
# Native privileged /dev/fuse live CI lane for bfuser.
#
# Run as root on GNU/Linux. The lane verifies the real environment first, then
# runs the root live-tagged Blood tests and the verified hello/null/simple smoke
# commands. Missing prerequisites are recorded as not-verified and fail the
# lane; skips never count as a pass. Pinned pjdfstest and fuse-xfstests remain
# unbound while examples/simple is fixture-incompatible.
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
Usage: run-live-ci.sh [--log-dir DIR]

Run the native privileged /dev/fuse live CI lane as root on GNU/Linux.
Probes /dev/fuse, CAP_SYS_ADMIN, mount permission, and the FUSE helper;
records metadata, root live-tagged tests, and the verified hello/null/simple
smoke commands under DIR, then exits non-zero unless every case passed.
EOF
}

LOG_DIR=""
while [ $# -gt 0 ]; do
    case "$1" in
        --log-dir)
            [ $# -ge 2 ] || die "--log-dir requires a directory"
            LOG_DIR=$2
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
    LOG_DIR="${RUNNER_TEMP:-/tmp}/bfuser-live-ci"
fi
case "$LOG_DIR" in
    /*) ;;
    *) die "--log-dir must be an absolute path: $LOG_DIR" ;;
esac
mkdir -p "$LOG_DIR" || die "could not create log directory: $LOG_DIR"

METADATA="$LOG_DIR/metadata.txt"
RESULTS="$LOG_DIR/results.tsv"
POSIX_STATUS="$LOG_DIR/posix-suites.txt"

: > "$METADATA"
printf 'case\tcommand\toutcome\texit_status\tnotes\n' > "$RESULTS"
{
    printf 'suite=pjdfstest status=not-run reason=fixture-incompatible: examples/simple lacks required extended callbacks; see examples/simple/README.md\n'
    printf 'suite=fuse-xfstests status=not-run reason=fixture-incompatible: examples/simple rejects --idmap/--posix-acl and lacks extended callbacks; see examples/simple/README.md\n'
} > "$POSIX_STATUS"

CLEANUP_PROBE_DIR=""
CLEANUP_PROBE_MOUNTED=0
cleanup() {
    if [ "$CLEANUP_PROBE_MOUNTED" -eq 1 ] && [ -n "$CLEANUP_PROBE_DIR" ]; then
        umount "$CLEANUP_PROBE_DIR" >/dev/null 2>&1 || true
    fi
    if [ -n "$CLEANUP_PROBE_DIR" ] && [ -d "$CLEANUP_PROBE_DIR" ]; then
        rmdir "$CLEANUP_PROBE_DIR" 2>/dev/null || true
    fi
}
trap cleanup EXIT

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

record_all_not_verified() {
    local reason=$1 name command notes
    while IFS='|' read -r name command notes; do
        [ -n "$name" ] || continue
        record_result "$name" "$command" not-verified - "$reason; $notes"
    done <<'EOF'
root-live-tests|blood test --no-color --show-output --tag live --skip-tag live-unprivileged|root live-tagged tests; excludes live-unprivileged
hello-sync|bash examples/hello/smoke.sh|direct mount; synchronous entrypoint
hello-async|bash examples/hello/smoke.sh --async|direct mount; session-thread async
hello-shared-workers|bash examples/hello/smoke.sh --n-threads 2|direct mount; 2 shared-FD workers; session-thread sync
hello-cloned-workers|bash examples/hello/smoke.sh --n-threads 2 --clone-fd|direct mount; 2 cloned-FD workers; session-thread sync
hello-auto-unmount|bash examples/hello/smoke.sh --auto-unmount --allow-root|AutoUnmount helper; --allow-root
null-sync|bash examples/null/smoke.sh|direct mount; synchronous entrypoint
null-shared-workers|bash examples/null/smoke.sh --n-threads 2|direct mount; 2 shared-FD workers
null-cloned-workers|bash examples/null/smoke.sh --n-threads 2 --clone-fd|direct mount; 2 cloned-FD workers
null-auto-unmount|bash examples/null/smoke.sh --auto-unmount --allow-root|AutoUnmount helper; --allow-root
simple-sync|bash examples/simple/smoke.sh|direct mount; synchronous entrypoint; nosuid,nodev
simple-async|bash examples/simple/smoke.sh --async|direct mount; session-thread async
simple-direct-io|bash examples/simple/smoke.sh --direct-io|direct mount; direct-io entrypoint
simple-shared-workers|bash examples/simple/smoke.sh --n-threads 2|direct mount; 2 shared-FD workers
simple-cloned-workers|bash examples/simple/smoke.sh --n-threads 2 --clone-fd|direct mount; 2 cloned-FD workers
simple-suid-dev|bash examples/simple/smoke.sh --suid --dev|direct mount; cleared nosuid and nodev mount flags
simple-auto-unmount|bash examples/simple/smoke.sh --auto-unmount|AutoUnmount helper; simple fixture smoke
simple-persistence-sync|bash examples/simple/persistence_smoke.sh|direct mount; --data-dir persistence and exclusive-lock smoke; synchronous entrypoint
simple-persistence-async|bash examples/simple/persistence_smoke.sh --async|direct mount; --data-dir persistence and exclusive-lock smoke; session-thread async
EOF
}

print_and_finish() {
    local outcome=$1 rc=$2
    meta finished_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    meta outcome "$outcome"
    printf '\n--- live CI metadata ---\n'
    cat "$METADATA"
    printf '\n--- live CI results ---\n'
    cat "$RESULTS"
    printf '\n--- separate pinned POSIX suite status ---\n'
    cat "$POSIX_STATUS"
    exit "$rc"
}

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

actual_system=$(uname -s 2>/dev/null || printf unknown)
actual_machine=$(uname -m 2>/dev/null || printf unknown)
kernel_release=$(uname -r 2>/dev/null || printf unknown)
kernel="$actual_system $kernel_release $actual_machine"
derived_target=$(target_slug)
meta target "$derived_target"
meta expected_target "${EXPECTED_TARGET:-unspecified}"
meta machine "$actual_machine"
meta expected_machine "${EXPECTED_MACHINE:-unspecified}"
meta kernel "$kernel"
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
if [ -n "${EXPECTED_TARGET:-}" ] && [ "$derived_target" != "$EXPECTED_TARGET" ]; then
    meta target_check failed
    prereq_fail "target mismatch: expected $EXPECTED_TARGET, got $derived_target"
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
gid_line=""
cap_eff=""
cap_bnd=""
if [ -r "$LIVE_PROC_STATUS" ]; then
    uid_line=$(grep '^Uid:' "$LIVE_PROC_STATUS" | head -n 1 || true)
    gid_line=$(grep '^Gid:' "$LIVE_PROC_STATUS" | head -n 1 || true)
    cap_eff=$(awk '/^CapEff:/ { print $2; exit }' "$LIVE_PROC_STATUS" 2>/dev/null || true)
    cap_bnd=$(awk '/^CapBnd:/ { print $2; exit }' "$LIVE_PROC_STATUS" 2>/dev/null || true)
    meta proc_uid "$uid_line"
    meta proc_gid "$gid_line"
else
    meta proc_uid unreadable
    meta proc_gid unreadable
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
cap_sys_admin=no
if [ -n "$cap_eff" ] && printf '%s' "$cap_eff" | grep -Eq '^[0-9a-fA-F]+$'; then
    cap_low=$(printf '%s' "$cap_eff" | sed 's/^.*\(........\)$/\1/')
    if [ $((16#$cap_low & 16#200000)) -ne 0 ]; then
        cap_sys_admin=yes
    fi
fi
meta cap_sys_admin "$cap_sys_admin"
if [ "$cap_sys_admin" != "yes" ]; then
    prereq_fail "missing prerequisite: effective CAP_SYS_ADMIN (CapEff=${cap_eff:-missing})"
fi
meta privilege "uid=$real_uid euid=$effective_uid cap_eff=${cap_eff:-missing} cap_bnd=${cap_bnd:-missing} user_namespace=$user_namespace"

probe_dir=$(mktemp -d "${TMPDIR:-/tmp}/bfuser-live-ci-mount.XXXXXX" 2>/dev/null || true)
if [ -z "$probe_dir" ]; then
    meta mount_permission probe-dir-failed
    prereq_fail "mount permission probe could not create a temporary directory"
else
    CLEANUP_PROBE_DIR=$probe_dir
    probe_canonical=$(cd "$probe_dir" && pwd -P)
    if mount -t tmpfs bfuser-live-ci-probe "$probe_canonical" >"$LOG_DIR/mount-probe.log" 2>&1; then
        CLEANUP_PROBE_MOUNTED=1
        probe_fstype=$(mount_fstype_for "$probe_canonical" 2>/dev/null || true)
        if [ "$probe_fstype" = "tmpfs" ]; then
            if umount "$probe_canonical" >/dev/null 2>&1; then
                CLEANUP_PROBE_MOUNTED=0
                meta mount_permission ok
            else
                meta mount_permission umount-failed
                prereq_fail "mount permission probe mounted tmpfs but could not unmount it"
            fi
        else
            if umount "$probe_canonical" >/dev/null 2>&1; then
                CLEANUP_PROBE_MOUNTED=0
            fi
            meta mount_permission "mounted-but-unexpected-fstype=${probe_fstype:-missing}"
            prereq_fail "mount permission probe did not appear as tmpfs in mountinfo"
        fi
    else
        probe_error=$(tr '\n' ';' < "$LOG_DIR/mount-probe.log" 2>/dev/null || true)
        meta mount_permission "denied: ${probe_error:-mount failed}"
        prereq_fail "missing prerequisite: root mount permission probe failed"
    fi
    if [ "$CLEANUP_PROBE_MOUNTED" -eq 0 ]; then
        rmdir "$probe_dir" 2>/dev/null || true
        CLEANUP_PROBE_DIR=""
    fi
fi

helper=""
helper_source=""
if [ -n "${FUSERMOUNT_PATH:-}" ]; then
    helper=$FUSERMOUNT_PATH
    helper_source=FUSERMOUNT_PATH
else
    for candidate in fusermount3 fusermount mount_fusefs /sbin/fusermount3 /sbin/fusermount /sbin/mount_fusefs /bin/fusermount3 /bin/fusermount /bin/mount_fusefs; do
        case "$candidate" in
            /*)
                if [ -x "$candidate" ]; then
                    helper=$candidate
                    helper_source=path
                    break
                fi
                ;;
            *)
                resolved=$(command -v "$candidate" 2>/dev/null || true)
                if [ -n "$resolved" ] && [ -x "$resolved" ]; then
                    helper=$resolved
                    helper_source=path
                    break
                fi
                ;;
        esac
    done
fi
if [ -z "$helper" ]; then
    meta fuse_helper missing
    meta fuse_helper_path missing
    prereq_fail "missing prerequisite: no FUSE mount helper (fusermount3/fusermount)"
elif [ ! -x "$helper" ]; then
    meta fuse_helper missing
    meta fuse_helper_path "$helper"
    meta fuse_helper_detail not-executable
    prereq_fail "missing prerequisite: FUSE mount helper is not executable: $helper"
else
    "$helper" -h >/dev/null 2>&1
    helper_probe_rc=$?
    if [ "$helper_probe_rc" -eq 126 ] || [ "$helper_probe_rc" -eq 127 ]; then
        meta fuse_helper spawn-failed
        meta fuse_helper_path "$helper"
        meta fuse_helper_detail execution-failed
        prereq_fail "missing prerequisite: FUSE mount helper could not be executed: $helper"
    else
        helper_version=$("$helper" -V 2>&1 | head -n 1 || true)
        [ -n "$helper_version" ] || helper_version=unknown
        meta fuse_helper_path "$helper"
        meta fuse_helper_source "$helper_source"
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

meta mount_mode "direct + helper (AutoUnmount smoke uses helper)"
meta workers "1 default plus 2-worker shared and cloned smokes"
meta descriptor_mode "shared default plus shared 2-worker and cloned 2-worker smokes"
meta connection_kind "owned foreground and scoped background mounts through bfuser.linux.mount_and_serve and mount_and_serve_background"
meta backing_mode "none for FUSE backing in examples (simple --data-dir uses persistent snapshots); root live suite includes privileged backing passthrough test"
meta suite_revisions "bfuser ${repo_revision} root live tests and examples/hello, examples/null, examples/simple smoke and persistence smoke; pinned pjdfstest and fuse-xfstests not run"
meta filters_and_exclusions "root live tests: --tag live --skip-tag live-unprivileged with --show-output; eighteen verified hello/null/simple smoke and persistence commands; pinned POSIX suites excluded separately"
meta posix_suites_status "not-run-fixture-incompatible"
meta posix_suites_reason "examples/simple persists a Blood-native snapshot and accepts --suid/--dev but rejects --idmap/--posix-acl and lacks extended callbacks; see examples/simple/README.md"
meta command "$0 --log-dir $LOG_DIR"

if [ "$PREREQ_OK" -ne 1 ]; then
    meta prerequisite_result "not-verified"
    meta outcome_reason "$PREREQ_REASONS"
    record_all_not_verified "$PREREQ_REASONS"
    print_and_finish not-verified 1
fi
meta prerequisite_result ok

OVERALL_FAILED=0
OVERALL_NOT_VERIFIED=0

run_root_live_tests() {
    local log="$LOG_DIR/root-live-tests.log"
    local cmd="blood test --no-color --show-output --tag live --skip-tag live-unprivileged"
    local rc summary picked executed passed failed skipped refused outcome notes field value negotiated_output
    printf '=== root-live-tests: %s\n' "$cmd"
    (cd "$REPO_ROOT" && blood test --no-color --show-output --tag live --skip-tag live-unprivileged) >"$log" 2>&1
    rc=$?
    cat "$log" || true
    negotiated_output=$(grep -m 1 'bfuser-live-notifier entry-invalidation: negotiated=' "$log" 2>/dev/null || true)
    meta root_live_negotiated_output "${negotiated_output:-not-present}"
    summary=$(grep -E '^(ok )?listed=[0-9]+ picked=[0-9]+ executed=[0-9]+ passed=[0-9]+ failed=[0-9]+ skipped=[0-9]+ refused=[0-9]+$' "$log" | tail -n 1 || true)
    picked=0
    executed=0
    passed=0
    failed=0
    skipped=0
    refused=0
    if [ -n "$summary" ]; then
        for field in picked executed passed failed skipped refused; do
            value=$(printf '%s\n' "$summary" | sed -n "s/.* ${field}=\\([0-9][0-9]*\\).*/\\1/p")
            [ -n "$value" ] || value=0
            case "$field" in
                picked) picked=$value ;;
                executed) executed=$value ;;
                passed) passed=$value ;;
                failed) failed=$value ;;
                skipped) skipped=$value ;;
                refused) refused=$value ;;
            esac
        done
    fi
    outcome=pass
    notes="root live tests passed: picked=$picked executed=$executed skipped=0"
    if [ "$rc" -ne 0 ]; then
        outcome=fail
        notes="blood test exited $rc; picked=$picked passed=$passed failed=$failed skipped=$skipped refused=$refused"
    elif [ -z "$summary" ]; then
        outcome=fail
        notes="missing blood test summary line"
    elif [ "$failed" -ne 0 ] || [ "$refused" -ne 0 ]; then
        outcome=fail
        notes="failed=$failed refused=$refused; skipped=$skipped"
    elif [ "$skipped" -ne 0 ]; then
        outcome=not-verified
        notes="skipped=$skipped live test(s); missing prerequisite skips never count as pass"
    elif [ "$picked" -lt 5 ] || [ "$executed" -ne "$picked" ] || [ "$passed" -ne "$picked" ]; then
        outcome=fail
        notes="expected at least 5 root live tests; picked=$picked executed=$executed passed=$passed"
    fi
    record_result root-live-tests "$cmd" "$outcome" "$rc" "$notes"
    if [ "$outcome" = "not-verified" ]; then
        OVERALL_NOT_VERIFIED=1
    elif [ "$outcome" != "pass" ]; then
        OVERALL_FAILED=1
    fi
}

run_smoke_case() {
    local name=$1 notes_desc=$2
    shift 2
    local log="$LOG_DIR/$name.log"
    local cmd="bash $*"
    local rc
    printf '=== %s: %s\n' "$name" "$cmd"
    (cd "$REPO_ROOT" && bash "$@") >"$log" 2>&1
    rc=$?
    cat "$log" || true
    if [ "$rc" -eq 0 ]; then
        record_result "$name" "$cmd" pass 0 "$notes_desc"
    else
        record_result "$name" "$cmd" fail "$rc" "$notes_desc; smoke command failed"
        OVERALL_FAILED=1
    fi
}

run_root_live_tests
run_smoke_case hello-sync "direct mount; synchronous entrypoint" examples/hello/smoke.sh
run_smoke_case hello-async "direct mount; session-thread async" examples/hello/smoke.sh --async
run_smoke_case hello-shared-workers "direct mount; 2 shared-FD workers; session-thread sync" examples/hello/smoke.sh --n-threads 2
run_smoke_case hello-cloned-workers "direct mount; 2 cloned-FD workers; session-thread sync" examples/hello/smoke.sh --n-threads 2 --clone-fd
run_smoke_case hello-auto-unmount "AutoUnmount helper; --allow-root" examples/hello/smoke.sh --auto-unmount --allow-root
run_smoke_case null-sync "direct mount; synchronous entrypoint" examples/null/smoke.sh
run_smoke_case null-shared-workers "direct mount; 2 shared-FD workers" examples/null/smoke.sh --n-threads 2
run_smoke_case null-cloned-workers "direct mount; 2 cloned-FD workers" examples/null/smoke.sh --n-threads 2 --clone-fd
run_smoke_case null-auto-unmount "AutoUnmount helper; --allow-root" examples/null/smoke.sh --auto-unmount --allow-root
run_smoke_case simple-sync "direct mount; synchronous entrypoint; nosuid,nodev" examples/simple/smoke.sh
run_smoke_case simple-async "direct mount; session-thread async" examples/simple/smoke.sh --async
run_smoke_case simple-direct-io "direct mount; direct-io entrypoint" examples/simple/smoke.sh --direct-io
run_smoke_case simple-shared-workers "direct mount; 2 shared-FD workers" examples/simple/smoke.sh --n-threads 2
run_smoke_case simple-cloned-workers "direct mount; 2 cloned-FD workers" examples/simple/smoke.sh --n-threads 2 --clone-fd
run_smoke_case simple-suid-dev "direct mount; cleared nosuid and nodev mount flags" examples/simple/smoke.sh --suid --dev
run_smoke_case simple-auto-unmount "AutoUnmount helper; simple fixture smoke" examples/simple/smoke.sh --auto-unmount
run_smoke_case simple-persistence-sync "direct mount; --data-dir persistence and exclusive-lock smoke; synchronous entrypoint" examples/simple/persistence_smoke.sh
run_smoke_case simple-persistence-async "direct mount; --data-dir persistence and exclusive-lock smoke; session-thread async" examples/simple/persistence_smoke.sh --async

if [ "$OVERALL_FAILED" -ne 0 ]; then
    meta outcome_reason "one or more live cases failed"
    print_and_finish fail 1
fi
if [ "$OVERALL_NOT_VERIFIED" -ne 0 ]; then
    meta outcome_reason "one or more live cases skipped a missing prerequisite"
    print_and_finish not-verified 1
fi
print_and_finish pass 0
