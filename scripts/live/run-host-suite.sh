#!/usr/bin/env bash
# Reproducible bfuser host-suite checks adapted from pinned fuser-tests host,
# mount, and simple cases that are not covered by the existing live tests.
#
# Run as root on GNU/Linux with /dev/fuse, a FUSE helper, and the named test
# users. This script never edits /etc/fuse.conf. Cases whose prerequisite
# depends on user_allow_other are reported as not-verified unless the host
# configuration already matches; use --case to select a phase.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd -P)"
# shellcheck source=lib/live-common.sh
. "$SCRIPT_DIR/lib/live-common.sh"

ALL_CASES="direct-no-helper helper-auto-exit legacy-helper-sync legacy-helper-async allow-root-sync allow-root-async acl-all-helper no-user-allow-other-sync no-user-allow-other-async"
SELECTED_CASES=""
LOG_DIR=""
HELPER_PATH=""
OWNER_USER="${BFUSER_HOST_OWNER_USER:-fusertest1}"
OTHER_USER="${BFUSER_HOST_OTHER_USER:-fusertest2}"
NOALLOW_USER="${BFUSER_HOST_NOALLOW_USER:-fusertestnoallow}"
TIMEOUT_SECONDS="${BFUSER_HOST_TIMEOUT_SECONDS:-5}"
FUSE_CONF="${BFUSER_LIVE_FUSE_CONF:-/etc/fuse.conf}"
DEV_FUSE="${BFUSER_LIVE_DEV_FUSE:-/dev/fuse}"
PROC_FILESYSTEMS="${BFUSER_LIVE_PROC_FILESYSTEMS:-/proc/filesystems}"

WORK_ROOT=""
HELLO_BIN=""
SIMPLE_BIN=""
METADATA=""
RESULTS=""
CURRENT_MNT=""
CURRENT_PID=""
CASE_NOTES=""
CASE_NAME=""

usage() {
    cat <<'EOF'
Usage: run-host-suite.sh [options]

Run selected pinned-upstream host-suite adaptations as root on GNU/Linux:
  direct-no-helper              root direct mount with FUSERMOUNT_PATH=/bin/false,
                                content read, process kill, and manual unmount
  helper-auto-exit              helper AutoUnmount mount exits and unmounts when the
                                server is killed (works with fusermount3 or legacy)
  legacy-helper-sync            non-root owner helper mount through legacy
                                fusermount; owner read and external helper unmount
  legacy-helper-async           the same through the session-thread async API
  allow-root-sync               non-root --allow-root helper mount; root and owner
                                read hello.txt, another user is denied
  allow-root-async              the same through the session-thread async API
  acl-all-helper                non-root --auto-unmount All-ACL helper mount; root,
                                owner, and another user all read hello.txt
  no-user-allow-other-sync      non-root simple --auto-unmount without
                                user_allow_other exits 2 and leaves no mount
  no-user-allow-other-async     the same with --async

Options:
  --log-dir DIR            absolute directory for metadata, results, and logs
                           (default: ${RUNNER_TEMP:-/tmp}/bfuser-host-suite)
  --case NAME              repeatable; default is every case (none selected also
                           selects all). Names are listed above.
  --helper PATH            FUSE helper path (default: FUSERMOUNT_PATH, then
                           fusermount3, then fusermount)
  --owner-user USER        non-root owner user (default: fusertest1)
  --other-user USER        other non-root user (default: fusertest2)
  --noallow-user USER      user used for the no-user_allow_other failure case
                           (default: fusertestnoallow)
  --timeout SECONDS        wait timeout for mounts/processes (default: 5)
  --list                   print the case names and exit
  -h, --help               show this help

This script never edits /etc/fuse.conf. allow-root and acl-all-helper require an
active user_allow_other line; no-user-allow-other cases require it to be absent.
Missing prerequisites and configuration mismatches are recorded as not-verified
and exit non-zero. External-fd/mount-independence and simple touch smoke cases
already covered by the existing live tests are intentionally not duplicated.
EOF
}

die_usage() {
    printf 'error: %s\n' "$*" >&2
    exit 2
}

is_known_case() {
    local wanted=$1 candidate
    for candidate in $ALL_CASES; do
        [ "$wanted" = "$candidate" ] && return 0
    done
    return 1
}

add_case() {
    local wanted=$1
    is_known_case "$wanted" || die_usage "unknown case '$wanted' (use --list)"
    case " $SELECTED_CASES " in
        *" $wanted "*) ;;
        *) SELECTED_CASES="${SELECTED_CASES:+$SELECTED_CASES }$wanted" ;;
    esac
}

