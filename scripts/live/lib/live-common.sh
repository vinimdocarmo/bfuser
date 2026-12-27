# Shared helpers for the live POSIX suite runners.
# Sourced by scripts/live/*.sh; not executed directly.

FUSER_REFERENCE_REVISION="b5b0f1d681914755582087bfe8b86bf754ff6509"
FUSER_REFERENCE_REPO="https://github.com/cberner/fuser.git"

PJDFSTEST_REPO="https://github.com/fleetfs/pjdfstest.git"
PJDFSTEST_REVISION="d3beed6f5f15c204a8af3df2f518241931a42e94"

XFSTESTS_REPO="https://github.com/fleetfs/fuse-xfstests.git"
XFSTESTS_REF="fleetfs-xfs-v2026.03.20"
XFSTESTS_REVISION="2fde5edbff502197ec41d90c4b97dc0d961854f0"

LIVE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
XFSTESTS_EXCLUSIONS="$LIVE_DIR/xfstests-exclusions.txt"

# Overridable only for exercising the checks without a Linux host. Real runs
# use the upstream paths: /proc/self/mountinfo, /dev/fuse, and /code/logs.
LIVE_MOUNTINFO="${BFUSER_LIVE_MOUNTINFO:-/proc/self/mountinfo}"
LIVE_DEV_FUSE="${BFUSER_LIVE_DEV_FUSE:-/dev/fuse}"
LIVE_CODE_LOGS_DIR="${BFUSER_LIVE_CODE_LOGS_DIR:-/code/logs}"

die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

require_linux() {
    local system
    system=$(uname -s 2>/dev/null) || die "could not run uname -s"
    [ "$system" = "Linux" ] || die "live suites require Linux (got ${system:-unknown}); this host is not a runnable live environment"
}

require_root() {
    local uid
    uid=$(id -u 2>/dev/null) || die "could not run id -u"
    [ "$uid" = "0" ] || die "live suites require uid 0 (got ${uid:-unknown})"
}

canonical_existing_dir() {
    local path=$1 resolved
    [ -d "$path" ] || return 1
    resolved=$(cd -- "$path" 2>/dev/null && pwd -P) || return 1
    printf '%s\n' "$resolved"
}

# Print the fstype of the mount at the exact path, or return 1 if not mounted.
# When mounts are stacked on the same path, the last mountinfo entry wins.
mount_fstype_for() {
    local target=$1 file=${2:-$LIVE_MOUNTINFO}
    [ -r "$file" ] || return 1
    awk -v target="$target" '
        function unescape(s) {
            gsub(/\\040/, " ", s)
            gsub(/\\011/, "\t", s)
            gsub(/\\012/, "\n", s)
            gsub(/\\134/, "\\", s)
            return s
        }
        {
            sep = 0
            for (i = 1; i <= NF; i++) {
                if ($i == "-") {
                    sep = i
                    break
                }
            }
            if (sep == 0) {
                next
            }
            mnt = unescape($5)
            if (mnt == target) {
                result = unescape($(sep + 1))
            }
        }
        END {
            if (result == "") {
                exit 1
            }
            print result
        }
    ' "$file"
}

# Print every mountpoint at or below base from mountinfo, including bind
# mounts. Return 0 when inspection succeeded (possibly with no matches), and 2
# when mountinfo cannot be inspected or parsed. Callers must fail closed on 2.
mountpoints_under() {
    local base=$1 file=${2:-$LIVE_MOUNTINFO} rc
    [ -n "$base" ] || return 2
    [ -r "$file" ] || return 2
    awk -v base="$base" '
        function unescape(s) {
            gsub(/\\040/, " ", s)
            gsub(/\\011/, "\t", s)
            gsub(/\\012/, "\n", s)
            gsub(/\\134/, "\\", s)
            return s
        }
        BEGIN {
            invalid = 0
        }
        {
            sep = 0
            for (i = 1; i <= NF; i++) {
                if ($i == "-") {
                    sep = i
                    break
                }
            }
            if (sep == 0 || NF < sep + 1 || $5 == "") {
                invalid = 1
                next
            }
            mnt = unescape($5)
            if (mnt == base || index(mnt, base "/") == 1) {
                print mnt
            }
        }
        END {
            if (invalid) {
                exit 2
            }
        }
    ' "$file"
    rc=$?
    [ "$rc" -eq 0 ] && return 0
    return 2
}

