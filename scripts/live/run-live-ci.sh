#!/usr/bin/env bash
# Native privileged /dev/fuse live CI lane for bfuser.
#
# Run as root on GNU/Linux. The lane verifies the real environment first, then
# runs the root live-tagged Blood tests and the verified example smoke commands.
# Feature-dependent passthrough smokes are gated by an explicit kernel/device
# probe and reported as not-applicable when a valid kernel lacks passthrough.
# Missing prerequisites are recorded as not-verified and fail the lane; skips
# never count as a pass. Pinned pjdfstest and fuse-xfstests run in separate
# required CI steps; this root lane records their status separately.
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
records metadata, root live-tagged tests, and the verified example smoke
commands under DIR, then exits non-zero unless every required case passed.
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
    printf 'suite=pjdfstest status=separate-pjdfstest-step reason=see pjdfstest/pjdfstest-metadata.txt and pjdfstest-results.tsv; root-lane outcome excludes it\n'
    printf 'suite=fuse-xfstests status=separate-xfstests-step reason=see xfstests/xfstests-metadata.txt and xfstests-results.tsv; root-lane outcome excludes it\n'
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

smoke_cases() {
    cat <<'EOF'
hello-sync|examples/hello/smoke.sh|direct mount; synchronous entrypoint
hello-async|examples/hello/smoke.sh --async|direct mount; session-thread async
hello-shared-workers|examples/hello/smoke.sh --n-threads 2|direct mount; 2 shared-FD workers; session-thread sync
hello-cloned-workers|examples/hello/smoke.sh --n-threads 2 --clone-fd|direct mount; 2 cloned-FD workers; session-thread sync
hello-auto-unmount|examples/hello/smoke.sh --auto-unmount --allow-root|AutoUnmount helper; --allow-root
async-hello-default|examples/async_hello/smoke.sh|direct mount; dedicated session-thread async entrypoint
async-hello-shared-workers|examples/async_hello/smoke.sh --n-threads 2|direct mount; 2 shared-FD session-thread workers
async-hello-cloned-workers|examples/async_hello/smoke.sh --n-threads 2 --clone-fd|direct mount; 2 cloned-FD session-thread workers
async-hello-auto-unmount|examples/async_hello/smoke.sh --auto-unmount --allow-root|AutoUnmount helper; --allow-root; session-thread entrypoint
null-sync|examples/null/smoke.sh|direct mount; synchronous entrypoint
null-shared-workers|examples/null/smoke.sh --n-threads 2|direct mount; 2 shared-FD workers
null-cloned-workers|examples/null/smoke.sh --n-threads 2 --clone-fd|direct mount; 2 cloned-FD workers
null-auto-unmount|examples/null/smoke.sh --auto-unmount --allow-root|AutoUnmount helper; --allow-root
simple-sync|examples/simple/smoke.sh|direct mount; synchronous entrypoint; nosuid,nodev
simple-async|examples/simple/smoke.sh --async|direct mount; session-thread async
simple-direct-io|examples/simple/smoke.sh --direct-io|direct mount; direct-io entrypoint
simple-shared-workers|examples/simple/smoke.sh --n-threads 2|direct mount; 2 shared-FD workers
simple-cloned-workers|examples/simple/smoke.sh --n-threads 2 --clone-fd|direct mount; 2 cloned-FD workers
simple-suid-dev|examples/simple/smoke.sh --suid --dev|direct mount; cleared nosuid and nodev mount flags
simple-auto-unmount|examples/simple/smoke.sh --auto-unmount|AutoUnmount helper; simple fixture smoke
simple-persistence-sync|examples/simple/persistence_smoke.sh|direct mount; --data-dir persistence and exclusive-lock smoke; synchronous entrypoint
simple-persistence-async|examples/simple/persistence_smoke.sh --async|direct mount; --data-dir persistence and exclusive-lock smoke; session-thread async
simple-symlink-sync|examples/simple/symlink_smoke.sh|direct mount; in-memory and --data-dir symlink persistence; synchronous entrypoint
simple-symlink-async|examples/simple/symlink_smoke.sh --async|direct mount; in-memory and --data-dir symlink persistence; session-thread async
simple-hardlink-sync|examples/simple/hardlink_smoke.sh|direct mount; in-memory and --data-dir hardlink persistence; synchronous entrypoint
simple-hardlink-async|examples/simple/hardlink_smoke.sh --async|direct mount; in-memory and --data-dir hardlink persistence; session-thread async
ioctl-sync|examples/ioctl/smoke.sh|direct mount; restricted ioctl smoke
ioctl-auto-unmount|examples/ioctl/smoke.sh --auto-unmount|AutoUnmount helper; restricted ioctl smoke
poll-client|examples/poll_client/smoke.sh|regular-file Linux poll(2) client smoke; no mount
poll-sync|examples/poll/smoke.sh|direct mount; producer notifications and poll_client over mounted fsel
poll-auto-unmount|examples/poll/smoke.sh --auto-unmount|AutoUnmount helper; producer notifications and poll_client over mounted fsel
notify-inval-inode-sync|examples/notify_inval_inode/smoke.sh|direct mount; invalidate-inode clock refresh
notify-inval-inode-store|examples/notify_inval_inode/smoke.sh --notify-store|direct mount; store clock refresh
notify-inval-inode-no-notify|examples/notify_inval_inode/smoke.sh --no-notify|direct mount; disabled-notification clock loop
notify-inval-inode-auto-unmount-store|examples/notify_inval_inode/smoke.sh --auto-unmount --notify-store|AutoUnmount helper; store clock refresh
notify-inval-entry-sync|examples/notify_inval_entry/smoke.sh|direct mount; invalidate-entry clock refresh
notify-inval-entry-only-expire|examples/notify_inval_entry/smoke.sh --only-expire|direct mount; expire-entry clock refresh
notify-inval-entry-no-notify|examples/notify_inval_entry/smoke.sh --no-notify|direct mount; disabled-notification clock loop
notify-inval-entry-auto-unmount-only-expire|examples/notify_inval_entry/smoke.sh --auto-unmount --only-expire|AutoUnmount helper; expire-entry clock refresh
passthrough-sync|examples/passthrough/smoke.sh|direct mount; FUSE_PASSTHROUGH backing reuse and bytes
passthrough-async|examples/passthrough/smoke.sh --async|direct mount; session-thread async; FUSE_PASSTHROUGH backing reuse and bytes
passthrough-auto-unmount|examples/passthrough/smoke.sh --auto-unmount --allow-root|AutoUnmount helper; --allow-root; FUSE_PASSTHROUGH backing reuse and bytes
passthrough-fork-sync|examples/passthrough_fork/smoke.sh|direct mount; forked broker and FUSE_PASSTHROUGH backing reuse and bytes
passthrough-fork-async|examples/passthrough_fork/smoke.sh --async|direct mount; session-thread async; forked broker and FUSE_PASSTHROUGH backing reuse and bytes
passthrough-fork-auto-unmount|examples/passthrough_fork/smoke.sh --auto-unmount --allow-root|AutoUnmount helper; --allow-root; forked broker and FUSE_PASSTHROUGH backing reuse and bytes
EOF
}