while [ $# -gt 0 ]; do
    case "$1" in
        --log-dir)
            [ $# -ge 2 ] || die_usage "--log-dir requires a directory"
            LOG_DIR=$2
            shift 2
            ;;
        --case)
            [ $# -ge 2 ] || die_usage "--case requires a name"
            add_case "$2"
            shift 2
            ;;
        --helper)
            [ $# -ge 2 ] || die_usage "--helper requires a path"
            HELPER_PATH=$2
            shift 2
            ;;
        --owner-user)
            [ $# -ge 2 ] || die_usage "--owner-user requires a user"
            OWNER_USER=$2
            shift 2
            ;;
        --other-user)
            [ $# -ge 2 ] || die_usage "--other-user requires a user"
            OTHER_USER=$2
            shift 2
            ;;
        --noallow-user)
            [ $# -ge 2 ] || die_usage "--noallow-user requires a user"
            NOALLOW_USER=$2
            shift 2
            ;;
        --timeout)
            [ $# -ge 2 ] || die_usage "--timeout requires seconds"
            TIMEOUT_SECONDS=$2
            shift 2
            ;;
        --list)
            for c in $ALL_CASES; do printf '%s\n' "$c"; done
            exit 0
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            die_usage "unknown argument: $1"
            ;;
    esac
done

case "$TIMEOUT_SECONDS" in
    ''|*[!0-9]*|0) die_usage "--timeout must be a positive integer" ;;
esac
if [ -z "$SELECTED_CASES" ]; then
    SELECTED_CASES=$ALL_CASES
fi
if [ -z "$LOG_DIR" ]; then
    LOG_DIR="${RUNNER_TEMP:-/tmp}/bfuser-host-suite"
fi
case "$LOG_DIR" in
    /*) ;;
    *) die_usage "--log-dir must be an absolute path: $LOG_DIR" ;;
esac
mkdir -p "$LOG_DIR" || die_usage "could not create log directory: $LOG_DIR"

METADATA="$LOG_DIR/host-metadata.txt"
RESULTS="$LOG_DIR/host-results.tsv"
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

log_case() {
    printf '%s\n' "$*" >> "$LOG_DIR/$CASE_NAME.log"
}

log_case_file() {
    local label=$1 file=$2
    if [ -f "$file" ]; then
        printf '%s:\n' "$label" >> "$LOG_DIR/$CASE_NAME.log"
        sed 's/^/  /' "$file" >> "$LOG_DIR/$CASE_NAME.log"
    fi
}

fuse_conf_has_user_allow_other() {
    [ -r "$FUSE_CONF" ] && grep -Eq '^[[:space:]]*user_allow_other' "$FUSE_CONF"
}

fuse_conf_state() {
    if [ ! -r "$FUSE_CONF" ]; then
        printf 'missing\n'
    elif fuse_conf_has_user_allow_other; then
        printf 'user_allow_other-active\n'
    else
        printf 'user_allow_other-absent\n'
    fi
}

resolve_helper() {
    local candidate=$1 resolved
    if [ -n "$candidate" ]; then
        case "$candidate" in
            */*)
                resolved=$candidate
                ;;
            *)
                resolved=$(command -v "$candidate" 2>/dev/null || true)
                ;;
        esac
        if [ -n "$resolved" ] && [ -x "$resolved" ]; then
            printf '%s\n' "$resolved"
            return 0
        fi
        return 1
    fi
    return 1
}

if [ -z "$HELPER_PATH" ] && [ -n "${FUSERMOUNT_PATH:-}" ]; then
    HELPER_PATH=$FUSERMOUNT_PATH
fi
if [ -z "$HELPER_PATH" ]; then
    for candidate in fusermount3 fusermount; do
        if found=$(resolve_helper "$candidate"); then
            HELPER_PATH=$found
            break
        fi
    done
elif found=$(resolve_helper "$HELPER_PATH"); then
    HELPER_PATH=$found
else
    HELPER_PATH=""
fi

helper_basename() {
    if [ -n "$HELPER_PATH" ]; then
        basename "$HELPER_PATH"
    else
        printf 'missing\n'
    fi
}

helper_version() {
    if [ -n "$HELPER_PATH" ]; then
        "$HELPER_PATH" -V 2>&1 | head -n 1 || true
    else
        printf 'missing\n'
    fi
}

is_mounted_at() {
    local mnt=$1 fstype
    fstype=$(mount_fstype_for "$mnt" 2>/dev/null) || return 1
    case "$fstype" in
        fuse|fuse.*|fuseblk) return 0 ;;
        *) return 1 ;;
    esac
}

mount_options_for() {
    local mnt=$1
    awk -v p="$mnt" '$2 == p { print $4; exit }' /proc/self/mounts 2>/dev/null
}

wait_for_mount() {
    local mnt=$1 pid=$2 deadline=$((SECONDS + TIMEOUT_SECONDS))
    while [ "$SECONDS" -lt "$deadline" ]; do
        if is_mounted_at "$mnt"; then
            return 0
        fi
        if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
            return 1
        fi
        sleep 0.05
    done
    is_mounted_at "$mnt"
}