# Validate and print the canonical path of an already-provided disposable
# FUSE mount. Refuses arbitrary directories and non-FUSE mounts.
verify_fuse_mount() {
    local input=$1 mount fstype
    [ -n "$input" ] || die "--mount is required"
    case "$input" in
        *$'\n'*) die "mount path must not contain a newline" ;;
    esac
    [ -d "$input" ] || die "mount point is not a directory: $input"
    mount=$(canonical_existing_dir "$input") || die "cannot resolve mount point: $input"
    [ "$mount" != "/" ] || die "refusing to run a destructive suite on /"
    fstype=$(mount_fstype_for "$mount") || die "path is not mounted according to $LIVE_MOUNTINFO: $mount"
    case "$fstype" in
        fuse|fuse.*|fuseblk) ;;
        *) die "refusing to run a suite on non-FUSE mount $mount (fstype: $fstype)" ;;
    esac
    printf '%s\n' "$mount"
}

# Verify a checkout is exactly the requested revision with no tracked edits.
verify_git_pin() {
    local dir=$1 expected=$2 label=$3 actual dirty
    require_command git
    [ -d "$dir" ] || die "$label directory does not exist: $dir"
    actual=$(git -C "$dir" rev-parse HEAD 2>/dev/null) || die "$label is not a git checkout: $dir"
    [ "$actual" = "$expected" ] || die "$label revision mismatch: expected $expected, got $actual"
    dirty=$(git -C "$dir" status --porcelain --untracked-files=no 2>/dev/null) || die "could not inspect $label checkout: $dir"
    [ -z "$dirty" ] || die "$label checkout has tracked modifications: $dir"
}

validate_variant() {
    case "$1" in
        sync)
            printf 'sync\n'
            ;;
        async-session-thread|async)
            printf 'async-session-thread\n'
            ;;
        tokio|async-tokio)
            die "the Tokio runtime variant is excluded by the parity contract; use sync or async-session-thread"
            ;;
        *)
            die "unknown variant '$1' (expected sync or async-session-thread)"
            ;;
    esac
}

variant_api_option() {
    case "$1" in
        sync) printf '\n' ;;
        async-session-thread) printf '%s\n' "--async" ;;
        *) die "unknown canonical variant: $1" ;;
    esac
}

target_slug() {
    local arch
    arch=$(uname -m 2>/dev/null) || arch=unknown
    case "$arch" in
        x86_64|amd64) printf 'linux-x64\n' ;;
        aarch64|arm64) printf 'linux-arm64\n' ;;
        *) printf 'unknown-%s\n' "$arch" ;;
    esac
}

verify_pjdfstest_suite() {
    local dir=$1
    verify_git_pin "$dir" "$PJDFSTEST_REVISION" pjdfstest
    [ -x "$dir/pjdfstest" ] || die "pjdfstest is not built at $dir/pjdfstest; run prepare-suites.sh"
}

verify_xfstests_suite() {
    local dir=$1
    verify_git_pin "$dir" "$XFSTESTS_REVISION" fuse-xfstests
    [ -x "$dir/check" ] || die "fuse-xfstests check script is missing or not executable at $dir/check"
    [ -f "$dir/include/builddefs" ] || die "fuse-xfstests is not built (missing include/builddefs at $dir); run prepare-suites.sh"
    [ -f "$dir/tests/generic/group.list" ] || die "fuse-xfstests group lists are not built (missing tests/generic/group.list at $dir); run prepare-suites.sh"
}

