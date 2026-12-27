#!/usr/bin/env bash
# Run pinned pjdfstest against an already-provided disposable FUSE mount.
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
. "$SCRIPT_DIR/lib/live-common.sh"

usage() {
    cat <<'EOF'
Usage:
  run-pjdfstest.sh --mount DIR --suite-dir DIR --results-dir DIR \
    --variant sync|async-session-thread [--mount-mode MODE] [--check]

The mount must already be provided, mounted as FUSE, and disposable. This
runner does not mount or unmount it. It runs the pinned upstream pjdfstest
command `prove -rf <suite>/tests` from the mount point and records the log,
metadata, and exit status. The upstream Linux pjdfs.sh applies no exclusions;
the Tokio variant is rejected by the parity contract.

--check validates the inputs and prints the plan without running cases.
EOF
}

MOUNT=""
SUITE_DIR=""
RESULTS_DIR=""
VARIANT=""
MOUNT_MODE=""
CHECK=0

while [ $# -gt 0 ]; do
    case "$1" in
        --mount)
            [ $# -ge 2 ] || die "--mount requires a directory"
            MOUNT=$2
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
        --mount-mode)
            [ $# -ge 2 ] || die "--mount-mode requires a value"
            MOUNT_MODE=$2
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

[ -n "$MOUNT" ] || die "--mount is required"
[ -n "$SUITE_DIR" ] || die "--suite-dir is required"
[ -n "$RESULTS_DIR" ] || die "--results-dir is required"
[ -n "$VARIANT" ] || die "--variant is required"
case "$RESULTS_DIR" in
    /*) ;;
    *) die "--results-dir must be an absolute path: $RESULTS_DIR" ;;
esac
case "$MOUNT_MODE" in
    ''|direct|fusermount3|fusermount|external_fd) ;;
    *) die "invalid --mount-mode '$MOUNT_MODE'" ;;
esac

VARIANT=$(validate_variant "$VARIANT") || exit 1
API_OPTION=$(variant_api_option "$VARIANT") || exit 1
MOUNT_CANONICAL=$(verify_fuse_mount "$MOUNT") || exit 1
MOUNT_FSTYPE=$(mount_fstype_for "$MOUNT_CANONICAL") || exit 1
export GIT_CONFIG_COUNT=1
export GIT_CONFIG_KEY_0=safe.directory
export GIT_CONFIG_VALUE_0="$SUITE_DIR"
verify_pjdfstest_suite "$SUITE_DIR"
refuse_results_inside "$RESULTS_DIR" "$MOUNT_CANONICAL" "mounted filesystem"
require_fresh_results_dir "$RESULTS_DIR"

for cmd in prove bc openssl dd; do
    require_command "$cmd"
done

RUN_COMMAND="cd $MOUNT_CANONICAL && prove -rf $SUITE_DIR/tests"

if [ "$CHECK" -eq 1 ]; then
    printf 'mode=check\n'
    printf 'suite=pjdfstest\n'
    printf 'suite_revision=%s\n' "$PJDFSTEST_REVISION"
    printf 'reference_revision=%s\n' "$FUSER_REFERENCE_REVISION"
    printf 'upstream_script=fuser:pjdfs.sh@%s\n' "$FUSER_REFERENCE_REVISION"
    printf 'variant=%s\n' "$VARIANT"
    printf 'api_option=%s\n' "${API_OPTION:-none}"
    printf 'mount=%s\n' "$MOUNT_CANONICAL"
    printf 'mount_fstype=%s\n' "$MOUNT_FSTYPE"
    printf 'mount_mode=%s\n' "${MOUNT_MODE:-unknown}"
    printf 'results_dir=%s\n' "$RESULTS_DIR"
    printf 'filters_and_exclusions=none (upstream Linux pjdfs.sh runs prove -rf over all tests)\n'
    printf 'command=%s\n' "$RUN_COMMAND"
    exit 0
fi

require_linux
require_root

mkdir -p "$RESULTS_DIR" || die "could not create results directory: $RESULTS_DIR"
refuse_results_inside "$RESULTS_DIR" "$MOUNT_CANONICAL" "mounted filesystem"
require_fresh_results_dir "$RESULTS_DIR"

emit_metadata "$RESULTS_DIR/metadata.txt" \
    "suite=pjdfstest" \
    "suite_revision=$PJDFSTEST_REVISION" \
    "reference_revision=$FUSER_REFERENCE_REVISION" \
    "upstream_script=fuser:pjdfs.sh@$FUSER_REFERENCE_REVISION" \
    "variant=$VARIANT" \
    "api_option=${API_OPTION:-none}" \
    "target=$(target_slug)" \
    "kernel=$(uname -r 2>/dev/null || printf unknown)" \
    "uid=$(id -u)" \
    "mount=$MOUNT_CANONICAL" \
    "mount_fstype=$MOUNT_FSTYPE" \
    "mount_mode=${MOUNT_MODE:-unknown}" \
    "filters_and_exclusions=none (upstream Linux pjdfs.sh runs prove -rf over all tests)" \
    "command=$RUN_COMMAND" || die "could not write metadata into $RESULTS_DIR"

(
    cd "$MOUNT_CANONICAL" || exit 1
    set +e
    prove -rf "$SUITE_DIR/tests" 2>&1 | tee "$RESULTS_DIR/pjdfs.log"
    statuses=("${PIPESTATUS[@]}")
    prove_status=${statuses[0]}
    tee_status=${statuses[1]}
    if [ "$tee_status" -ne 0 ]; then
        exit "$tee_status"
    fi
    exit "$prove_status"
)
status=$?
if [ ! -s "$RESULTS_DIR/pjdfs.log" ]; then
    warn "pjdfstest log is missing or empty: $RESULTS_DIR/pjdfs.log"
    if [ "$status" -eq 0 ]; then
        status=1
    fi
fi
printf '%s\n' "$status" > "$RESULTS_DIR/exit_status" || die "could not write exit status into $RESULTS_DIR"
exit "$status"
