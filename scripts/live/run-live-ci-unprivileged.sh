#!/usr/bin/env bash
# Native unprivileged /dev/fuse helper live CI case for bfuser.
#
# Run as a real non-root user on GNU/Linux. The case verifies the actual
# identity, /dev/fuse, and helper first, then runs the live-unprivileged
# Blood tests on the native engine. It never gains privileges or edits
# /etc/fuse.conf. Results and metadata are written separately from the root
# lane. Missing prerequisites, empty selections, and skips never pass.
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

TEST_CMD="blood test --no-color --show-output --engine native --tag live-unprivileged"

usage() {
    cat <<'EOF'
Usage: run-live-ci-unprivileged.sh [--log-dir DIR]

Run the native unprivileged /dev/fuse helper live CI case as a real non-root
user on GNU/Linux. Probes uid/euid, capabilities, /dev/fuse, and the FUSE
helper; runs the live-unprivileged Blood tests on the native engine; records
unprivileged metadata and per-case outcome separately; exits non-zero unless
the nonempty native selection passed without skips.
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

METADATA="$LOG_DIR/unprivileged-metadata.txt"
RESULTS="$LOG_DIR/unprivileged-results.tsv"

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

print_and_finish() {
    local outcome=$1 rc=$2
    meta finished_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    meta outcome "$outcome"
    printf '\n--- unprivileged helper metadata ---\n'
    cat "$METADATA"
    printf '\n--- unprivileged helper results ---\n'
    cat "$RESULTS"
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
    prereq_fail "missing prerequisite: $LIVE_DEV_FUSE could not be opened by the unprivileged user"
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

id_uid=$(id -u 2>/dev/null || printf unknown)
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
real_uid=$(printf '%s\n' "$uid_line" | awk '{ print $2 }' 2>/dev/null || true)
effective_uid=$(printf '%s\n' "$uid_line" | awk '{ print $3 }' 2>/dev/null || true)
real_gid=$(printf '%s\n' "$gid_line" | awk '{ print $2 }' 2>/dev/null || true)
effective_gid=$(printf '%s\n' "$gid_line" | awk '{ print $3 }' 2>/dev/null || true)
[ -n "$real_uid" ] || real_uid=unknown
[ -n "$effective_uid" ] || effective_uid=unknown
[ -n "$real_gid" ] || real_gid=unknown
[ -n "$effective_gid" ] || effective_gid=unknown
meta id_uid "$id_uid"
meta privilege_uid "$real_uid"
meta privilege_euid "$effective_uid"
meta privilege_gid "$real_gid"
meta privilege_egid "$effective_gid"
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

if [ "$real_uid" = "0" ] || [ "$effective_uid" = "0" ] ||
   ! printf '%s' "$real_uid" | grep -Eq '^[0-9]+$' ||
   ! printf '%s' "$effective_uid" | grep -Eq '^[0-9]+$'; then
    meta non_root_check failed
    prereq_fail "missing prerequisite: real non-root uid/euid (got uid=$real_uid euid=$effective_uid)"
else
    meta non_root_check ok
fi
cap_sys_admin=no
if [ -n "$cap_eff" ] && printf '%s' "$cap_eff" | grep -Eq '^[0-9a-fA-F]+$'; then
    cap_low=$(printf '%s' "$cap_eff" | sed 's/^.*\(........\)$/\1/')
    if [ $((16#$cap_low & 16#200000)) -ne 0 ]; then
        cap_sys_admin=yes
    fi
fi
meta cap_sys_admin "$cap_sys_admin"
meta privilege "uid=$real_uid euid=$effective_uid gid=$real_gid egid=$effective_gid cap_eff=${cap_eff:-missing} cap_bnd=${cap_bnd:-missing} user_namespace=$user_namespace"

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
        meta fuse_helper_info "$(ls -l "$helper" 2>/dev/null || true)"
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

meta mount_mode "helper (unprivileged fallback)"
meta workers "1 (unprivileged helper test uses default single worker)"
meta descriptor_mode "shared (unprivileged helper test uses clone_fd false)"
meta connection_kind "owned mount through bfuser.linux.mount"
meta suite_revisions "bfuser ${repo_revision} live-unprivileged helper test; pinned pjdfstest and fuse-xfstests not run"
meta filters_and_exclusions "blood test --no-color --show-output --engine native --tag live-unprivileged; pinned POSIX suites excluded separately"
meta posix_suites_status "not-run-fixture-incompatible"
meta posix_suites_reason "examples/simple persists a Blood-native snapshot and accepts --suid/--dev but rejects --idmap/--posix-acl and lacks extended callbacks; see examples/simple/README.md"
meta command "$0 --log-dir $LOG_DIR"

if [ "$PREREQ_OK" -ne 1 ]; then
    meta prerequisite_result "not-verified"
    meta outcome_reason "$PREREQ_REASONS"
    record_result "unprivileged-helper-tests" "$TEST_CMD" not-verified - "$PREREQ_REASONS"
    print_and_finish not-verified 1
fi
meta prerequisite_result ok

parse_summary_field() {
    local summary=$1 field=$2 value
    value=$(printf '%s\n' "$summary" | sed -n "s/.* ${field}=\\([0-9][0-9]*\\).*/\\1/p")
    [ -n "$value" ] || value=0
    printf '%s\n' "$value"
}

run_unprivileged_tests() {
    local list_log="$LOG_DIR/unprivileged-list.log"
    local list_cmd="blood test --no-color --list --tag live-unprivileged"
    local log="$LOG_DIR/unprivileged-helper-tests.log"
    local list_rc list_summary list_picked list_skipped list_failed list_refused list_native
    local rc summary picked executed passed failed skipped refused outcome notes
    printf '=== unprivileged-helper-tests list: %s\n' "$list_cmd"
    (cd "$REPO_ROOT" && blood test --no-color --list --tag live-unprivileged) >"$list_log" 2>&1
    list_rc=$?
    cat "$list_log" || true
    list_summary=$(grep -E '^(ok )?listed=[0-9]+ picked=[0-9]+ executed=[0-9]+ passed=[0-9]+ failed=[0-9]+ skipped=[0-9]+ refused=[0-9]+$' "$list_log" | tail -n 1 || true)
    list_picked=0
    list_skipped=0
    list_failed=0
    list_refused=0
    if [ -n "$list_summary" ]; then
        list_picked=$(parse_summary_field "$list_summary" picked)
        list_skipped=$(parse_summary_field "$list_summary" skipped)
        list_failed=$(parse_summary_field "$list_summary" failed)
        list_refused=$(parse_summary_field "$list_summary" refused)
    fi
    list_native=no
    if grep -Eq '\(depth [0-9]+, [^)]*\) native$' "$list_log" 2>/dev/null; then
        list_native=yes
    fi
    meta test_selection_listed_command "$list_cmd"
    meta test_selection_native "$list_native"
    outcome=pass
    notes=""
    if [ "$list_rc" -ne 0 ]; then
        outcome=fail
        notes="blood test --list exited $list_rc"
    elif [ -z "$list_summary" ]; then
        outcome=fail
        notes="missing blood test --list summary line"
    elif [ "$list_skipped" -ne 0 ]; then
        outcome=not-verified
        notes="skipped=$list_skipped live-unprivileged test(s) in selection; missing prerequisite skips never count as pass"
    elif [ "$list_failed" -ne 0 ] || [ "$list_refused" -ne 0 ]; then
        outcome=fail
        notes="selection failed=$list_failed refused=$list_refused"
    elif [ "$list_picked" -lt 1 ]; then
        outcome=fail
        notes="empty live-unprivileged test selection (picked=0)"
    elif [ "$list_native" != "yes" ]; then
        outcome=fail
        notes="live-unprivileged test selection did not report the native engine"
    fi
    if [ "$outcome" != "pass" ]; then
        meta test_selection_picked "$list_picked"
        meta test_selection_executed 0
        meta test_selection_passed 0
        meta test_selection_failed "$list_failed"
        meta test_selection_skipped "$list_skipped"
        meta test_selection_refused "$list_refused"
        record_result "unprivileged-helper-tests" "$TEST_CMD" "$outcome" "$list_rc" "$notes"
        meta outcome_reason "$notes"
        print_and_finish "$outcome" 1
    fi

    printf '=== unprivileged-helper-tests: %s\n' "$TEST_CMD"
    (cd "$REPO_ROOT" && blood test --no-color --show-output --engine native --tag live-unprivileged) >"$log" 2>&1
    rc=$?
    cat "$log" || true
    summary=$(grep -E '^(ok )?listed=[0-9]+ picked=[0-9]+ executed=[0-9]+ passed=[0-9]+ failed=[0-9]+ skipped=[0-9]+ refused=[0-9]+$' "$log" | tail -n 1 || true)
    picked=0
    executed=0
    passed=0
    failed=0
    skipped=0
    refused=0
    if [ -n "$summary" ]; then
        picked=$(parse_summary_field "$summary" picked)
        executed=$(parse_summary_field "$summary" executed)
        passed=$(parse_summary_field "$summary" passed)
        failed=$(parse_summary_field "$summary" failed)
        skipped=$(parse_summary_field "$summary" skipped)
        refused=$(parse_summary_field "$summary" refused)
    fi
    meta test_selection_picked "$picked"
    meta test_selection_executed "$executed"
    meta test_selection_passed "$passed"
    meta test_selection_failed "$failed"
    meta test_selection_skipped "$skipped"
    meta test_selection_refused "$refused"
    outcome=pass
    notes="unprivileged helper live tests passed: picked=$picked executed=$executed skipped=0 native=yes"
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
        notes="skipped=$skipped live-unprivileged test(s); missing prerequisite skips never count as pass"
    elif [ "$picked" -lt 1 ]; then
        outcome=fail
        notes="empty live-unprivileged test selection (picked=0)"
    elif [ "$executed" -ne "$picked" ] || [ "$passed" -ne "$picked" ]; then
        outcome=fail
        notes="expected picked=executed=passed>=1; picked=$picked executed=$executed passed=$passed"
    fi
    record_result "unprivileged-helper-tests" "$TEST_CMD" "$outcome" "$rc" "$notes"
    if [ "$outcome" != "pass" ]; then
        meta outcome_reason "$notes"
        print_and_finish "$outcome" 1
    fi
    print_and_finish pass 0
}

run_unprivileged_tests
