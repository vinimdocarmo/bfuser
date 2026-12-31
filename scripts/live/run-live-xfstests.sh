#!/usr/bin/env bash
# Native privileged pinned fuse-xfstests live CI runner through examples/simple.
#
# Run as root on GNU/Linux with /dev/fuse, a usable mount helper, the pinned
# built fuse-xfstests checkout, and examples/simple. Runs both required variants
# (sync and async-session-thread), each through the three pinned upstream phases
# (main with upstream exclusions, idmapped, ACL), preserves phase result trees
# and Not run records, and records per-case classifications separately from
# passes. Missing prerequisites are not-verified; unexpected fixture/toolchain
# failures are port-failure and fail the runner. Known environment-limited,
# upstream-unsupported, and expected-difference outcomes are recorded as
# non-pass outcomes so the lane can complete reproducibly without counting
# unavailable cases as passes.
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
Usage: run-live-xfstests.sh --log-dir DIR --suite-dir DIR [--helper PATH] [--timeout SECONDS]

Run both required pinned fuse-xfstests variants through examples/simple as root
on GNU/Linux. Each variant runs the three upstream phases (main, idmapped, ACL)
in fresh disposable roots, preserves phase results and Not run records, and
writes xfstests metadata, results, per-case Not run rows, and logs under DIR.
Missing prerequisites are not-verified; unexpected fixture/toolchain failures
are port-failure. Known environment-limited, upstream-unsupported, and
expected-difference outcomes are recorded explicitly and never as passes.
EOF
}