wait_for_unmount() {
    local mnt=$1 deadline=$((SECONDS + TIMEOUT_SECONDS))
    while [ "$SECONDS" -lt "$deadline" ]; do
        if ! is_mounted_at "$mnt"; then
            return 0
        fi
        sleep 0.05
    done
    ! is_mounted_at "$mnt"
}

unmount_external() {
    local mnt=$1
    if ! is_mounted_at "$mnt"; then
        return 0
    fi
    if [ -n "${HELPER_PATH:-}" ] && [ -x "$HELPER_PATH" ]; then
        if "$HELPER_PATH" -u -q -z -- "$mnt" >/dev/null 2>&1 && ! is_mounted_at "$mnt"; then
            log_case "unmounted $mnt through $HELPER_PATH"
            return 0
        fi
    fi
    if ! is_mounted_at "$mnt"; then
        return 0
    fi
    if command -v umount >/dev/null 2>&1; then
        umount -l -- "$mnt" >/dev/null 2>&1 || true
    fi
    if ! is_mounted_at "$mnt"; then
        return 0
    fi
    if command -v fusermount3 >/dev/null 2>&1; then
        fusermount3 -u -q -z -- "$mnt" >/dev/null 2>&1 || true
    elif command -v fusermount >/dev/null 2>&1; then
        fusermount -u -q -z -- "$mnt" >/dev/null 2>&1 || true
    fi
    ! is_mounted_at "$mnt"
}

wait_server_exit() {
    local pid=$1 deadline=$((SECONDS + TIMEOUT_SECONDS)) rc
    while kill -0 "$pid" 2>/dev/null; do
        if [ "$SECONDS" -ge "$deadline" ]; then
            return 124
        fi
        sleep 0.05
    done
    wait "$pid"
    rc=$?
    return "$rc"
}

force_case_cleanup() {
    if [ -n "$CURRENT_MNT" ]; then
        if is_mounted_at "$CURRENT_MNT"; then
            unmount_external "$CURRENT_MNT" || true
            wait_for_unmount "$CURRENT_MNT" || true
        fi
    fi
    if [ -n "$CURRENT_PID" ]; then
        if kill -0 "$CURRENT_PID" 2>/dev/null; then
            kill -KILL "$CURRENT_PID" 2>/dev/null || true
        fi
        wait "$CURRENT_PID" 2>/dev/null || true
    fi
    CURRENT_MNT=""
    CURRENT_PID=""
}

cleanup_all() {
    force_case_cleanup
    if [ -n "$WORK_ROOT" ] && [ -d "$WORK_ROOT" ]; then
        local remaining
        remaining=$(mountpoints_under "$WORK_ROOT" 2>/dev/null || true)
        if [ -z "$remaining" ]; then
            rm -rf "$WORK_ROOT"
        else
            printf 'warning: leaving %s because mounts remain under it:\n%s\n' "$WORK_ROOT" "$remaining" >&2
        fi
    fi
}
trap cleanup_all EXIT

run_user() {
    local user=$1
    shift
    local uid gid
    uid=$(id -u "$user" 2>/dev/null) || return 127
    gid=$(id -g "$user" 2>/dev/null) || return 127
    setpriv --reuid="$uid" --regid="$gid" --clear-groups "$@"
}

user_exists() {
    local user=$1
    command -v id >/dev/null 2>&1 && id -u "$user" >/dev/null 2>&1
}

user_desc() {
    local user=$1
    printf '%s(uid=%s,gid=%s)' "$user" "$(id -u "$user" 2>/dev/null || printf unknown)" "$(id -g "$user" 2>/dev/null || printf unknown)"
}

build_binary() {
    local kind=$1 output log
    if [ "$kind" = hello ]; then
        if [ -n "$HELLO_BIN" ] && [ -x "$HELLO_BIN" ]; then
            return 0
        fi
        output="$WORK_ROOT/bin/bfuser-example-hello"
        log="$LOG_DIR/build-hello.log"
        if ! (cd "$REPO_ROOT" && blood build bfuser_example_hello.main -o "$output") >"$log" 2>&1; then
            log_case "FAIL build bfuser_example_hello.main"
            log_case_file "build log" "$log"
            return 1
        fi
        chmod 755 "$output"
        HELLO_BIN=$output
        return 0
    fi
    if [ "$kind" = simple ]; then
        if [ -n "$SIMPLE_BIN" ] && [ -x "$SIMPLE_BIN" ]; then
            return 0
        fi
        output="$WORK_ROOT/bin/bfuser-example-simple"
        log="$LOG_DIR/build-simple.log"
        if ! (cd "$REPO_ROOT" && blood build bfuser_example_simple.main -o "$output") >"$log" 2>&1; then
            log_case "FAIL build bfuser_example_simple.main"
            log_case_file "build log" "$log"
            return 1
        fi
        chmod 755 "$output"
        SIMPLE_BIN=$output
        return 0
    fi
    return 1
}