# Validate and print the canonical path of a dedicated empty directory.
# The runner creates and removes only its own run directory below this path.
validate_disposable_root() {
    local input=$1 root home resolved_home first critical
    [ -n "$input" ] || die "DISPOSABLE_ROOT is required"
    case "$input" in
        *$'\n'*) die "DISPOSABLE_ROOT must not contain a newline" ;;
    esac
    case "$input" in
        /*) ;;
        *) die "DISPOSABLE_ROOT must be an absolute path: $input" ;;
    esac
    [ -e "$input" ] || die "DISPOSABLE_ROOT does not exist: $input"
    [ -L "$input" ] && die "DISPOSABLE_ROOT must not be a symlink: $input"
    [ -d "$input" ] || die "DISPOSABLE_ROOT is not a directory: $input"
    root=$(canonical_existing_dir "$input") || die "cannot resolve DISPOSABLE_ROOT: $input"

    for critical in / /home /root /tmp /var /var/tmp /etc /usr /opt /srv /mnt /media /code /dev /proc /sys /bin /sbin /lib /lib64 /boot /run /private/tmp /private/var /private/var/tmp; do
        [ "$root" != "$critical" ] || die "refusing DISPOSABLE_ROOT=$root: not a dedicated suite directory"
    done

    home=${HOME:-}
    if [ -n "$home" ]; then
        resolved_home=$(canonical_existing_dir "$home" 2>/dev/null || printf '%s\n' "$home")
        [ "$root" != "$resolved_home" ] || die "refusing DISPOSABLE_ROOT=$root: it is HOME"
    fi

    first=$(find "$root" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null) || first=""
    [ -z "$first" ] || die "DISPOSABLE_ROOT must be an empty dedicated directory: $root"
    printf '%s\n' "$root"
}

# Parse an explicit xfstests mount fixture file into FIXTURE_* globals.
# Format is simple KEY=VALUE lines; the file is data, not shell code.
parse_xfstests_fixture() {
    local file=$1 line key value lineno
    [ -f "$file" ] || die "fixture file does not exist: $file"
    [ -r "$file" ] || die "fixture file is not readable: $file"

    FIXTURE_DISPOSABLE_ROOT=""
    FIXTURE_MOUNT_COMMAND=""
    FIXTURE_MOUNT_MODE=""
    lineno=0

    while IFS= read -r line || [ -n "$line" ]; do
        lineno=$((lineno + 1))
        line=${line%$'\r'}
        line=$(printf '%s' "$line" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
        case "$line" in
            ''|'#'*) continue ;;
        esac
        case "$line" in
            *=*) ;;
            *) die "fixture $file:$lineno: expected KEY=VALUE" ;;
        esac
        key=${line%%=*}
        value=${line#*=}
        key=$(printf '%s' "$key" | sed -e 's/[[:space:]]*$//')
        value=$(printf '%s' "$value" | sed -e 's/^[[:space:]]*//')
        case "$key" in
            DISPOSABLE_ROOT)
                [ -z "$FIXTURE_DISPOSABLE_ROOT" ] || die "fixture $file:$lineno: duplicate DISPOSABLE_ROOT"
                FIXTURE_DISPOSABLE_ROOT=$value
                ;;
            MOUNT_COMMAND)
                [ -z "$FIXTURE_MOUNT_COMMAND" ] || die "fixture $file:$lineno: duplicate MOUNT_COMMAND"
                FIXTURE_MOUNT_COMMAND=$value
                ;;
            MOUNT_MODE)
                [ -z "$FIXTURE_MOUNT_MODE" ] || die "fixture $file:$lineno: duplicate MOUNT_MODE"
                FIXTURE_MOUNT_MODE=$value
                ;;
            *)
                die "fixture $file:$lineno: unknown key $key"
                ;;
        esac
    done < "$file"

    [ -n "$FIXTURE_DISPOSABLE_ROOT" ] || die "fixture $file: missing DISPOSABLE_ROOT"
    [ -n "$FIXTURE_MOUNT_COMMAND" ] || die "fixture $file: missing MOUNT_COMMAND"
    case "$FIXTURE_MOUNT_MODE" in
        ''|direct|fusermount3|fusermount|external_fd) ;;
        *) die "fixture $file: invalid MOUNT_MODE '$FIXTURE_MOUNT_MODE'" ;;
    esac
}

