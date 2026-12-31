#!/usr/bin/env bash
# Run pinned fuse-xfstests through an explicitly configured compatible mount fixture.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$SCRIPT_DIR/lib/live-common.sh"

usage() {
    cat <<'EOF'
Usage:
  run-xfstests.sh --fixture FILE --suite-dir DIR --results-dir DIR \
    --variant sync|async-session-thread [--check]

The fixture file must provide an empty DISPOSABLE_ROOT directory and a
MOUNT_COMMAND executable compatible with the pinned upstream fuser command
interface. xfstests is destructive: the runner creates test/scratch data
directories only under a fresh subdirectory of DISPOSABLE_ROOT, runs the three
upstream phases (all auto tests with upstream exclusions, idmapped, ACL), and
never targets block devices or shared storage. The Tokio variant is rejected.

--check validates the inputs and prints the plan without creating run state or
running cases.
EOF
}

FIXTURE_FILE=""
SUITE_DIR=""
RESULTS_DIR=""
VARIANT=""
CHECK=0

while [ $# -gt 0 ]; do
    case "$1" in
        --fixture)
            [ $# -ge 2 ] || die "--fixture requires a file"
            FIXTURE_FILE=$2
            shift 2
            ;;
        --suite-dir)
            [ $# -ge 2 ] || die "--suite-dir requires a directory"
            SUITE_DIR=$2
            shift 2
            ;;
        --results-dir)
            [ $# -ge 2 ] || die "--results-dir requires a directory"
            RESULTS_DIR=$2
            shift 2
            ;;
        --variant)
            [ $# -ge 2 ] || die "--variant requires a value"
            VARIANT=$2
            shift 2
            ;;
        --check|--dry-run)
            CHECK=1
            shift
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