unavailable_case() {
    CASE_NOTES=$1
    log_case "NOT-VERIFIED $1"
    return 2
}

fail_case() {
    CASE_NOTES=$1
    log_case "FAIL $1"
    return 1
}

need_helper() {
    if [ -z "$HELPER_PATH" ] || [ ! -x "$HELPER_PATH" ]; then
        unavailable_case "missing prerequisite: FUSE helper (set FUSERMOUNT_PATH or --helper)"
        return 2
    fi
    return 0
}

need_fusermount3_helper() {
    need_helper || return $?
    case "$(helper_basename)" in
        fusermount3*)
            return 0
            ;;
        *)
            unavailable_case "upstream allow_root_test runs only with fusermount3 (selected helper: $HELPER_PATH)"
            return 2
            ;;
    esac
}

need_legacy_fusermount_helper() {
    need_helper || return $?
    case "$(helper_basename)" in
        fusermount)
            return 0
            ;;
        *)
            unavailable_case "legacy helper case requires legacy fusermount (selected helper: $HELPER_PATH)"
            return 2
            ;;
    esac
}

need_user() {
    local label=$1 user=$2
    if ! user_exists "$user"; then
        unavailable_case "missing prerequisite: $label user '$user' does not exist"
        return 2
    fi
    return 0
}

need_active_user_allow_other() {
    if ! fuse_conf_has_user_allow_other; then
        unavailable_case "requires active user_allow_other in $FUSE_CONF; script never edits fuse.conf"
        return 2
    fi
    return 0
}

need_absent_user_allow_other() {
    if fuse_conf_has_user_allow_other; then
        unavailable_case "requires user_allow_other absent from $FUSE_CONF; script never edits fuse.conf"
        return 2
    fi
    return 0
}

make_case_dirs() {
    local name=$1 owner=${2:-}
    local dir="$WORK_ROOT/$name"
    mkdir -p "$dir/mnt" || return 1
    chmod 755 "$dir" "$dir/mnt" || return 1
    if [ -n "$owner" ]; then
        chown "$(id -u "$owner"):$(id -g "$owner")" "$dir/mnt" || return 1
    fi
    printf '%s\n' "$dir"
}

check_mount_basics() {
    local mnt=$1 fstype options
    fstype=$(mount_fstype_for "$mnt" 2>/dev/null) || {
        log_case "FAIL no FUSE mount at $mnt"
        return 1
    }
    case "$fstype" in
        fuse|fuse.*|fuseblk) ;;
        *)
            log_case "FAIL unexpected fstype '$fstype' at $mnt"
            return 1
            ;;
    esac
    options=$(mount_options_for "$mnt")
    log_case "mountpoint=$mnt fstype=$fstype options=$options"
    return 0
}

assert_can_read_as_user() {
    local user=$1 path=$2 expected=$3 content rc
    if [ "$user" = root ]; then
        content=$(cat "$path" 2>>"$LOG_DIR/$CASE_NAME.log")
        rc=$?
    else
        content=$(run_user "$user" cat "$path" 2>>"$LOG_DIR/$CASE_NAME.log")
        rc=$?
    fi
    if [ "$rc" -ne 0 ]; then
        log_case "FAIL $user could not read $path (exit $rc)"
        return 1
    fi
    if [ "$content" != "$expected" ]; then
        log_case "FAIL $user read '$content', expected '$expected'"
        return 1
    fi
    log_case "OK $user read $path"
    return 0
}

assert_cannot_read_as_user() {
    local user=$1 path=$2
    if run_user "$user" cat "$path" >>"$LOG_DIR/$CASE_NAME.log" 2>&1; then
        log_case "FAIL $user unexpectedly read $path"
        return 1
    fi
    log_case "OK $user denied reading $path"
    return 0
}

finish_mounted_server() {
    local mnt=$1 pid=$2 rc
    if ! unmount_external "$mnt"; then
        log_case "FAIL external unmount did not remove $mnt"
        return 1
    fi
    if ! wait_for_unmount "$mnt"; then
        log_case "FAIL mount remained at $mnt after external unmount"
        return 1
    fi
    CURRENT_MNT=""
    wait_server_exit "$pid"
    rc=$?
    CURRENT_PID=""
    if [ "$rc" -ne 0 ]; then
        log_case "FAIL server exited $rc after external unmount"
        return 1
    fi
    log_case "OK server exited 0 after external unmount"
    return 0
}