# Validate a fixture file and set FIXTURE_DISPOSABLE_ROOT_RESOLVED.
# Also requires the compatible mount command to be an executable file.
verify_xfstests_fixture() {
    local file=$1 root command
    parse_xfstests_fixture "$file"
    root=$(validate_disposable_root "$FIXTURE_DISPOSABLE_ROOT") || exit 1
    command=$FIXTURE_MOUNT_COMMAND
    case "$command" in
        /*) ;;
        *) die "MOUNT_COMMAND must be an absolute path: $command" ;;
    esac
    [ -e "$command" ] || die "MOUNT_COMMAND does not exist: $command"
    [ ! -d "$command" ] || die "MOUNT_COMMAND is a directory, not an executable: $command"
    [ -x "$command" ] || die "MOUNT_COMMAND is not executable: $command"
    FIXTURE_DISPOSABLE_ROOT_RESOLVED=$root
}

# Resolve a path even when its last components do not exist yet, preserving a
# suffix below the nearest existing ancestor.
resolve_path_for_containment() {
    local path=$1 suffix="" base parent resolved
    while [ ! -e "$path" ] && [ ! -L "$path" ]; do
        base=$(basename "$path")
        suffix="/$base$suffix"
        parent=$(dirname "$path")
        [ "$parent" != "$path" ] || break
        path=$parent
    done
    if [ -d "$path" ]; then
        resolved=$(canonical_existing_dir "$path") || return 1
        printf '%s%s\n' "$resolved" "$suffix"
        return 0
    fi
    printf '%s%s\n' "$path" "$suffix"
}

# Reject a results directory inside a path that the suite will treat as its
# mounted filesystem or disposable data root.
refuse_results_inside() {
    local results=$1 forbidden=$2 label=$3
    case "$results" in
        "$forbidden"|"$forbidden"/*) die "results directory must be outside the $label: $results" ;;
    esac
    local resolved_results resolved_forbidden
    resolved_results=$(resolve_path_for_containment "$results") || die "cannot resolve results directory: $results"
    resolved_forbidden=$(canonical_existing_dir "$forbidden") || resolved_forbidden=$forbidden
    case "$resolved_results" in
        "$resolved_forbidden"|"$resolved_forbidden"/*)
            die "results directory must be outside the $label: $results"
            ;;
    esac
}

# Require a user-selected results directory that contains no prior files.
# A nonexistent path or an existing empty directory is accepted; anything
# else is refused so old logs and Not run records cannot mix with this run.
require_fresh_results_dir() {
    local dir=$1 first
    case "$dir" in
        *$'\n'*) die "results directory must not contain a newline" ;;
    esac
    if [ -e "$dir" ] || [ -L "$dir" ]; then
        [ ! -L "$dir" ] || die "results directory must not be a symlink: $dir"
        [ -d "$dir" ] || die "results path exists and is not a directory: $dir"
        first=$(find "$dir" -mindepth 1 -maxdepth 1 -print -quit 2>/dev/null) || die "could not inspect results directory: $dir"
        [ -z "$first" ] || die "results directory is not empty; choose a fresh directory: $dir"
    fi
}

emit_metadata() {
    local file=$1
    shift
    mkdir -p "$(dirname "$file")" || die "could not create metadata directory for $file"
    {
        printf '%s\n' "$@"
        printf 'started_at=%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
    } > "$file"
}