[ -n "$FIXTURE_FILE" ] || die "--fixture is required"
[ -n "$SUITE_DIR" ] || die "--suite-dir is required"
[ -n "$RESULTS_DIR" ] || die "--results-dir is required"
[ -n "$VARIANT" ] || die "--variant is required"
case "$RESULTS_DIR" in
    /*) ;;
    *) die "--results-dir must be an absolute path: $RESULTS_DIR" ;;
esac

VARIANT=$(validate_variant "$VARIANT") || exit 1
API_OPTION=$(variant_api_option "$VARIANT") || exit 1
verify_xfstests_fixture "$FIXTURE_FILE"
FIXTURE_ROOT=$FIXTURE_DISPOSABLE_ROOT_RESOLVED
MOUNT_MODE=${FIXTURE_MOUNT_MODE:-unknown}
verify_xfstests_suite "$SUITE_DIR"
[ -f "$XFSTESTS_EXCLUSIONS" ] || die "missing upstream exclusions file: $XFSTESTS_EXCLUSIONS"
refuse_results_inside "$RESULTS_DIR" "$FIXTURE_ROOT" "disposable fixture root"
require_fresh_results_dir "$RESULTS_DIR"

for cmd in findmnt mountpoint umount cp tee awk ps flock; do
    require_command "$cmd"
done

RUN_ROOT_PLANNED="$FIXTURE_ROOT/run.XXXXXX"
main_options="--auto-unmount --dev${API_OPTION:+ $API_OPTION}"
idmap_options="--auto-unmount --dev --idmap${API_OPTION:+ $API_OPTION}"
acl_options="--auto-unmount --dev --posix-acl${API_OPTION:+ $API_OPTION}"

if [ "$CHECK" -eq 1 ]; then
    printf 'mode=check\n'
    printf 'suite=fuse-xfstests\n'
    printf 'suite_ref=%s\n' "$XFSTESTS_REF"
    printf 'suite_revision=%s\n' "$XFSTESTS_REVISION"
    printf 'reference_revision=%s\n' "$FUSER_REFERENCE_REVISION"
    printf 'upstream_script=fuser:xfstests.sh@%s\n' "$FUSER_REFERENCE_REVISION"
    printf 'variant=%s\n' "$VARIANT"
    printf 'api_option=%s\n' "${API_OPTION:-none}"
    printf 'fixture=%s\n' "$FIXTURE_FILE"
    printf 'disposable_root=%s\n' "$FIXTURE_ROOT"
    printf 'mount_command=%s\n' "$FIXTURE_MOUNT_COMMAND"
    printf 'mount_mode=%s\n' "$MOUNT_MODE"
    printf 'run_root=%s\n' "$RUN_ROOT_PLANNED"
    printf 'results_dir=%s\n' "$RESULTS_DIR"
    printf 'upstream_logs_dir=%s\n' "$LIVE_CODE_LOGS_DIR"
    printf 'exclusions=%s\n' "$XFSTESTS_EXCLUSIONS"
    printf 'phase_main=./check -E %s (FUSER_EXTRA_MOUNT_OPTIONS=%s)\n' "$XFSTESTS_EXCLUSIONS" "$main_options"
    printf 'phase_idmapped=./check -g idmapped -e generic/645 (FUSER_EXTRA_MOUNT_OPTIONS=%s)\n' "$idmap_options"
    printf 'phase_acl=./check -g acl (FUSER_EXTRA_MOUNT_OPTIONS=%s)\n' "$acl_options"
    exit 0
fi

require_linux
require_root
require_command git
[ -e "$LIVE_DEV_FUSE" ] || die "required FUSE device is not present: $LIVE_DEV_FUSE"
[ -d "$LIVE_CODE_LOGS_DIR" ] || die "upstream scripts write mount logs to $LIVE_CODE_LOGS_DIR; provide a writable directory there"
[ -w "$LIVE_CODE_LOGS_DIR" ] || die "upstream mount log directory is not writable: $LIVE_CODE_LOGS_DIR"

mkdir -p "$RESULTS_DIR" || die "could not create results directory: $RESULTS_DIR"
refuse_results_inside "$RESULTS_DIR" "$FIXTURE_ROOT" "disposable fixture root"
require_fresh_results_dir "$RESULTS_DIR"

RUN_ROOT=""
CURRENT_PHASE=""
CURRENT_PHASE_RESULTS=""
CURRENT_PHASE_LOG=""
CURRENT_PHASE_LOG_SUFFIX=""
PHASE_PID=""
TERMINATING=0
TERMINATED_SIGNAL=""

cleanup_run() {
    local phase mount_dir path leftover inspection_status
    [ -n "$RUN_ROOT" ] || return 0
    if [ -L "$RUN_ROOT" ] || [ ! -d "$RUN_ROOT" ]; then
        warn "leaving $RUN_ROOT because it is not a regular run directory"
        return 0
    fi
    for phase in main idmapped acl; do
        for mount_dir in testdir scratchdir; do
            path="$RUN_ROOT/$phase/$mount_dir"
            if [ -d "$path" ] && mountpoint -q "$path" >/dev/null 2>&1; then
                umount "$path" >/dev/null 2>&1 || true
            fi
        done
    done

    leftover=$(mountpoints_under "$RUN_ROOT")
    inspection_status=$?
    if [ "$inspection_status" -ne 0 ]; then
        warn "could not inspect mountinfo under $RUN_ROOT; leaving the run tree in place"
        return 0
    fi
    if [ -n "$leftover" ]; then
        warn "leaving $RUN_ROOT because mounts remain under the run tree: $(printf '%s' "$leftover" | tr '\n' ' ')"
        return 0
    fi
    rm -rf -- "$RUN_ROOT"
}

copy_phase_results() {
    local phase=$1 phase_results=$2
    if [ ! -d "$phase_results" ] || [ -z "$(find "$phase_results" -mindepth 1 -print -quit 2>/dev/null)" ]; then
        warn "phase $phase produced no results in $phase_results"
        return 1
    fi
    if ! mkdir -p "$RESULTS_DIR/results-$phase"; then
        warn "could not create phase $phase results directory: $RESULTS_DIR/results-$phase"
        return 1
    fi
    if ! cp -a "$phase_results/." "$RESULTS_DIR/results-$phase/"; then
        warn "could not copy phase $phase results into $RESULTS_DIR/results-$phase"
        return 1
    fi
    return 0
}

copy_phase_mount_log() {
    local phase=$1 log_suffix=$2
    if [ ! -f "$LIVE_CODE_LOGS_DIR/xfstests_mount.log" ]; then
        warn "phase $phase mount log is missing: $LIVE_CODE_LOGS_DIR/xfstests_mount.log"
        return 1
    fi
    if ! cp "$LIVE_CODE_LOGS_DIR/xfstests_mount.log" "$RESULTS_DIR/xfstests_mount${log_suffix}.log"; then
        warn "could not copy phase $phase mount log into $RESULTS_DIR"
        return 1
    fi
    return 0
}

write_terminated_records() {
    local rc=$1 phase=$2 results_copied=$3 mount_copied=$4
    if [ ! -d "$RESULTS_DIR" ]; then
        return 0
    fi
    {
        printf 'phase=%s\n' "${phase:-none}"
        printf 'signal=%s\n' "$TERMINATED_SIGNAL"
        printf 'exit_status=%s\n' "$rc"
        printf 'phase_completed=no\n'
        printf 'phase_status=terminated\n'
        printf 'phase_results_copied=%s\n' "$results_copied"
        printf 'mount_log_copied=%s\n' "$mount_copied"
        printf 'phase_log=%s\n' "${CURRENT_PHASE_LOG:-none}"
    } > "$RESULTS_DIR/terminated.txt" || warn "could not write terminated status into $RESULTS_DIR/terminated.txt"
    if [ -f "$RESULTS_DIR/metadata.txt" ]; then
        {
            printf 'terminated=yes\n'
            printf 'terminated_phase=%s\n' "${phase:-none}"
            printf 'terminated_signal=%s\n' "$TERMINATED_SIGNAL"
            printf 'terminated_exit_status=%s\n' "$rc"
        } >> "$RESULTS_DIR/metadata.txt" || warn "could not append terminated metadata into $RESULTS_DIR/metadata.txt"
    fi
    printf '%s\n' "$rc" > "$RESULTS_DIR/exit_status" || warn "could not write exit status into $RESULTS_DIR/exit_status"
}

finalize_terminated() {
    local rc=$1 phase=$CURRENT_PHASE
    local results_copied=no mount_copied=no
    trap '' INT TERM HUP
    if [ -n "$phase" ]; then
        if [ -n "$CURRENT_PHASE_RESULTS" ] && copy_phase_results "$phase" "$CURRENT_PHASE_RESULTS"; then
            results_copied=yes
        fi
        if copy_phase_mount_log "$phase" "$CURRENT_PHASE_LOG_SUFFIX"; then
            mount_copied=yes
        fi
    fi
    if [ -f "$LIVE_CODE_LOGS_DIR/xfstests_mount.log" ] && [ -d "$RESULTS_DIR" ]; then
        if ! cp "$LIVE_CODE_LOGS_DIR/xfstests_mount.log" "$RESULTS_DIR/xfstests_mount.log"; then
            warn "could not publish the final mount log into $RESULTS_DIR"
        fi
    fi
    write_terminated_records "$rc" "$phase" "$results_copied" "$mount_copied"
    CURRENT_PHASE=""
    CURRENT_PHASE_RESULTS=""
    CURRENT_PHASE_LOG=""
    CURRENT_PHASE_LOG_SUFFIX=""
}

phase_group_alive() {
    local pgid=$1
    ps -eo pgid=,stat= 2>/dev/null | awk -v pgid="$pgid" '$1 == pgid && $2 !~ /^Z/ { found = 1 } END { exit found ? 0 : 1 }'
}

stop_active_phase() {
    local pid=$PHASE_PID i
    [ -n "$pid" ] || return 0
    kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
    i=0
    while [ "$i" -lt 60 ]; do
        if ! phase_group_alive "$pid"; then
            break
        fi
        sleep 0.05
        i=$((i + 1))
    done
    if phase_group_alive "$pid"; then
        kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
    fi
    wait "$pid" 2>/dev/null || true
    PHASE_PID=""
}

handle_signal() {
    local sig=$1 code=$2
    if [ "$TERMINATING" -ne 0 ]; then
        return 0
    fi
    TERMINATING=1
    TERMINATED_SIGNAL=$sig
    trap '' INT TERM HUP
    stop_active_phase
    exit "$code"
}

on_exit() {
    local rc=$?
    trap '' INT TERM HUP
    if [ "$TERMINATING" -ne 0 ]; then
        finalize_terminated "$rc"
    fi
    cleanup_run
}

RUN_ROOT=$(mktemp -d "$FIXTURE_ROOT/run.XXXXXX") || die "could not create disposable run directory under $FIXTURE_ROOT"
# xfstests runs as root but drops to qa_user and other ids for permission tests;
# those ids must traverse the fixture root and per-phase mount directories.
chmod 0755 "$FIXTURE_ROOT" || die "could not make disposable root traversable: $FIXTURE_ROOT"
chmod 0755 "$RUN_ROOT" || die "could not make run directory traversable: $RUN_ROOT"
trap on_exit EXIT
trap 'handle_signal TERM 143' TERM
trap 'handle_signal INT 130' INT
trap 'handle_signal HUP 129' HUP

mkdir -p "$RUN_ROOT/bin" "$RUN_ROOT/suite" || die "could not create run layout under $RUN_ROOT"
# The linuxkit kernel used by the disposable arm64 fixture rejects
# security.capability getxattr on FUSE with EINVAL, so executing a mounted file
# on a suid mount fails before the filesystem sees the request. The upstream
# fuser mount helper defaults to passing --suid; on linuxkit omit that option
# through a thin wrapper so the fixture runs with the example's default nosuid
# mount. Other kernels keep the documented --suid argument unchanged.
if [[ "$(uname -r)" == *linuxkit* ]]; then
    FUSER_DEFAULT_SUID="omitted-linuxkit"
else
    FUSER_DEFAULT_SUID="upstream-default"
fi
# Upstream may remount immediately after unmount while the previous server is
# still exiting and holding the store lock; wait for that lease before starting
# the next server.
{
    printf '%s\n' '#!/usr/bin/env bash'
    printf '%s\n' 'omit_suid=0' 'case "$(uname -r)" in' '    *linuxkit*) omit_suid=1 ;;' 'esac'
    printf '%s\n' 'args=()' 'data_dir=""' 'expect_data_dir=0'
    printf '%s\n' 'for arg in "$@"; do'
    printf '%s\n' '    if [ "$expect_data_dir" -eq 1 ]; then' '        data_dir=$arg' '        expect_data_dir=0' '    fi'
    printf '%s\n' '    case "$arg" in' '        --data-dir) expect_data_dir=1 ;;' '        --data-dir=*) data_dir=${arg#--data-dir=} ;;' '    esac'
    printf '%s\n' '    if [ "$omit_suid" -eq 1 ] && [ "$arg" = "--suid" ]; then' '        continue' '    fi' '    args+=("$arg")' 'done'
    printf '%s\n' 'if [ -n "$data_dir" ] && [ -d "$data_dir" ]; then'
    printf '%s\n' '    lock="$data_dir/.simple-state.json.lock"'
    printf '%s\n' '    if ! flock -w 10 "$lock" true; then'
    printf '%s\n' '        printf "timed out waiting for persistent simple store lock: %s\n" "$lock" >&2'
    printf '%s\n' '        exit 1'
    printf '%s\n' '    fi'
    printf '%s\n' 'fi'
    printf 'exec %q "${args[@]}"\n' "$FIXTURE_MOUNT_COMMAND"
} > "$RUN_ROOT/bin/fuser" || die "could not install mount fixture wrapper as fuser"
chmod 0755 "$RUN_ROOT/bin/fuser" || die "could not make mount fixture wrapper executable"
cp -a "$SUITE_DIR/." "$RUN_ROOT/suite/" || die "could not stage fuse-xfstests checkout into $RUN_ROOT/suite"
[ -x "$RUN_ROOT/suite/check" ] || die "staged fuse-xfstests checkout has no executable check script"
: > "$LIVE_CODE_LOGS_DIR/xfstests_mount.log" || die "could not reset upstream mount log in $LIVE_CODE_LOGS_DIR"

EXCLUSIONS_SNAPSHOT="$RESULTS_DIR/xfstests-exclusions.txt"
cp "$XFSTESTS_EXCLUSIONS" "$EXCLUSIONS_SNAPSHOT" || die "could not save exclusions snapshot"

emit_metadata "$RESULTS_DIR/metadata.txt" \
    "suite=fuse-xfstests" \
    "suite_ref=$XFSTESTS_REF" \
    "suite_revision=$XFSTESTS_REVISION" \
    "reference_revision=$FUSER_REFERENCE_REVISION" \
    "upstream_script=fuser:xfstests.sh@$FUSER_REFERENCE_REVISION" \
    "variant=$VARIANT" \
    "api_option=${API_OPTION:-none}" \
    "target=$(target_slug)" \
    "kernel=$(uname -r 2>/dev/null || printf unknown)" \
    "uid=$(id -u)" \
    "fixture=$FIXTURE_FILE" \
    "disposable_root=$FIXTURE_ROOT" \
    "mount_command=$FIXTURE_MOUNT_COMMAND" \
    "mount_mode=$MOUNT_MODE" \
    "fuser_default_suid=$FUSER_DEFAULT_SUID" \
    "exclusions=$EXCLUSIONS_SNAPSHOT" \
    "filters_and_exclusions=main: upstream xfstests-exclusions.txt; idmapped: -g idmapped -e generic/645; acl: -g acl" \
    "results=$RESULTS_DIR" || die "could not write metadata into $RESULTS_DIR"

run_phase() {
    local phase=$1 extra_options=$2 log_suffix=$3
    local phase_root="$RUN_ROOT/$phase"
    local phase_results="$RUN_ROOT/results-$phase"
    local log_file="$RESULTS_DIR/xfstests${log_suffix}.log"
    local options="--auto-unmount --dev"
    local status check_status tee_status copy_failed
    local statuses

    if [ -n "$extra_options" ]; then
        options="$options $extra_options"
    fi
    if [ -n "$API_OPTION" ]; then
        options="$options $API_OPTION"
    fi

    mkdir -p "$phase_root/testdev" "$phase_root/testdir" "$phase_root/scratchdev" "$phase_root/scratchdir" \
        || die "could not create phase directories for $phase"
    chmod 0755 "$phase_root" "$phase_root/testdev" "$phase_root/testdir" "$phase_root/scratchdev" "$phase_root/scratchdir" \
        || die "could not make phase mount directories traversable for $phase"
    mkdir "$phase_results" || die "could not create empty results directory for phase $phase: $phase_results"
    case "$phase_root" in
        "$RUN_ROOT"/*) ;;
        *) die "refusing phase root outside disposable run directory: $phase_root" ;;
    esac

    CURRENT_PHASE=$phase
    CURRENT_PHASE_RESULTS=$phase_results
    CURRENT_PHASE_LOG=$log_file
    CURRENT_PHASE_LOG_SUFFIX=$log_suffix
    set -m
    (
        cd "$RUN_ROOT/suite" || exit 1
        export FSTYP=fuse.fuser
        export TEST_DEV="$phase_root/testdev"
        export TEST_DIR="$phase_root/testdir"
        export SCRATCH_DEV="$phase_root/scratchdev"
        export SCRATCH_MNT="$phase_root/scratchdir"
        export HOST_OPTIONS=/dev/null
        export MOUNT_OPTIONS=""
        export TEST_FS_MOUNT_OPTS=""
        export RESULT_BASE="$phase_results"
        export FUSER_EXTRA_MOUNT_OPTIONS="$options"
        export PATH="$RUN_ROOT/bin:$PATH"
        set +e
        if [ "$phase" = "main" ]; then
            ./check -E "$XFSTESTS_EXCLUSIONS" 2>&1 | tee "$log_file"
        elif [ "$phase" = "idmapped" ]; then
            ./check -g idmapped -e generic/645 2>&1 | tee "$log_file"
        elif [ "$phase" = "acl" ]; then
            ./check -g acl 2>&1 | tee "$log_file"
        else
            exit 2
        fi
        statuses=("${PIPESTATUS[@]}")
        check_status=${statuses[0]}
        tee_status=${statuses[1]}
        if [ "$tee_status" -ne 0 ]; then
            exit "$tee_status"
        fi
        exit "$check_status"
    ) &
    PHASE_PID=$!
    set +m
    wait "$PHASE_PID"
    status=$?
    PHASE_PID=""

    copy_failed=0
    if [ ! -s "$log_file" ]; then
        warn "phase $phase log is missing or empty: $log_file"
        if [ "$status" -eq 0 ]; then
            status=1
        fi
    fi
    if ! copy_phase_results "$phase" "$phase_results"; then
        copy_failed=1
    fi
    if ! copy_phase_mount_log "$phase" "$log_suffix"; then
        copy_failed=1
    fi
    if [ "$copy_failed" -ne 0 ] && [ "$status" -eq 0 ]; then
        status=1
    fi
    CURRENT_PHASE=""
    CURRENT_PHASE_RESULTS=""
    CURRENT_PHASE_LOG=""
    CURRENT_PHASE_LOG_SUFFIX=""
    return "$status"
}

status=0
run_phase main "" ""
rc=$?
if [ "$rc" -ne 0 ]; then
    status=$rc
fi

run_phase idmapped "--idmap" "_idmap"
rc=$?
if [ "$status" -eq 0 ] && [ "$rc" -ne 0 ]; then
    status=$rc
fi

run_phase acl "--posix-acl" "_acl"
rc=$?
if [ "$status" -eq 0 ] && [ "$rc" -ne 0 ]; then
    status=$rc
fi

if [ ! -f "$LIVE_CODE_LOGS_DIR/xfstests_mount.log" ] || ! cp "$LIVE_CODE_LOGS_DIR/xfstests_mount.log" "$RESULTS_DIR/xfstests_mount.log"; then
    warn "could not publish the final mount log into $RESULTS_DIR"
    if [ "$status" -eq 0 ]; then
        status=1
    fi
fi
printf '%s\n' "$status" > "$RESULTS_DIR/exit_status" || die "could not write exit status into $RESULTS_DIR"
exit "$status"