case_direct_no_helper() {
    CASE_NOTES="root direct mount with FUSERMOUNT_PATH=/bin/false; content read; kill and manual unmount"
    build_binary hello || return 1
    local dir mnt out err pid fstype content
    dir=$(make_case_dirs direct-no-helper) || return 1
    mnt="$dir/mnt"
    out="$LOG_DIR/direct-no-helper.out"
    err="$LOG_DIR/direct-no-helper.err"

    log_case "command: FUSERMOUNT_PATH=/bin/false $HELLO_BIN --mount-point $mnt"
    env FUSERMOUNT_PATH=/bin/false "$HELLO_BIN" --mount-point "$mnt" >"$out" 2>"$err" &
    pid=$!
    CURRENT_MNT=$mnt
    CURRENT_PID=$pid
    if ! wait_for_mount "$mnt" "$pid"; then
        log_case "FAIL direct mount did not appear"
        log_case_file "server stdout" "$out"
        log_case_file "server stderr" "$err"
        return 1
    fi
    check_mount_basics "$mnt" || return 1
    assert_can_read_as_user root "$mnt/hello.txt" "Hello World!" || return 1
    log_case "kill -KILL $pid and manual unmount like upstream kill_and_unmount(Manual)"
    kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    CURRENT_PID=""
    if is_mounted_at "$mnt"; then
        unmount_external "$mnt" || {
            log_case "FAIL manual unmount failed"
            return 1
        }
    fi
    if ! wait_for_unmount "$mnt"; then
        log_case "FAIL manual unmount left $mnt mounted"
        return 1
    fi
    CURRENT_MNT=""
    log_case "OK direct mount worked with helper disabled and manual unmount removed it"
    return 0
}

case_helper_auto_exit() {
    CASE_NOTES="helper=$(helper_basename) AutoUnmount process-exit unmount after SIGKILL"
    build_binary hello || return 1
    need_helper || return $?
    local dir mnt out err pid content rc
    dir=$(make_case_dirs helper-auto-exit) || return 1
    mnt="$dir/mnt"
    out="$LOG_DIR/helper-auto-exit.out"
    err="$LOG_DIR/helper-auto-exit.err"

    log_case "helper=$HELPER_PATH version=$(helper_version)"
    log_case "command: FUSERMOUNT_PATH=$HELPER_PATH $HELLO_BIN --auto-unmount --mount-point $mnt"
    env FUSERMOUNT_PATH="$HELPER_PATH" "$HELLO_BIN" --auto-unmount --mount-point "$mnt" >"$out" 2>"$err" &
    pid=$!
    CURRENT_MNT=$mnt
    CURRENT_PID=$pid
    if ! wait_for_mount "$mnt" "$pid"; then
        log_case "FAIL AutoUnmount helper mount did not appear"
        log_case_file "server stdout" "$out"
        log_case_file "server stderr" "$err"
        return 1
    fi
    check_mount_basics "$mnt" || return 1
    assert_can_read_as_user root "$mnt/hello.txt" "Hello World!" || return 1
    log_case "kill -KILL $pid and wait for AutoUnmount helper to unmount"
    kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
    CURRENT_PID=""
    if ! wait_for_unmount "$mnt"; then
        log_case "FAIL AutoUnmount helper left $mnt mounted after process exit"
        return 1
    fi
    CURRENT_MNT=""
    log_case "OK AutoUnmount helper unmounted after process exit"
    return 0
}

case_legacy_helper() {
    local mode=$1 flags=$2
    CASE_NOTES="non-root owner=$OWNER_USER helper=$(helper_basename) legacy helper mount/read/external helper unmount"
    build_binary hello || return 1
    need_legacy_fusermount_helper || return $?
    need_user owner "$OWNER_USER" || return $?
    need_user other "$OTHER_USER" || return $?
    local dir mnt out err pid

    dir=$(make_case_dirs "legacy-helper-$mode" "$OWNER_USER") || return 1
    mnt="$dir/mnt"
    out="$LOG_DIR/legacy-helper-$mode.out"
    err="$LOG_DIR/legacy-helper-$mode.err"

    log_case "owner=$(user_desc "$OWNER_USER") other=$(user_desc "$OTHER_USER") helper=$HELPER_PATH version=$(helper_version) info=$(ls -l "$HELPER_PATH" 2>/dev/null || true)"
    log_case "command: setpriv --reuid=$(id -u "$OWNER_USER") --regid=$(id -g "$OWNER_USER") --clear-groups env FUSERMOUNT_PATH=$HELPER_PATH $HELLO_BIN --mount-point $mnt $flags"
    run_user "$OWNER_USER" env FUSERMOUNT_PATH="$HELPER_PATH" "$HELLO_BIN" --mount-point "$mnt" $flags >"$out" 2>"$err" &
    pid=$!
    CURRENT_MNT=$mnt
    CURRENT_PID=$pid
    if ! wait_for_mount "$mnt" "$pid"; then
        log_case "FAIL legacy helper mount did not appear"
        log_case_file "server stdout" "$out"
        log_case_file "server stderr" "$err"
        return 1
    fi
    check_mount_basics "$mnt" || return 1
    assert_can_read_as_user "$OWNER_USER" "$mnt/hello.txt" "Hello World!" || return 1
    assert_cannot_read_as_user "$OTHER_USER" "$mnt/hello.txt" || return 1
    finish_mounted_server "$mnt" "$pid" || return 1
    log_case "OK legacy fusermount $mode helper mount, owner read, other denied, and helper unmount"
    return 0
}