LOG_DIR=""
SUITE_DIR=""
HELPER_OVERRIDE=""
TIMEOUT_SECONDS="${BFUSER_XFSTESTS_TIMEOUT_SECONDS:-2400}"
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
        --helper)
            [ $# -ge 2 ] || die "--helper requires a path"
            HELPER_OVERRIDE=$2
            shift 2
            ;;
        --timeout)
            [ $# -ge 2 ] || die "--timeout requires seconds"
            TIMEOUT_SECONDS=$2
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
    LOG_DIR="${RUNNER_TEMP:-/tmp}/bfuser-xfstests"
fi
case "$LOG_DIR" in
    /*) ;;
    *) die "--log-dir must be an absolute path: $LOG_DIR" ;;
esac
case "$TIMEOUT_SECONDS" in
    ''|*[!0-9]*|0) die "--timeout must be a positive integer" ;;
esac
mkdir -p "$LOG_DIR" || die "could not create log directory: $LOG_DIR"

METADATA="$LOG_DIR/xfstests-metadata.txt"
RESULTS="$LOG_DIR/xfstests-results.tsv"
NOT_RUN="$LOG_DIR/xfstests-not-run.tsv"
: > "$METADATA"
printf 'case\tcommand\toutcome\texit_status\tnotes\n' > "$RESULTS"
printf 'variant\tphase\tcase\toutcome\treason\n' > "$NOT_RUN"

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

record_not_run() {
    local variant=$1 phase=$2 case_name=$3 outcome=$4 reason=$5
    printf '%s\t%s\t%s\t%s\t%s\n' \
        "$variant" "$phase" "$(sanitize_one_line "$case_name")" \
        "$outcome" "$(sanitize_one_line "$reason")" >> "$NOT_RUN"
}

print_and_finish() {
    local outcome=$1 rc=$2
    meta finished_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    meta runtime_seconds "${TOTAL_RUNTIME_SECONDS:-0}"
    meta outcome "$outcome"
    meta gate_outcome "$([ "$rc" -eq 0 ] && printf pass || printf fail)"
    printf '\n--- fuse-xfstests live CI metadata ---\n'
    cat "$METADATA"
    printf '\n--- fuse-xfstests live CI results ---\n'
    cat "$RESULTS"
    printf '\n--- fuse-xfstests Not run summary ---\n'
    awk -F '\t' 'NR > 1 { key = $1 " " $2 " " $4; count[key]++ }
        END { for (k in count) print k "=" count[k] }' "$NOT_RUN" | sort
    exit "$rc"
}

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
    prereq_fail "missing prerequisite: native GNU/Linux host (got $actual_system)"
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

if [ -n "$HELPER_OVERRIDE" ]; then
    HELPER=$HELPER_OVERRIDE
    HELPER_SOURCE=override
elif [ -n "${FUSERMOUNT_PATH:-}" ]; then
    HELPER=$FUSERMOUNT_PATH
    HELPER_SOURCE=FUSERMOUNT_PATH
else
    HELPER=""
    HELPER_SOURCE=""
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
case "$(basename "${HELPER:-missing}" 2>/dev/null || printf missing)" in
    fusermount3) MOUNT_MODE=fusermount3 ;;
    fusermount) MOUNT_MODE=fusermount ;;
    *) MOUNT_MODE=unknown ;;
esac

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

meta code_logs_dir "$LIVE_CODE_LOGS_DIR"
if [ ! -d "$LIVE_CODE_LOGS_DIR" ] || [ ! -w "$LIVE_CODE_LOGS_DIR" ]; then
    prereq_fail "missing prerequisite: writable upstream mount log directory $LIVE_CODE_LOGS_DIR"
else
    meta code_logs_dir_check ok
fi

for cmd in findmnt mountpoint umount cp tee awk ps flock git timeout; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        prereq_fail "missing prerequisite: required command $cmd"
        meta "prerequisite_command_$cmd" missing
    else
        meta "prerequisite_command_$cmd" ok
    fi
done

for user in fsgqa fsgqa2; do
    if id -u "$user" >/dev/null 2>&1 && id -g "$user" >/dev/null 2>&1; then
        meta "prerequisite_user_$user" "ok uid=$(id -u "$user") gid=$(id -g "$user")"
    else
        meta "prerequisite_user_$user" missing
        prereq_fail "missing prerequisite: xfstests user/group $user"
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
    prereq_fail "missing prerequisite: fuse-xfstests suite directory does not exist: $SUITE_DIR"
else
    suite_error=$( (verify_xfstests_suite "$SUITE_DIR") 2>&1 ) || suite_error="${suite_error:-fuse-xfstests checkout is invalid}"
    if [ -n "${suite_error:-}" ]; then
        meta xfstests_suite_check failed
        prereq_fail "missing prerequisite: pinned fuse-xfstests checkout invalid ($suite_error)"
    else
        meta xfstests_suite_check ok
        meta xfstests_suite_ref "$XFSTESTS_REF"
        meta xfstests_suite_revision "$XFSTESTS_REVISION"
    fi
fi
if [ -f "$XFSTESTS_EXCLUSIONS" ]; then
    meta xfstests_exclusions "$XFSTESTS_EXCLUSIONS"
    meta xfstests_exclusions_count "$(grep -Ec '^generic/[0-9]+$' "$XFSTESTS_EXCLUSIONS" || true)"
else
    prereq_fail "missing prerequisite: upstream exclusions file $XFSTESTS_EXCLUSIONS"
fi

meta mount_mode "$MOUNT_MODE"
meta workers "1 (examples/simple default single worker)"
meta descriptor_mode "shared (clone_fd false)"
meta connection_kind "owned mount through bfuser.linux.mount_and_serve"
meta backing_mode "none (examples/simple --data-dir Blood-native store)"
meta suite_revisions "fuse-xfstests $XFSTESTS_REF commit $XFSTESTS_REVISION; reference $FUSER_REFERENCE_REVISION; no upstream suite edits"
meta filters_and_exclusions "main: pinned xfstests-exclusions.txt (58 upstream entries); idmapped: -g idmapped -e generic/645; acl: -g acl; variants: sync and async-session-thread; Tokio excluded"
meta required_variants "sync,async-session-thread"
meta posix_suites_status "fuse-xfstests-bound"
meta command "$0 --log-dir $LOG_DIR --suite-dir ${SUITE_DIR:-missing}${HELPER_OVERRIDE:+ --helper $HELPER_OVERRIDE}"

probe_abi() {
    local probe_log="$LOG_DIR/abi-probe.log"
    local probe_rc offer reply
    if [ ! -x "$SCRIPT_DIR/probe-fuse-passthrough.sh" ]; then
        meta fuse_abi_source unavailable
        meta fuse_abi_ceiling unavailable
        meta negotiated_abi unavailable
        return 0
    fi
    bash "$SCRIPT_DIR/probe-fuse-passthrough.sh" --device "$LIVE_DEV_FUSE" >"$probe_log" 2>&1
    probe_rc=$?
    offer=$(grep -m 1 '^probe: init_offer ' "$probe_log" 2>/dev/null || true)
    reply=$(grep -m 1 '^probe: init_reply ' "$probe_log" 2>/dev/null || true)
    meta fuse_abi_probe_exit_status "$probe_rc"
    meta fuse_abi_source "scripts/live/probe-fuse-passthrough.sh"
    meta fuse_abi_ceiling "${offer:-unavailable}"
    meta negotiated_abi "${reply:-unavailable}"
}

record_both_not_verified() {
    local reason=$1
    record_result "fuse-xfstests-sync" "run-xfstests.sh --variant sync" not-verified - "$reason"
    record_result "fuse-xfstests-async-session-thread" "run-xfstests.sh --variant async-session-thread" not-verified - "$reason"
}

if [ "$PREREQ_OK" -ne 1 ]; then
    meta prerequisite_result not-verified
    meta outcome_reason "$PREREQ_REASONS"
    record_both_not_verified "$PREREQ_REASONS"
    TOTAL_RUNTIME_SECONDS=$(( $(date +%s) - STARTED_EPOCH ))
    print_and_finish not-verified 1
fi
meta prerequisite_result ok
probe_abi

BUILD_DIR=$(mktemp -d "${TMPDIR:-/tmp}/bfuser-xfstests-build.XXXXXX" 2>/dev/null || true)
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
    record_result "fuse-xfstests-sync" "run-xfstests.sh --variant sync" port-failure "$build_rc" "examples/simple build failed"
    record_result "fuse-xfstests-async-session-thread" "run-xfstests.sh --variant async-session-thread" port-failure "$build_rc" "examples/simple build failed"
    TOTAL_RUNTIME_SECONDS=$(( $(date +%s) - STARTED_EPOCH ))
    print_and_finish fail 1
fi

OVERALL_FAILED=0
OVERALL_NOT_VERIFIED=0
OVERALL_LIMITATIONS=0

classify_not_run_reason() {
    local reason=$1 lower
    lower=$(printf '%s' "$reason" | tr '[:upper:]' '[:lower:]')
    case "$lower" in
        *"valid block disk"*|*"to be local device"*|*"not supported in _scratch_mkfs_sized"*)
            printf 'expected-difference\n' ;;
        *"not supported by"*|*"does not support"*|*"not support by"*|*"support is missing"*|*"no encryption support"*|*"disk quotas not supported"*|*"swapfiles are not supported"*|*"sparse files are not supported"*|*"dedupe not supported"*|*"reflink not supported"*)
            printf 'upstream-unsupported\n' ;;
        *"utility required"*|*"kernel doesn't support"*|*"xfs_io "*|*"old kernel"*|*"cannot execute"*|*"user not defined"*|*"group not defined"*|*"requires "*)
            printf 'environment-limited\n' ;;
        *)
            printf 'unavailable\n' ;;
    esac
}

classify_failure() {
    local variant=$1 phase=$2 case_name=$3 results_phase_dir=$4 log_file=$5
    local text="" file reason="" outcome=""
    for file in "$results_phase_dir/$case_name.full" "$results_phase_dir/$case_name.out.bad"; do
        if [ -f "$file" ]; then
            text="$text$(tr '\n' ' ' < "$file" 2>/dev/null || true) "
        fi
    done
    if [ -z "$text" ] && [ -f "$log_file" ]; then
        text=$(grep -F "$case_name" "$log_file" 2>/dev/null | tr '\n' ' ' || true)
    fi
    case "$phase:$case_name" in
        main:generic/633|idmapped:generic/633|acl:generic/633)
            case "$text" in
                *fscaps*|*security.capability*|*expected_dummy_vfs_caps_uid*|*"fscaps on regular mounts"*)
                    outcome=environment-limited
                    reason="kernel FUSE security.capability/fscaps limitation (vfstest Invalid argument)"
                    ;;
            esac
            case "$phase:$text" in
                main:*"protected_symlinks - Success - failure: openat"*"following protected symlinks on regular mounts"*)
                    outcome=expected-difference
                    reason="FUSE clears the kernel sticky bit without default_permissions; the simple mount uses userspace permissions"
                    ;;
                idmapped:*"setgid_create - Success - failure: is_setgid"*"create operations in directories with setgid bit set"*)
                    outcome=expected-difference
                    reason="the simple idmapped mount disables preservation of setid bits on creation"
                    ;;
            esac
            ;;
        main:generic/591)
            if grep -Eq "^${case_name}[[:space:]]+- output mismatch" "$log_file" &&
                [ -f "$results_phase_dir/$case_name.out.bad" ] &&
                grep -Fxq 'splice-test: splice: Broken pipe' "$results_phase_dir/$case_name.out.bad" &&
                grep -Fxv 'splice-test: splice: Broken pipe' "$results_phase_dir/$case_name.out.bad" |
                    cmp -s - "$SUITE_DIR/tests/$case_name.out"; then
                outcome=upstream-unsupported
                reason="the pinned splice-test pipe reader counts requested bytes rather than bytes returned by short reads"
            fi
            ;;
        main:generic/615)
            if grep -Eq "^${case_name}[[:space:]]+- output mismatch" "$log_file" &&
                [ -f "$results_phase_dir/$case_name.out.bad" ] &&
                grep -Fxq 'stat: write error: Broken pipe' "$results_phase_dir/$case_name.out.bad" &&
                grep -Fxv 'stat: write error: Broken pipe' "$results_phase_dir/$case_name.out.bad" |
                    cmp -s - "$SUITE_DIR/tests/$case_name.out"; then
                outcome=expected-difference
                reason="the pinned test can terminate the stat command substitution while stat is still writing; expected block-count output matches"
            fi
            ;;
        idmapped:generic/644)
            case "$text" in
                *fscaps*|*vfstest*|*"Invalid argument"*)
                    outcome=environment-limited
                    reason="idmapped FUSE fscaps/security.capability limitation"
                    ;;
            esac
            ;;
        idmapped:generic/689)
            case "$text" in
                *setfacl*|*"Operation not supported"*|*EOPNOTSUPP*)
                    outcome=environment-limited
                    reason="idmapped FUSE setfacl/EOPNOTSUPP limitation"
                    ;;
            esac
            ;;
        idmapped:generic/696|idmapped:generic/697)
            case "$text" in
                *openat_tmpfile_supported*)
                    case "$text" in
                        *"Value too large"*|*EOVERFLOW*)
                            outcome=upstream-unsupported
                            reason="upstream kernel commit 539dce114465 rejects idmapped O_TMPFILE with EOVERFLOW"
                            ;;
                    esac
                    ;;
            esac
            ;;
    esac
    if [ -z "$outcome" ]; then
        printf 'port-failure|unclassified fixture/toolchain failure for %s %s\n' "$phase" "$case_name"
    else
        printf '%s|%s\n' "$outcome" "$reason"
    fi
}

phase_log_for() {
    local results_dir=$1 phase=$2
    case "$phase" in
        main) printf '%s/xfstests.log\n' "$results_dir" ;;
        idmapped) printf '%s/xfstests_idmap.log\n' "$results_dir" ;;
        acl) printf '%s/xfstests_acl.log\n' "$results_dir" ;;
        *) printf '%s/xfstests-%s.log\n' "$results_dir" "$phase" ;;
    esac
}

process_phase() {
    local variant=$1 suffix=$2 phase=$3 results_dir=$4
    local log_file phase_results_dir ran_line notrun_line fail_line failed_line passed_line
    local ran_count notrun_count failure_count passed_count case_name reason outcome classification
    local failure_outcomes failure_categories port_failures phase_outcome notes
    log_file=$(phase_log_for "$results_dir" "$phase")
    phase_results_dir="$results_dir/results-$phase"
    local case_base="fuse-xfstests-$variant-$phase"

    if [ ! -s "$log_file" ]; then
        record_result "$case_base" "run-xfstests.sh --variant $variant" not-verified - "phase $phase log missing or empty: $log_file"
        meta "fuse_xfstests_${suffix}_${phase}_outcome" not-verified
        OVERALL_NOT_VERIFIED=1
        return
    fi
    ran_line=$(grep -E '^Ran:' "$log_file" | tail -n 1 || true)
    notrun_line=$(grep -E '^Not run:' "$log_file" | tail -n 1 || true)
    fail_line=$(grep -E '^Failures:' "$log_file" | tail -n 1 || true)
    failed_line=$(grep -E '^Failed [0-9]+ of [0-9]+ tests$' "$log_file" | tail -n 1 || true)
    passed_line=$(grep -E '^Passed all [0-9]+ tests$' "$log_file" | tail -n 1 || true)
    if [ -z "$failed_line" ] && [ -z "$passed_line" ]; then
        record_result "$case_base" "run-xfstests.sh --variant $variant" not-verified - "phase $phase produced no xfstests summary line in $log_file"
        meta "fuse_xfstests_${suffix}_${phase}_outcome" not-verified
        OVERALL_NOT_VERIFIED=1
        return
    fi
    ran_list=${ran_line#Ran: }
    not_run_list=${notrun_line#Not run: }
    failures_list=${fail_line#Failures: }
    ran_count=$(printf '%s\n' "$ran_list" | wc -w | tr -d ' ')
    notrun_count=$(printf '%s\n' "$not_run_list" | wc -w | tr -d ' ')
    failure_count=$(printf '%s\n' "$failures_list" | wc -w | tr -d ' ')
    [ "$failure_count" -eq 0 ] || [ -z "$failures_list" ] || true
    if [ -z "$fail_line" ]; then
        failures_list=""
        failure_count=0
    fi
    if [ -z "$notrun_line" ]; then
        not_run_list=""
        notrun_count=0
    fi
    passed_count=$((ran_count - notrun_count - failure_count))
    [ "$passed_count" -ge 0 ] || passed_count=0

    port_failures=0
    failure_categories=""
    if [ -n "$not_run_list" ]; then
        # shellcheck disable=SC2206
        for case_name in $not_run_list; do
            reason=""
            if [ -f "$phase_results_dir/$case_name.notrun" ]; then
                reason=$(tr '\n' ' ' < "$phase_results_dir/$case_name.notrun" 2>/dev/null | sed 's/[[:space:]]*$//')
            fi
            if [ -z "$reason" ]; then
                reason=$(grep -F "$case_name" "$log_file" 2>/dev/null | grep -F '[not run]' | head -n 1 | sed 's/.*\[not run\][[:space:]]*//')
            fi
            [ -n "$reason" ] || reason="not run with no recorded reason"
            outcome=$(classify_not_run_reason "$reason")
            record_not_run "$variant" "$phase" "$case_name" "$outcome" "$reason"
        done
    fi

    if [ -n "$failures_list" ]; then
        # shellcheck disable=SC2206
        for case_name in $failures_list; do
            classification=$(classify_failure "$variant" "$phase" "$case_name" "$phase_results_dir" "$log_file")
            outcome=${classification%%|*}
            reason=${classification#*|}
            record_result "$case_base-$case_name" "upstream xfstests case $case_name" "$outcome" - "$reason"
            case "$outcome" in
                port-failure) port_failures=$((port_failures + 1)) ;;
            esac
            case " $failure_categories " in
                *" $outcome "*) ;;
                *) failure_categories="${failure_categories:+$failure_categories,}$outcome" ;;
            esac
        done
    fi

    if [ "$failure_count" -eq 0 ]; then
        phase_outcome=pass
    elif [ "$port_failures" -gt 0 ]; then
        phase_outcome=port-failure
    elif [ "$failure_categories" = "environment-limited" ]; then
        phase_outcome=environment-limited
    elif [ "$failure_categories" = "upstream-unsupported" ]; then
        phase_outcome=upstream-unsupported
    elif [ "$failure_categories" = "expected-difference" ]; then
        phase_outcome=expected-difference
    elif [ "$failure_categories" = "not-verified" ]; then
        phase_outcome=not-verified
    else
        phase_outcome=known-limitations
    fi
    notes="ran=$ran_count passed=$passed_count not_run=$notrun_count failures=$failure_count"
    if [ -n "$failure_categories" ]; then
        notes="$notes failure_categories=$failure_categories"
    fi
    notes="$notes not_run_details=xfstests-not-run.tsv exclusions_snapshot=$results_dir/xfstests-exclusions.txt"
    local phase_exit=0
    [ "$failure_count" -eq 0 ] || phase_exit=1
    record_result "$case_base" "./check phase $phase (variant $variant)" "$phase_outcome" "$phase_exit" "$notes"

    case "$phase" in
        main)
            record_result "$case_base-exclusions" "./check -E $XFSTESTS_EXCLUSIONS" skipped 0 "pinned upstream exclusions (58 entries) preserved verbatim; not counted as passes"
            ;;
        idmapped)
            record_result "$case_base-exclusions" "./check -g idmapped -e generic/645" skipped 0 "upstream generic/645 exclusion applied by pinned runner; not counted as passes"
            ;;
    esac

    meta "fuse_xfstests_${suffix}_${phase}_ran" "$ran_count"
    meta "fuse_xfstests_${suffix}_${phase}_passed" "$passed_count"
    meta "fuse_xfstests_${suffix}_${phase}_not_run" "$notrun_count"
    meta "fuse_xfstests_${suffix}_${phase}_failures" "$failure_count"
    meta "fuse_xfstests_${suffix}_${phase}_outcome" "$phase_outcome"
    if [ "$phase_outcome" = "port-failure" ] || [ "$phase_outcome" = "not-verified" ]; then
        OVERALL_FAILED=1
    elif [ "$failure_count" -gt 0 ]; then
        OVERALL_LIMITATIONS=1
    fi
}