OPTIONAL_NOT_APPLICABLE=0

record_all_not_verified() {
    local reason=$1 name args notes
    record_result root-live-tests "blood test --no-color --show-output --tag live --skip-tag live-unprivileged" not-verified - "$reason; root live-tagged tests; excludes live-unprivileged"
    while IFS='|' read -r name args notes; do
        [ -n "$name" ] || continue
        record_result "$name" "bash $args" not-verified - "$reason; $notes"
    done < <(smoke_cases)
}

print_and_finish() {
    local outcome=$1 rc=$2
    meta finished_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    meta optional_not_applicable_cases "${OPTIONAL_NOT_APPLICABLE:-0}"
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
meta backing_mode "FUSE backing for gated passthrough example smokes; simple --data-dir uses persistent snapshots; root live suite includes privileged backing passthrough test"
meta suite_revisions "bfuser ${repo_revision} root live tests and examples/hello, async_hello, null, simple, ioctl, poll, poll_client, notify_inval_inode, notify_inval_entry, passthrough, passthrough_fork smoke; pinned pjdfstest runs in separate pjdfstest step; pinned fuse-xfstests runs in separate xfstests step"
meta filters_and_exclusions "root live tests: --tag live --skip-tag live-unprivileged with --show-output; forty-five verified example smoke and persistence commands; passthrough smokes gated by explicit kernel/device probe and reported not-applicable when absent; pinned pjdfstest and fuse-xfstests in separate required steps"
meta posix_suites_status "pjdfstest-separate;fuse-xfstests-separate"
meta posix_suites_reason "pjdfstest and fuse-xfstests are bound in separate required CI steps; see their metadata/results artifacts"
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

run_passthrough_probe() {
    local probe="$SCRIPT_DIR/probe-fuse-passthrough.sh"
    local log="$LOG_DIR/passthrough-probe.log"
    local rc evidence
    printf '=== passthrough-prerequisite-probe: %s --device %s\n' "$probe" "$LIVE_DEV_FUSE"
    bash "$probe" --device "$LIVE_DEV_FUSE" >"$log" 2>&1
    rc=$?
    cat "$log" || true
    evidence=$(grep -E '^probe: (fuse_passthrough_offered|backing_open|result)=' "$log" 2>/dev/null | tr '\n' '; ' | sed 's/; *$//' || true)
    [ -n "$evidence" ] || evidence="probe exit $rc; see passthrough-probe.log"
    meta passthrough_probe_log "$log"
    meta passthrough_probe_evidence "$evidence"
    case "$rc" in
        0)
            PASSTHROUGH_STATUS=supported
            meta passthrough_prerequisite supported
            ;;
        2)
            PASSTHROUGH_STATUS=not-applicable
            meta passthrough_prerequisite not-applicable
            meta passthrough_unavailable_reason "$evidence"
            ;;
        *)
            PASSTHROUGH_STATUS=not-verified
            meta passthrough_prerequisite not-verified
            meta passthrough_unavailable_reason "$evidence"
            OVERALL_NOT_VERIFIED=1
            ;;
    esac
    case "$PASSTHROUGH_STATUS" in
        supported) ;;
        not-applicable)
            PASSTHROUGH_ROW_OUTCOME=not-applicable
            PASSTHROUGH_ROW_NOTES="not-applicable: kernel/device passthrough prerequisite absent ($evidence); see passthrough-probe.log"
            ;;
        *)
            PASSTHROUGH_ROW_OUTCOME=not-verified
            PASSTHROUGH_ROW_NOTES="not-verified: kernel/device passthrough prerequisite probe could not establish support ($evidence); see passthrough-probe.log"
            ;;
    esac
}