case_allow_root() {
    local mode=$1 flags=$2
    CASE_NOTES="non-root owner=$OWNER_USER other=$OTHER_USER helper=$(helper_basename) root/owner read other denied"
    build_binary hello || return 1
    need_fusermount3_helper || return $?
    need_active_user_allow_other || return $?
    need_user owner "$OWNER_USER" || return $?
    need_user other "$OTHER_USER" || return $?
    local dir mnt out err pid options
    dir=$(make_case_dirs "allow-root-$mode" "$OWNER_USER") || return 1
    mnt="$dir/mnt"
    out="$LOG_DIR/allow-root-$mode.out"
    err="$LOG_DIR/allow-root-$mode.err"

    log_case "owner=$(user_desc "$OWNER_USER") other=$(user_desc "$OTHER_USER") helper=$HELPER_PATH"
    log_case "command: setpriv --reuid=$(id -u "$OWNER_USER") --regid=$(id -g "$OWNER_USER") --clear-groups env FUSERMOUNT_PATH=$HELPER_PATH $HELLO_BIN --mount-point $mnt --allow-root $flags"
    run_user "$OWNER_USER" env FUSERMOUNT_PATH="$HELPER_PATH" "$HELLO_BIN" --mount-point "$mnt" --allow-root $flags >"$out" 2>"$err" &
    pid=$!
    CURRENT_MNT=$mnt
    CURRENT_PID=$pid
    if ! wait_for_mount "$mnt" "$pid"; then
        log_case "FAIL allow-root mount did not appear"
        log_case_file "server stdout" "$out"
        log_case_file "server stderr" "$err"
        return 1
    fi
    check_mount_basics "$mnt" || return 1
    options=$(mount_options_for "$mnt")
    case ",$options," in
        *,allow_other,*) log_case "OK mount carries allow_other" ;;
        *)
            log_case "FAIL root-and-owner mount lacks allow_other: $options"
            return 1
            ;;
    esac
    assert_can_read_as_user root "$mnt/hello.txt" "Hello World!" || return 1
    assert_can_read_as_user "$OWNER_USER" "$mnt/hello.txt" "Hello World!" || return 1
    assert_cannot_read_as_user "$OTHER_USER" "$mnt/hello.txt" || return 1
    finish_mounted_server "$mnt" "$pid" || return 1
    log_case "OK allow-root $mode ACL behavior"
    return 0
}

case_acl_all_helper() {
    CASE_NOTES="non-root owner=$OWNER_USER other=$OTHER_USER helper=$(helper_basename) All ACL allows root/owner/other"
    build_binary hello || return 1
    need_helper || return $?
    need_active_user_allow_other || return $?
    need_user owner "$OWNER_USER" || return $?
    need_user other "$OTHER_USER" || return $?
    local dir mnt out err pid options
    dir=$(make_case_dirs acl-all-helper "$OWNER_USER") || return 1
    mnt="$dir/mnt"
    out="$LOG_DIR/acl-all-helper.out"
    err="$LOG_DIR/acl-all-helper.err"

    log_case "owner=$(user_desc "$OWNER_USER") other=$(user_desc "$OTHER_USER") helper=$HELPER_PATH"
    log_case "command: setpriv --reuid=$(id -u "$OWNER_USER") --regid=$(id -g "$OWNER_USER") --clear-groups env FUSERMOUNT_PATH=$HELPER_PATH $HELLO_BIN --auto-unmount --mount-point $mnt"
    run_user "$OWNER_USER" env FUSERMOUNT_PATH="$HELPER_PATH" "$HELLO_BIN" --auto-unmount --mount-point "$mnt" >"$out" 2>"$err" &
    pid=$!
    CURRENT_MNT=$mnt
    CURRENT_PID=$pid
    if ! wait_for_mount "$mnt" "$pid"; then
        log_case "FAIL All-ACL helper mount did not appear"
        log_case_file "server stdout" "$out"
        log_case_file "server stderr" "$err"
        return 1
    fi
    check_mount_basics "$mnt" || return 1
    options=$(mount_options_for "$mnt")
    case ",$options," in
        *,allow_other,*) log_case "OK mount carries allow_other" ;;
        *)
            log_case "FAIL All-ACL mount lacks allow_other: $options"
            return 1
            ;;
    esac
    assert_can_read_as_user root "$mnt/hello.txt" "Hello World!" || return 1
    assert_can_read_as_user "$OWNER_USER" "$mnt/hello.txt" "Hello World!" || return 1
    assert_can_read_as_user "$OTHER_USER" "$mnt/hello.txt" "Hello World!" || return 1
    finish_mounted_server "$mnt" "$pid" || return 1
    log_case "OK All ACL admitted root, owner, and other users"
    return 0
}