run_variant() {
    local variant=$1 suffix=$2 api_opt="" results_dir run_root fixture runner_log
    local rc launched_at duration variant_outcome phase
    if [ "$variant" = "async-session-thread" ]; then
        api_opt="--async"
    fi
    results_dir="$LOG_DIR/results-$variant"
    runner_log="$LOG_DIR/$variant-runner.log"
    launched_at=$(date +%s)

    if [ -e "$results_dir" ] || [ -L "$results_dir" ]; then
        if [ ! -d "$results_dir" ] || [ -L "$results_dir" ] || [ -n "$(find "$results_dir" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null)" ]; then
            record_result "fuse-xfstests-$variant" "run-xfstests.sh --variant $variant" not-verified - "results directory is not fresh: $results_dir"
            OVERALL_NOT_VERIFIED=1
            return
        fi
    fi
    run_root=$(mktemp -d "${TMPDIR:-/tmp}/bfuser-xfstests-${suffix}.XXXXXX" 2>/dev/null || true)
    if [ -z "$run_root" ]; then
        record_result "fuse-xfstests-$variant" "run-xfstests.sh --variant $variant" not-verified - "could not create disposable fixture root"
        OVERALL_NOT_VERIFIED=1
        return
    fi
    fixture="$LOG_DIR/fixture-$variant.conf"
    {
        printf 'DISPOSABLE_ROOT=%s\n' "$run_root"
        printf 'MOUNT_COMMAND=%s\n' "$BIN"
        printf 'MOUNT_MODE=%s\n' "$MOUNT_MODE"
    } > "$fixture"

    printf '=== fuse-xfstests-%s: run-xfstests.sh --variant %s\n' "$variant" "$variant"
    timeout --signal=TERM --kill-after=30 "$TIMEOUT_SECONDS" \
        env FUSERMOUNT_PATH="$HELPER" BFUSER_LIVE_CODE_LOGS_DIR="$LIVE_CODE_LOGS_DIR" \
        bash "$SCRIPT_DIR/run-xfstests.sh" \
            --fixture "$fixture" --suite-dir "$SUITE_DIR" \
            --results-dir "$results_dir" --variant "$variant" >"$runner_log" 2>&1
    rc=$?
    cat "$runner_log" || true
    duration=$(( $(date +%s) - launched_at ))
    meta "fuse_xfstests_${suffix}_runtime_seconds" "$duration"
    meta "fuse_xfstests_${suffix}_runner_exit_status" "$rc"

    if [ -f "$results_dir/terminated.txt" ] || [ "$rc" -eq 124 ] || [ "$rc" -eq 143 ]; then
        record_result "fuse-xfstests-$variant" "run-xfstests.sh --variant $variant" not-verified "$rc" "timeout or signal termination; partial results preserved under $results_dir"
        meta "fuse_xfstests_${suffix}_outcome" not-verified
        OVERALL_NOT_VERIFIED=1
    else
        for phase in main idmapped acl; do
            process_phase "$variant" "$suffix" "$phase" "$results_dir"
        done
        variant_outcome=$(awk -F '\t' -v prefix="fuse-xfstests-$variant-" '
            $1 ~ "^" prefix && $1 !~ /-exclusions$/ && $1 !~ /\[/ { print $3 }' "$RESULTS" | sort -u | tr '\n' ',' | sed 's/,$//')
        case "$variant_outcome" in
            pass)
                meta "fuse_xfstests_${suffix}_outcome" pass
                record_result "fuse-xfstests-$variant" "run-xfstests.sh --variant $variant" pass "$rc" "all three phases passed; runtime=${duration}s"
                ;;
            *port-failure*|*not-verified*)
                meta "fuse_xfstests_${suffix}_outcome" port-failure
                record_result "fuse-xfstests-$variant" "run-xfstests.sh --variant $variant" port-failure "$rc" "unexpected port/toolchain or missing-summary outcome; see phase rows"
                OVERALL_FAILED=1
                ;;
            *)
                meta "fuse_xfstests_${suffix}_outcome" known-limitations
                record_result "fuse-xfstests-$variant" "run-xfstests.sh --variant $variant" known-limitations "$rc" "known limitation outcomes recorded separately; not counted as passes; runtime=${duration}s"
                OVERALL_LIMITATIONS=1
                ;;
        esac
    fi

    if [ -d "$run_root" ]; then
        leftover=$(mountpoints_under "$run_root" 2>/dev/null || true)
        if [ -z "$leftover" ]; then
            rmdir "$run_root" 2>/dev/null || true
        else
            warn "leaving fixture root $run_root because mounts remain under it"
        fi
    fi
}

run_variant sync sync
run_variant async-session-thread async

rm -rf "$BUILD_DIR" || true
TOTAL_RUNTIME_SECONDS=$(( $(date +%s) - STARTED_EPOCH ))

if [ "$OVERALL_NOT_VERIFIED" -ne 0 ]; then
    meta outcome_reason "one or more required fuse-xfstests variants were not verified (missing prerequisite, timeout, or missing phase summary)"
    print_and_finish not-verified 1
fi
if [ "$OVERALL_FAILED" -ne 0 ]; then
    meta outcome_reason "one or more unexpected port/toolchain failures were recorded"
    print_and_finish fail 1
fi
if [ "$OVERALL_LIMITATIONS" -ne 0 ]; then
    meta outcome_reason "all phases completed; known environment-limited/upstream-unsupported/expected-difference outcomes are recorded separately and not counted as passes"
    print_and_finish known-limitations 0
fi
print_and_finish pass 0