run_smoke_cases() {
    local name args notes
    while IFS='|' read -r name args notes; do
        [ -n "$name" ] || continue
        case "$name" in
            passthrough-*|passthrough-fork-*)
                if [ "$PASSTHROUGH_STATUS" = "supported" ]; then
                    run_smoke_case "$name" "$notes" $args
                else
                    record_result "$name" "bash $args" "$PASSTHROUGH_ROW_OUTCOME" - "$PASSTHROUGH_ROW_NOTES"
                    if [ "$PASSTHROUGH_ROW_OUTCOME" = "not-applicable" ]; then
                        OPTIONAL_NOT_APPLICABLE=$((OPTIONAL_NOT_APPLICABLE + 1))
                    elif [ "$PASSTHROUGH_ROW_OUTCOME" = "not-verified" ]; then
                        OVERALL_NOT_VERIFIED=1
                    fi
                fi
                ;;
            *)
                run_smoke_case "$name" "$notes" $args
                ;;
        esac
    done < <(smoke_cases)
}

run_root_live_tests
run_passthrough_probe
run_smoke_cases

if [ "$OVERALL_FAILED" -ne 0 ]; then
    meta outcome_reason "one or more live cases failed"
    print_and_finish fail 1
fi
if [ "$OVERALL_NOT_VERIFIED" -ne 0 ]; then
    meta outcome_reason "one or more live cases skipped a missing prerequisite"
    print_and_finish not-verified 1
fi
print_and_finish pass 0