case_no_user_allow_other() {
    local mode=$1 flags=$2
    CASE_NOTES="non-root simple --auto-unmount without user_allow_other exits 2 and leaves no mount"
    build_binary simple || return 1
    need_helper || return $?
    need_absent_user_allow_other || return $?
    need_user noallow "$NOALLOW_USER" || return $?
    local dir mnt data out err rc
    dir=$(make_case_dirs "no-user-allow-other-$mode" "$NOALLOW_USER") || return 1
    mnt="$dir/mnt"
    data="$dir/data"
    mkdir -p "$data" || return 1
    chown "$(id -u "$NOALLOW_USER"):$(id -g "$NOALLOW_USER")" "$data" || return 1
    out="$LOG_DIR/no-user-allow-other-$mode.out"
    err="$LOG_DIR/no-user-allow-other-$mode.err"

    log_case "user=$(user_desc "$NOALLOW_USER") helper=$HELPER_PATH fuse_conf=$(fuse_conf_state)"
    log_case "command: setpriv --reuid=$(id -u "$NOALLOW_USER") --regid=$(id -g "$NOALLOW_USER") --clear-groups env FUSERMOUNT_PATH=$HELPER_PATH $SIMPLE_BIN --auto-unmount $flags --data-dir $data --mount-point $mnt"
    CURRENT_MNT=$mnt
    timeout "$TIMEOUT_SECONDS" setpriv \
        --reuid="$(id -u "$NOALLOW_USER")" \
        --regid="$(id -g "$NOALLOW_USER")" \
        --clear-groups \
        env FUSERMOUNT_PATH="$HELPER_PATH" \
        "$SIMPLE_BIN" --auto-unmount $flags --data-dir "$data" --mount-point "$mnt" \
        >"$out" 2>"$err"
    rc=$?
    log_case "exit_status=$rc"
    log_case_file "stdout" "$out"
    log_case_file "stderr" "$err"
    if is_mounted_at "$mnt"; then
        log_case "FAIL mount remained after missing user_allow_other rejection"
        return 1
    fi
    if [ "$rc" -ne 2 ]; then
        log_case "FAIL expected exit code 2 for missing user_allow_other, got $rc"
        return 1
    fi
    CURRENT_MNT=""
    log_case "OK missing user_allow_other rejected with exit 2 and no mount"
    return 0
}

# --- global prerequisites --------------------------------------------------

started_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
meta started_at "$started_at"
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
meta machine "$actual_machine"
meta kernel "Linux ${kernel_release:-unknown} ${actual_machine}"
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
blood_path=$(command -v blood 2>/dev/null || true)
meta blood_path "${blood_path:-missing}"
if [ -n "$blood_path" ]; then
    meta blood_version "$(blood --version 2>&1 | head -n 1 || true)"
else
    meta blood_version missing
fi
meta fuse_conf "$(fuse_conf_state)"
meta fuse_conf_path "$FUSE_CONF"
meta helper_path "${HELPER_PATH:-missing}"
meta helper_basename "$(helper_basename)"
meta helper_version "$(helper_version)"
meta owner_user "$OWNER_USER"
meta other_user "$OTHER_USER"
meta noallow_user "$NOALLOW_USER"
for pair in "owner:$OWNER_USER" "other:$OTHER_USER" "noallow:$NOALLOW_USER"; do
    label=${pair%%:*}
    user=${pair#*:}
    if user_exists "$user"; then
        meta "${label}_identity" "$(user_desc "$user")"
    else
        meta "${label}_identity" "missing"
    fi
done
meta selected_cases "$SELECTED_CASES"
meta command "$0 --log-dir $LOG_DIR --case $(printf '%s' "$SELECTED_CASES" | sed 's/ / --case /g')"

GLOBAL_REASON=""
if [ "$actual_system" != "Linux" ]; then
    GLOBAL_REASON="missing prerequisite: Linux host (got $actual_system)"
elif [ "$(id -u 2>/dev/null || printf unknown)" != "0" ]; then
    GLOBAL_REASON="missing prerequisite: root uid 0 required"
elif [ ! -c "$DEV_FUSE" ]; then
    GLOBAL_REASON="missing prerequisite: $DEV_FUSE is not a character device"
elif ! ( exec 9<>"$DEV_FUSE" ) 2>/dev/null; then
    GLOBAL_REASON="missing prerequisite: $DEV_FUSE could not be opened"
elif ! ([ -r "$PROC_FILESYSTEMS" ] && grep -Eq '[[:space:]]fuse([[:space:]]|$)' "$PROC_FILESYSTEMS"); then
    GLOBAL_REASON="missing prerequisite: fuse not listed in $PROC_FILESYSTEMS"
elif [ -z "$blood_path" ]; then
    GLOBAL_REASON="missing prerequisite: blood command"
elif ! command -v setpriv >/dev/null 2>&1; then
    GLOBAL_REASON="missing prerequisite: setpriv command"
elif ! command -v timeout >/dev/null 2>&1; then
    GLOBAL_REASON="missing prerequisite: timeout command"
fi

if [ -n "$GLOBAL_REASON" ]; then
    meta finished_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    meta outcome not-verified
    meta outcome_reason "$GLOBAL_REASON"
    for c in $SELECTED_CASES; do
        record_result "$c" "run-host-suite case" not-verified - "$GLOBAL_REASON"
    done
    printf '\n--- host-suite metadata ---\n'
    cat "$METADATA"
    printf '\n--- host-suite results ---\n'
    cat "$RESULTS"
    exit 1
fi

meta dev_fuse "character-device; $(ls -l "$DEV_FUSE" 2>/dev/null || true)"
meta fuse_filesystem "$(grep -E '[[:space:]]fuse([[:space:]]|$)' "$PROC_FILESYSTEMS" | head -n 1)"
uid_line=$(grep '^Uid:' /proc/self/status 2>/dev/null | head -n 1 || true)
gid_line=$(grep '^Gid:' /proc/self/status 2>/dev/null | head -n 1 || true)
cap_eff=$(awk '/^CapEff:/ { print $2; exit }' /proc/self/status 2>/dev/null || true)
meta proc_uid "$uid_line"
meta proc_gid "$gid_line"
meta cap_eff "${cap_eff:-missing}"
meta user_namespace "$(if awk 'NF == 3 && $1 == 0 && $2 == 0 && $3 == 4294967295 { found = 1 } END { exit !(found && NR == 1) }' /proc/self/uid_map 2>/dev/null; then printf initial; else printf custom; fi)"

WORK_ROOT=$(mktemp -d /tmp/bfuser-host-suite.XXXXXX) || {
    printf 'error: could not create temporary work root\n' >&2
    exit 1
}
chmod 755 "$WORK_ROOT" || exit 1
mkdir -p "$WORK_ROOT/bin" || exit 1

OVERALL=0
ANY_FAIL=0
ANY_NOT_VERIFIED=0
for CASE_NAME in $SELECTED_CASES; do
    CASE_NOTES=""
    CURRENT_MNT=""
    CURRENT_PID=""
    : > "$LOG_DIR/$CASE_NAME.log"
    rc=0
    case "$CASE_NAME" in
        direct-no-helper) case_direct_no_helper || rc=$? ;;
        helper-auto-exit) case_helper_auto_exit || rc=$? ;;
        legacy-helper-sync) case_legacy_helper sync "" || rc=$? ;;
        legacy-helper-async) case_legacy_helper async "--async" || rc=$? ;;
        allow-root-sync) case_allow_root sync "" || rc=$? ;;
        allow-root-async) case_allow_root async "--async" || rc=$? ;;
        acl-all-helper) case_acl_all_helper || rc=$? ;;
        no-user-allow-other-sync) case_no_user_allow_other sync "" || rc=$? ;;
        no-user-allow-other-async) case_no_user_allow_other async "--async" || rc=$? ;;
        *) fail_case "internal: unknown case $CASE_NAME" || rc=$? ;;
    esac
    force_case_cleanup
    if [ "$rc" -eq 0 ]; then
        record_result "$CASE_NAME" "run-host-suite case" pass 0 "$CASE_NOTES"
        printf 'PASS %s\n' "$CASE_NAME"
    elif [ "$rc" -eq 2 ]; then
        record_result "$CASE_NAME" "run-host-suite case" not-verified - "$CASE_NOTES"
        printf 'NOT-VERIFIED %s: %s\n' "$CASE_NAME" "$CASE_NOTES"
        OVERALL=1
        ANY_NOT_VERIFIED=1
    else
        record_result "$CASE_NAME" "run-host-suite case" fail "$rc" "$CASE_NOTES"
        printf 'FAIL %s: %s\n' "$CASE_NAME" "$CASE_NOTES"
        OVERALL=1
        ANY_FAIL=1
    fi
done

meta finished_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
if [ "$OVERALL" -eq 0 ]; then
    meta outcome pass
elif [ "$ANY_FAIL" -ne 0 ]; then
    meta outcome fail
else
    meta outcome not-verified
    meta outcome_reason "one or more selected cases have unmet prerequisites or configuration"
fi
printf '\n--- host-suite metadata ---\n'
cat "$METADATA"
printf '\n--- host-suite results ---\n'
cat "$RESULTS"
exit "$OVERALL"
