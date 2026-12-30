#!/usr/bin/env bash
# Author: Silas Zhang (2026)
# shellcheck shell=bash
# NixOS compatibility: /usr/bin/env may not exist in installer environment
if [ -z "$BASH_VERSION" ]; then
    if [ -x /run/current-system/sw/bin/bash ]; then
        exec /run/current-system/sw/bin/bash "$0" "$@"
    elif ls /nix/store/*-bash*/bin/bash 2>/dev/null | head -n 1 | grep -q .; then
        exec "$(ls /nix/store/*-bash*/bin/bash | head -n 1)" "$0" "$@"
    elif [ -x /bin/bash ]; then
        exec /bin/bash "$0" "$@"
    elif [ -x /usr/bin/bash ]; then
        exec /usr/bin/bash "$0" "$@"
    fi
    echo "Error: bash not found" >&2
    exit 1
fi
set -euo pipefail

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info() { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

confirm() {
    if [ "$NON_INTERACTIVE" = "true" ]; then
        return 0
    fi
    read -p "$1 (y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]]
}

usage() {
    echo "Usage: $0 [options] <disk device> <hostname> <username>"
    echo ""
    echo "Options:"
    echo "  -h, --help          Show this help message"
    echo "  -y, --yes           Non-interactive mode, auto-confirm all prompts"
    echo "  -f, --force-reformat Skip the wipe confirmation and zap leftover GPT headers (does NOT skip the post-cleanup re-check)"
    echo "  -e, --crypto        Use LUKS2 encryption (off by default)"
    echo "  -r, --repo-url      Specify config repository URL"
    echo "  -T, --host-type     Specify host type: desktop/laptop/server"
    echo "  -W, --wm            Specify window manager: hyprland/niri"
    echo "  -S, --shell         Specify desktop shell: dms/noctalia"
    echo "  -R, --cache-region  Binary cache tier: cn/global (default cn)"
    echo "                        global = keep only the official cache.nixos.org (abroad / corporate network)"
    echo "  -L, --locale        Target system language: en_US/zh_CN (default en_US)"
    echo "                        zh_CN = Chinese system + Fcitx5 (WowType) Chinese input method"
    echo "                        en_US = English system, no input method"
    echo "                        Does not change this script's own prompt language"
    echo "  -Z, --timezone      Target system time zone, e.g. Europe/Berlin (default: current environment's zone)"
    echo "                        List the valid names with: timedatectl list-timezones"
    echo ""
    echo "Notes:"
    echo "  If -T/-W/-S are omitted, an interactive terminal will prompt for them (Enter = default)."
    echo "  With -y or non-TTY stdin, the defaults desktop/niri/noctalia are used."
    echo ""
    echo "  -y only controls whether prompts are asked; -f only controls the pre-wipe confirmation"
    echo "  and how hard the wipe is. They are independent. Either way the disk is re-checked after"
    echo "  cleanup: any leftover mount / swap / filesystem signature aborts the run and lists the"
    echo "  processes holding the device, instead of failing later inside parted/mkfs."
    echo ""
    echo "Examples:"
    echo "  $0 -y /dev/nvme0n1 my-desktop john"
    echo "  $0 -y -T desktop -W niri -S noctalia /dev/nvme0n1 my-desktop john"
    exit 0
}

# Derive partition name: nvme/mmcblk/loop devices need "p1", sda/vda use "1"
part_name() {
    local disk="$1" index="$2"
    case "$disk" in
        /dev/nvme*|/dev/mmcblk*|/dev/loop*) echo "${disk}p${index}" ;;
        *) echo "${disk}${index}" ;;
    esac
}

# Validate that an explicitly provided value is in the allowed list
# Usage: validate_choice <name> <value> <allowed...>
validate_choice() {
    local name="$1" value="$2"
    shift 2
    local allowed
    for allowed in "$@"; do
        [ "$value" = "$allowed" ] && return 0
    done
    error "$name has an invalid value: $value (allowed: $*)"
}

# Interactive selection: only prompts on an interactive terminal and outside -y mode;
# the chosen value is printed to stdout
# Usage: prompt_choice <prompt> <default> <options...>
prompt_choice() {
    local prompt="$1" default="$2" choice opt i
    shift 2
    local options=("$@")

    # Non-interactive mode or non-TTY stdin: fall back to the default so automation never stalls
    if [ "$NON_INTERACTIVE" = true ] || [ ! -t 0 ]; then
        warn "Not specified, using default: $default" >&2
        echo "$default"
        return 0
    fi

    while true; do
        echo -e "${YELLOW}${prompt}${NC}" >&2
        i=1
        for opt in "${options[@]}"; do
            if [ "$opt" = "$default" ]; then
                echo "  $i) $opt (default)" >&2
            else
                echo "  $i) $opt" >&2
            fi
            i=$((i + 1))
        done
        printf "Select [1-%d, press Enter to use default %s]: " "${#options[@]}" "$default" >&2
        read -r choice || choice=""

        # Empty input: use the default
        if [ -z "$choice" ]; then
            echo "$default"
            return 0
        fi
        # Numeric index
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "${#options[@]}" ]; then
            echo "${options[$((choice - 1))]}"
            return 0
        fi
        # Literal name
        for opt in "${options[@]}"; do
            if [ "$choice" = "$opt" ]; then
                echo "$opt"
                return 0
            fi
        done
        warn "Invalid choice: $choice, please try again" >&2
    done
}

# Defaults
NON_INTERACTIVE=false
FORCE_REFORMAT=false
USE_ENCRYPTION=false
REPO_URL="https://github.com/hl4w/nixfiles.git"
HOST_TYPE=""
WINDOW_MANAGER=""
DESKTOP_SHELL=""
# Binary cache tier; empty = not forwarded, so install.sh uses the default cn
CACHE_REGION=""
# Target system language / time zone; empty = not forwarded (asked after cloning,
# because the prompts for pre-built hosts only make sense once we know whether
# hosts/<name>/configuration.nix already exists).
LOCALE=""
TIMEZONE=""

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            usage
            ;;
        -y|--yes)
            NON_INTERACTIVE=true
            shift
            ;;
        -f|--force-reformat)
            FORCE_REFORMAT=true
            shift
            ;;
        -e|--crypto)
            USE_ENCRYPTION=true
            info "Enabling LUKS2 disk encryption"
            shift
            ;;
        -r|--repo-url)
            [ -n "${2:-}" ] || error "Option $1 requires an argument"
            REPO_URL="$2"
            shift 2
            ;;
        -T|--host-type)
            [ -n "${2:-}" ] || error "Option $1 requires an argument"
            HOST_TYPE="$2"
            shift 2
            ;;
        -W|--wm)
            [ -n "${2:-}" ] || error "Option $1 requires an argument"
            WINDOW_MANAGER="$2"
            shift 2
            ;;
        -S|--shell)
            [ -n "${2:-}" ] || error "Option $1 requires an argument"
            DESKTOP_SHELL="$2"
            shift 2
            ;;
        -R|--cache-region)
            [ -n "${2:-}" ] || error "Option $1 requires a tier argument (cn/global)"
            CACHE_REGION="$2"
            shift 2
            ;;
        -L|--locale)
            [ -n "${2:-}" ] || error "Option $1 requires an argument (en_US/zh_CN)"
            LOCALE="$2"
            shift 2
            ;;
        -Z|--timezone)
            [ -n "${2:-}" ] || error "Option $1 requires a time zone argument (e.g. Europe/Berlin)"
            TIMEZONE="$2"
            shift 2
            ;;
        *)
            # Positional arguments
            break
            ;;
    esac
done

# Check positional arguments
if [ $# -ne 3 ]; then
    echo "Error: missing required arguments" >&2
    echo >&2
    usage
fi

DISK="$1"
TARGET_HOSTNAME="$2"
TARGET_USERNAME="$3"

# Pre-flight checks: root privileges, device exists and is a block device
if [ "$(id -u)" != "0" ]; then
    error "This script must be run as root"
fi

[ -e "$DISK" ] || error "Disk device does not exist: $DISK"
[ -b "$DISK" ] || error "Path is not a block device: $DISK"

# Validate explicitly provided values so invalid ones are not silently forwarded to install.sh
if [ -n "$HOST_TYPE" ]; then
    validate_choice "Host type" "$HOST_TYPE" desktop laptop server
fi
if [ -n "$WINDOW_MANAGER" ]; then
    validate_choice "Window manager" "$WINDOW_MANAGER" hyprland niri
fi
if [ -n "$DESKTOP_SHELL" ]; then
    validate_choice "Desktop shell" "$DESKTOP_SHELL" dms noctalia
fi
if [ -n "$CACHE_REGION" ]; then
    validate_choice "Cache region" "$CACHE_REGION" cn global
fi
if [ -n "$LOCALE" ]; then
    validate_choice "Locale" "$LOCALE" en_US zh_CN
fi
# Time zone names come from the tz database; the full validation runs later
# (host_config_valid_timezone), here we only reject the obviously wrong shape so
# a typo cannot reach the target system's configuration.nix.
if [ -n "$TIMEZONE" ]; then
    case "$TIMEZONE" in
        ''|*' '*) error "Invalid time zone: $TIMEZONE (must not contain spaces)" ;;
    esac
fi

# HOST_TYPE/WINDOW_MANAGER/DESKTOP_SHELL prompts are deferred until the repo is cloned:
# only then can we check whether hosts/$TARGET_HOSTNAME is a prebuilt host (e.g. 'demo').
# Prebuilt hosts skip these prompts entirely.

# Show configuration summary
info "=========================================="
info "      HL4W NixOS Disk Setup Utility"
info "=========================================="
echo
info "Configuration parameters:"
info "  Disk device:      $DISK"
info "  Hostname:         $TARGET_HOSTNAME"
info "  Username:         $TARGET_USERNAME"
info "  Encryption:       $(if [ "$USE_ENCRYPTION" = true ]; then echo "enabled"; else echo "disabled"; fi)"
info "  Repository URL:   $REPO_URL"
if [ -n "$HOST_TYPE" ]; then
    info "  Host type:        $HOST_TYPE"
fi
if [ -n "$WINDOW_MANAGER" ]; then
    info "  Window manager:   $WINDOW_MANAGER"
fi
if [ -n "$DESKTOP_SHELL" ]; then
    info "  Desktop shell:    $DESKTOP_SHELL"
fi
if [ -n "$LOCALE" ]; then
    info "  Target language:  $LOCALE"
fi
if [ -n "$TIMEZONE" ]; then
    info "  Time zone:        $TIMEZONE"
fi
echo

# Wipe confirmation
# -f/--force-reformat means "the disk holds data, wipe it" and skips this confirmation.
# Skipping it does not affect the post-cleanup re-check below, which still runs and
# still aborts on leftovers.
if [ "$FORCE_REFORMAT" = true ]; then
    warn "--force-reformat given: skipping the wipe confirmation and clearing $DISK directly"
elif ! confirm "This operation will erase ALL DATA on $DISK! Continue?"; then
    info "Operation cancelled"
    exit 0
fi

# Unmount any mounted partitions and clean up every LVM / LUKS remnant
# Wrap every step in timeout: stale mounts / disconnected devices can make umount
# hang for 2+ minutes
info "Cleaning existing mounts, LVM and LUKS devices..."
# Print who holds a device / mountpoint, so failures are actionable
report_busy() {
    local what="$1" child child_path mp
    echo >&2
    echo "Busy-resource diagnostics: $what" >&2
    echo "  findmnt -R $what:" >&2
    timeout 5 findmnt -R "$what" 2>&1 | sed 's/^/    /' >&2 || true
    # When $what is not a mountpoint itself (e.g. an LVM volume-group path like /dev/vg),
    # findmnt -R prints nothing, so walk every child device of that node and check each
    if [ -b "$what" ] || [ -d "$what" ]; then
        local any_child=false
        for child in $(timeout 5 lsblk -sno NAME "$what" 2>/dev/null); do
            child_path="/dev/$child"
            [ -b "$child_path" ] || continue
            mp="$(timeout 5 findmnt -no TARGET -S "$child_path" 2>/dev/null)"
            if [ -n "$mp" ]; then
                any_child=true
                echo "    $child_path is mounted at: $mp" >&2
            fi
        done
        if [ "$any_child" = true ]; then
            echo "  ($what has child devices still mounted — see above)" >&2
        fi
    fi
    echo "  fuser -vm $what:" >&2
    timeout 5 fuser -vm "$what" 2>&1 | sed 's/^/    /' >&2 || true
    if command -v lsof >/dev/null 2>&1; then
        echo "  lsof $what:" >&2
        timeout 5 lsof "$what" 2>&1 | sed 's/^/    /' >&2 || true
    else
        echo "  lsof: not installed (the NixOS ISO may not ship it)" >&2
    fi
    echo >&2
}

# Walk the block-device ancestry of $1 (e.g. /dev/vg/root or /dev/mapper/cryptroot)
# to decide whether it sits on top of $2 (the target disk, e.g. /dev/sda).
# Mounts of dm/LVM/LUKS children never show up in a plain `lsblk $DISK` output,
# but their ancestry chain always contains the target disk.
# Usage: is_under_disk /dev/vg/root /dev/sda → returns 0 (yes) or 1 (no)
is_under_disk() {
    local dev="$1" disk="$2" disk_base
    disk_base="$(basename "$disk")"
    timeout 5 lsblk -sno NAME "$dev" 2>/dev/null | grep -Fq "$disk_base"
}

# Unmount $1 and verify the result; abort with diagnostics if still busy
umount_or_die() {
    local target="$1" i rc
    # findmnt -R can hang indefinitely on stale mounts or a wedged kernel — always timeout.
    # On a healthy system findmnt returns non-zero instantly when nothing is mounted,
    # so timeout never fires; when it does fire (rc 124), treat conservatively as "mounted"
    # and let the umount retry loop run rather than silently skipping.
    timeout 5 findmnt -R "$target" >/dev/null 2>&1 || {
        rc=$?
        if [ "$rc" -eq 124 ]; then
            warn "findmnt -R $target timed out (kernel may be wedged); attempting umount anyway"
        else
            return 0   # clean "nothing mounted" case, exit code ≠ 124
        fi
    }
    for i in 1 2 3; do
        timeout 10 umount -R "$target" 2>/dev/null && break
        timeout 5 umount -R -l "$target" 2>/dev/null && break
        sleep 1
    done
    # Same timeout on post-verify
    if timeout 5 findmnt -R "$target" >/dev/null 2>&1; then
        report_busy "$target"
        echo "  How to fix:" >&2
        echo "    1) Exit the processes holding it — a shell whose cwd is under $target counts too" >&2
        echo "    2) Once you are sure nothing is writing: sudo fuser -kvm $target" >&2
        echo "    3) Unmount manually and re-run: sudo umount -R $target" >&2
        error "Cannot unmount $target: still busy (partition table untouched, nothing wiped)"
    fi
}

# Deactivate a volume group; try plain vgchange -an first, then fall back to -an -ff.
# -ff is safe here when an LV is "open" without being mounted — the gate above already
# verified every mountpoint backed by $DISK is gone, so we are not tearing down a
# live filesystem. -ff only forces past "open device" refcounts.
deactivate_vg_or_die() {
    local vg="$1" lv
    if timeout 15 vgchange -an "$vg"; then
        return 0
    fi
    # Plain deactivate failed — print diagnostics before forcing
    echo >&2
    echo "vgchange -an $vg failed, diagnostics before trying forced deactivation (-ff):" >&2
    echo "  Current VG state:" >&2
    timeout 5 vgs -o vg_name,vg_attr,lv_name,lv_attr 2>&1 | sed 's/^/    /' >&2 || true
    echo "  Per-LV mountpoint / open state:" >&2
    for lv in /dev/"$vg"/* /dev/mapper/"$vg"-*; do
        [ -b "$lv" ] || continue
        if timeout 5 findmnt -S "$lv" >/dev/null 2>&1; then
            echo "    $lv is still mounted at: $(timeout 5 findmnt -no TARGET -S "$lv" 2>/dev/null)" >&2
        else
            echo "    $lv has no mountpoint, but LV attr carries 'o' = held open by a process" >&2
        fi
    done
    # Forced deactivation: vgchange -an -ff works on LVs that are open but unmounted.
    # The gate above already confirmed every mountpoint backed by $DISK is gone,
    # so this cannot tear down a live filesystem.
    warn "Plain deactivation failed, attempting forced vgchange -an -ff"
    if timeout 15 vgchange -an -ff "$vg"; then
        info "Forced deactivation of $vg succeeded"
        return 0
    fi
    # Even -ff failed — give up
    report_busy "/dev/$vg"
    echo >&2
    echo "  Manual recovery (run from another tty or the Live ISO shell):" >&2
    echo "    sudo umount -R /dev/$vg/*              # unmount every LV first" >&2
    echo "    sudo vgchange -an $vg                  # try plain deactivation again" >&2
    echo "    sudo vgchange -an -ff $vg              # then forced" >&2
    if ! command -v fuser >/dev/null 2>&1; then
        echo "    psmisc (fuser) is not installed on this ISO: sudo nix-env -iA nixos.psmisc" >&2
    fi
    error "vgchange -an and -an -ff both failed for $vg"
}

# ── Step 1: precisely close swap belonging to the target disk ───────
# swapoff -a would close ALL swap on the system (including other disks'),
# so target only swap whose ancestry chain reaches our $DISK first
if command -v swapon >/dev/null 2>&1; then
    local_swaps_to_close=""
    for swdev in $(timeout 5 swapon --show=NAME --noheadings 2>/dev/null); do
        if is_under_disk "$swdev" "$DISK"; then
            local_swaps_to_close="$local_swaps_to_close $swdev"
        fi
    done
    for swdev in $local_swaps_to_close; do
        info "Closing associated swap: $swdev"
        timeout 10 swapoff "$swdev" 2>/dev/null || warn "swapoff $swdev failed (it may already be offline)"
    done
fi
# Best-effort fallback: close every swap we can (|| true is intentional)
timeout 10 swapoff -a 2>/dev/null || true

# ── Step 2: unmount everything backed by the target disk ──────────────
# A plain `lsblk $DISK` only lists direct partitions: mounts of dm children
# (LVM LVs, LUKS containers) never appear there. So instead walk every
# mountpoint on the system and filter by ancestry chain.
# Covers an LVM LV mounted at /mnt, a LUKS container mounted at /mnt and a
# direct partition mounted at /mnt — every scenario.
# Start with an explicit safeguard for /mnt (the default mountpoint left
# behind by an interrupted install).
umount_or_die /mnt

if command -v findmnt >/dev/null 2>&1; then
    # findmnt -lno TARGET: -l forces list mode (no tree prefixes like ├─└─),
    # -n omits the header. Without -l the NixOS ISO was returning dirty strings
    # like "├─/dev" that then fail findmnt -no SOURCE <mp> lookups.
    for mp in $(timeout 5 findmnt -lno TARGET 2>/dev/null | sort -u); do
        [ -z "$mp" ] && continue
        # Skip virtual mounts (cgroup, tmpfs ...) — their source is not /dev/xxx
        src_dev="$(timeout 5 findmnt -no SOURCE "$mp" 2>/dev/null)"
        [ -z "$src_dev" ] && continue
        [[ "$src_dev" != /dev/* ]] && continue
        if is_under_disk "$src_dev" "$DISK"; then
            info "Unmounting associated mountpoint: $mp (source: $src_dev)"
            umount_or_die "$mp"
        fi
    done
fi

# ── Step 3: gate — verify nothing left before we allow wiping ─────────
# The previous gate used `lsblk -nlo MOUNTPOINT "$DISK"` — same blind spot:
# it only sees mounts of direct partitions, completely missing dm children.
# Fix: walk all mountpoints + all swap entries, filter by ancestry.
local_residual=false
if command -v findmnt >/dev/null 2>&1; then
    for mp in $(timeout 5 findmnt -lno TARGET 2>/dev/null | sort -u); do
        [ -z "$mp" ] && continue
        src_dev="$(timeout 5 findmnt -no SOURCE "$mp" 2>/dev/null)"
        [ -z "$src_dev" ] && continue
        [[ "$src_dev" != /dev/* ]] && continue
        if is_under_disk "$src_dev" "$DISK"; then
            local_residual=true
            echo >&2
            echo "Gate: associated mount still present: $mp (source: $src_dev)" >&2
            report_busy "$mp"
        fi
    done
fi
if command -v swapon >/dev/null 2>&1; then
    for swdev in $(timeout 5 swapon --show=NAME --noheadings 2>/dev/null); do
        if is_under_disk "$swdev" "$DISK"; then
            local_residual=true
            echo >&2
            echo "Gate: associated swap still active: $swdev" >&2
            timeout 5 swapon --show=NAME,UUID 2>&1 | sed 's/^/    /' >&2
        fi
    done
fi
if [ "$local_residual" = true ]; then
    error "$DISK still has mounted filesystems or active swap (partition table untouched, nothing wiped)"
fi

# ── Step 4: deactivate every LVM volume group; fail fast, no downgrade
if command -v vgchange >/dev/null 2>&1; then
    for stale_vg in $(timeout 10 vgs --noheadings -o vg_name 2>/dev/null | awk '{print $1}'); do
        deactivate_vg_or_die "$stale_vg"
    done
fi
# ── Step 5: close every LUKS mapping (whatever they're named)
if command -v cryptsetup >/dev/null 2>&1; then
    for mapping in $(ls /dev/mapper 2>/dev/null | grep -v '^control$'); do
        timeout 3 cryptsetup luksClose "$mapping" 2>/dev/null || true
    done
fi

# Wipe the old partition table and filesystem signatures
# Order matters: dd first (zeroes the GPT header before udev re-reads it), then
# partx to force the kernel to drop old partition nodes, then wipefs for
# filesystem signatures
info "Wiping old partition table and filesystem signatures..."
# 1. dd first — wipe GPT header (1 MiB covers protective MBR + GPT header + start of GPT array)
timeout 5 dd if=/dev/zero of="$DISK" bs=1M count=1 status=none conv=notrunc 2>/dev/null || true
# 2. Force kernel to drop old partition nodes (partx is more thorough than blockdev)
timeout 3 partx -d "$DISK" 2>/dev/null || true
timeout 3 blockdev --rereadpt "$DISK" 2>/dev/null || true
# 3. Then wipefs for all filesystem signatures (ext4/vfat/LVM2_member/LUKS...)
timeout 10 wipefs -af "$DISK" 2>/dev/null || true
# 4. Wipe each partition and drop leftover LVM / LUKS metadata
#    wipefs -a "$DISK" only touches the whole disk (the partition table) and does
#    NOT recurse into partitions. An interrupted install leaves LVM2_member on
#    /dev/sda2 (volume group "vg"), and pvcreate then refuses with:
#    "Can't initialize physical volume ... without -ff".
#    So each partition is cleaned here and failures are reported, never swallowed
#    with || true.
#    This is independent of -f/--force-reformat: -f only skips the confirmation
#    prompt and enables stronger wiping (sgdisk --zap-all).
if command -v pvs >/dev/null 2>&1; then
    for pv in $(timeout 10 pvs --noheadings -o pv_name 2>/dev/null | awk -v d="$DISK" 'index($1, d) == 1 {print $1}'); do
        stale_vg="$(timeout 10 pvs --noheadings -o vg_name "$pv" 2>/dev/null | awk '{print $1}')"
        if [ -n "$stale_vg" ] && timeout 10 vgs --noheadings -o vg_name 2>/dev/null | awk '{print $1}' | grep -Fxq "$stale_vg"; then
            warn "Partition $pv still belongs to volume group $stale_vg — deactivating and removing"
            timeout 10 vgchange -an "$stale_vg" || error "Cannot deactivate leftover volume group $stale_vg (unmount its logical volumes, then re-run)"
            timeout 10 vgremove -f "$stale_vg" || error "Cannot remove leftover volume group $stale_vg: a logical volume may still be in use (see lsof /dev/$stale_vg/*)"
        fi
        timeout 10 pvremove -ff -y "$pv" || error "Cannot drop LVM metadata on $pv (inspect with pvs)"
        info "Dropped LVM metadata on $pv"
    done
fi

# wipefs each partition (covers leftover LUKS headers / stale filesystems)
for part in $(timeout 5 lsblk -nlo NAME,TYPE "$DISK" 2>/dev/null | awk '$2 == "part" {print $1}'); do
    if ! timeout 10 wipefs -a "/dev/$part" >/dev/null 2>&1; then
        warn "/dev/$part has a signature that could not be wiped; the re-check below will stop the run"
    fi
done
# 5. With --force-reformat, also zap the backup GPT header: a backup header left by an
#    interrupted install makes the following mklabel/mkpart report
#    "unable to inform the kernel" or fail outright.
if [ "$FORCE_REFORMAT" = true ] && command -v sgdisk >/dev/null 2>&1; then
    info "Force-clearing leftover GPT (including backup header)..."
    timeout 10 sgdisk --zap-all "$DISK" >/dev/null 2>&1 || true
fi
sync

# =============================================
# Post-cleanup re-check (must run before partitioning)
# Every cleanup command above is best-effort (|| true): if a mount, an active
# swap or a filesystem signature is left on the disk, the run only fails later
# inside parted/mkfs with "device or resource busy" — by then the disk is
# half-wiped and the user cannot tell what state it is in. Hence the explicit
# check here, which aborts and names the holders.
# -f does NOT skip this step; it only affects the pre-wipe confirmation and
# wipe strength.
# =============================================
verify_disk_clean() {
    local problems=() mps sw sig

    # 1. No mount point on the disk or any of its partitions
    mps="$(timeout 5 lsblk -no MOUNTPOINT "$DISK" 2>/dev/null | grep -v '^[[:space:]]*$' || true)"
    if [ -n "$mps" ]; then
        problems+=("partition(s) still mounted: $(echo "$mps" | tr '\n' ' ')")
    fi

    # 2. No active swap on the disk
    sw="$(timeout 5 swapon --show=NAME --noheadings 2>/dev/null | grep -F "$DISK" || true)"
    if [ -n "$sw" ]; then
        problems+=("active swap remains: $(echo "$sw" | tr '\n' ' ')")
    fi

    # 3. No leftover filesystem / partition-table signatures (wipefs -n = probe only)
    #    Partitions must be probed too: a whole-disk wipefs cannot see LVM2_member / LUKS
    sig="$( { timeout 10 wipefs -n "$DISK" 2>/dev/null
              for p in $(timeout 5 lsblk -nlo NAME,TYPE "$DISK" 2>/dev/null | awk '$2 == "part" {print $1}'); do
                  timeout 10 wipefs -n "/dev/$p" 2>/dev/null
              done; } | grep -E '^/dev/' || true)"
    if [ -n "$sig" ]; then
        problems+=("filesystem/partition-table signature(s) still present:"$'\n'"$(echo "$sig" | sed 's/^/      /')")
    fi

    if [ ${#problems[@]} -gt 0 ]; then
        echo >&2
        echo -e "${RED}[ERROR]${NC} Disk cleanup incomplete, aborting (no partitioning has been done yet):" >&2
        local p
        for p in "${problems[@]}"; do
            echo "  - $p" >&2
        done
        echo >&2
        echo "Possible holders:" >&2
        timeout 5 fuser -vm "$DISK" 2>&1 | sed 's/^/  /' >&2 || true
        echo >&2
        echo "How to fix:" >&2
        echo "  1) Close whatever holds the disk (a shell or file manager with cwd under /mnt also blocks umount)" >&2
        echo "  2) Clean manually and re-run: sudo umount -R /mnt; sudo swapoff -a; sudo vgchange -an; sudo wipefs -af $DISK" >&2
        echo "  3) If LVM metadata remains inside a partition: sudo vgremove -f <vg>; sudo pvremove -ff -y <partition>" >&2
        echo "  4) If nothing on the disk needs to be kept, add -f to let the script wipe harder" >&2
        error "Re-check failed for $DISK"
    fi
    info "Re-check passed: no mounts, no swap and no leftover signatures on $DISK"
}

verify_disk_clean

# =============================================
# Create GPT partition table — parted + forced kernel refresh
#
# parted may print "unable to inform the kernel of the change, probably
# because it/they are in use" after mklabel/mkpart, but this is a warning only:
# parted already wrote the GPT to disk; the kernel merely rejected the ioctl.
# The real problem is that the kernel keeps the stale partition table cached,
# so subsequent steps cannot find /dev/sda1.
#
# Solution: after parted runs (warning or not), force the kernel to drop the old
# partition nodes and re-read the on-disk GPT in this order:
#   1. partprobe                try the normal path first
#   2. partx -d                 remove /sys/block/xxx/xxxY (all partition numbers)
#                               and delete each partition node as a supplement
#   3. partprobe + blockdev --rereadpt  make the kernel re-read the GPT
#   4. udevadm settle           wait for udev to create the device nodes
#
# EFI partition size scales with disk capacity:
#   ≥ 10 GiB → 512 MiB | 2-10 GiB → 256 MiB | 512 MiB-2 GiB → 128 MiB | < 512 MiB → 32 MiB
# =============================================

# Detect disk size and compute EFI partition size
DISK_SIZE_BYTES="$(blockdev --getsize64 "$DISK")"
DISK_SIZE_MIB=$(( DISK_SIZE_BYTES / 1024 / 1024 ))
if [ "$DISK_SIZE_MIB" -ge 10240 ]; then        # ≥ 10 GiB
    EFI_SIZE_MIB=512
elif [ "$DISK_SIZE_MIB" -ge 2048 ]; then       # 2-10 GiB
    EFI_SIZE_MIB=256
elif [ "$DISK_SIZE_MIB" -ge 512 ]; then        # 512 MiB-2 GiB
    EFI_SIZE_MIB=128
else                                           # < 512 MiB
    EFI_SIZE_MIB=32
fi
info "Disk: ${DISK_SIZE_MIB} MiB → EFI: ${EFI_SIZE_MIB} MiB"

# parted with explicit "unit MiB" — avoids locale-dependent parsing of 1MiB/512MiB strings
info "Creating GPT partition table..."
parted -s "$DISK" -- unit MiB mklabel gpt

info "Creating EFI partition (${EFI_SIZE_MIB} MiB)..."
parted -s "$DISK" -- unit MiB mkpart ESP fat32 1MiB "${EFI_SIZE_MIB}MiB"
parted -s "$DISK" -- set 1 esp on

info "Creating data partition..."
parted -s "$DISK" -- unit MiB mkpart primary "${EFI_SIZE_MIB}MiB" 100%

# parted may warn that the kernel refused the change, which is fine: the GPT is
# already on disk. Now force the kernel to catch up:
info "Forcing kernel partition-table refresh..."

# First try: partprobe (may work if kernel state is clean enough now)
partprobe "$DISK" 2>/dev/null || true

# Brute force: remove EVERY old partition node that the kernel knows about,
# forcing it to re-read the GPT from disk
SYSFS_BLOCK="/sys/block/$(basename "$DISK")"
partx -d "$DISK" 2>/dev/null || true
for p in "$SYSFS_BLOCK"/$(basename "$DISK")*; do
    [ -d "$p" ] || continue
    pnum="${p##*}"                      # sda1 → 1
    # per-partition partx (most compatible)
    partx -d -p "$pnum" "$DISK" 2>/dev/null || true
    # sysfs per-partition node (echo 0 → kernel ignores this partition)
    # group command: 2>/dev/null also swallows redirect failures themselves,
    # so QEMU live ISO / newer kernels that reject sysfs writes as root
    # don't emit "Permission denied"
    { [ -w "$p/partition" ] && echo 0 > "$p/partition"; } 2>/dev/null || true
done

# Now ask kernel nicely to read the new on-disk GPT
partprobe "$DISK" 2>/dev/null || true
blockdev --rereadpt "$DISK" 2>/dev/null || true
udevadm settle 2>/dev/null || true

# Safety margin for udev to create nodes
sleep 2

# Device node resolution
EFI_PART="$(part_name "$DISK" 1)"
DATA_PART="$(part_name "$DISK" 2)"
# fallback: if part_name helper unavailable, concatenate directly
if [ -z "$EFI_PART" ]; then
    EFI_PART="${DISK}1"
    DATA_PART="${DISK}2"
fi

# Wait for device nodes to appear (udev can lag)
for i in 1 2 3 4 5; do
    if [ -b "$EFI_PART" ] && [ -b "$DATA_PART" ]; then
        break
    fi
    info "Waiting for partition device nodes... ($i/5)"
    sleep 1
done

info "EFI partition:  $EFI_PART"
info "Data partition: $DATA_PART"

[ -b "$EFI_PART" ] || error "EFI partition device did not appear: $EFI_PART"
[ -b "$DATA_PART" ] || error "Data partition device did not appear: $DATA_PART"

# Format EFI partition
info "Formatting EFI partition..."
mkfs.fat -F 32 -n BOOT "$EFI_PART"

# Interactive encryption prompt (only when NOT in -y mode and -e/--crypto not already set)
if [ "$NON_INTERACTIVE" = false ] && [ "$USE_ENCRYPTION" = false ]; then
    echo
    warn "==========================================================="
    warn "  Enable LUKS2 encryption for the data partition?"
    warn "  You will need to enter a password at boot to unlock it."
    warn "  Recommendation: laptop / portable device → encrypt;"
    warn "                  VM / server → optional."
    warn "==========================================================="
    echo
    if confirm "Enable disk encryption?"; then
        USE_ENCRYPTION=true
        info "Encryption enabled"
    else
        info "Skipping encryption (disk will store data in plaintext)"
    fi
    echo
fi

if [ "$USE_ENCRYPTION" = true ]; then
    # Ask for the passphrase twice to avoid an unbootable system
    read -rsp "Enter encryption password: " CRYPT_PASSWORD
    echo
    read -rsp "Confirm encryption password: " CRYPT_PASSWORD_CONFIRM
    echo

    if [ "$CRYPT_PASSWORD" != "$CRYPT_PASSWORD_CONFIRM" ]; then
        error "Passwords do not match"
    fi
    [ -n "$CRYPT_PASSWORD" ] || error "Encryption password must not be empty"

    info "Creating encrypted partition..."
    # Idempotent: an interrupted run may have left a LUKS2 header on $DATA_PART
    if cryptsetup isLuks "$DATA_PART" 2>/dev/null; then
        warn "$DATA_PART already holds a LUKS container — wiping it before re-encrypting"
    fi
    timeout 10 wipefs -a "$DATA_PART" || error "Cannot wipe leftover signatures on $DATA_PART"
    printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksFormat -q --type=luks2 --key-file=- "$DATA_PART" \
        || error "luksFormat failed: $DATA_PART"
    printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksOpen --key-file=- "$DATA_PART" cryptroot \
        || error "luksOpen failed: $DATA_PART"
    unset CRYPT_PASSWORD CRYPT_PASSWORD_CONFIRM

    PV_DEV="/dev/mapper/cryptroot"
else
    info "Unencrypted mode: creating an LVM physical volume on the data partition"
    PV_DEV="$DATA_PART"
fi

# Both modes use LVM: / and swap are logical volumes; /home lives under / with no separate partition
info "Creating LVM physical volume and volume group..."
# Idempotent pre-clean: an interrupted run leaves PV metadata / volume group "vg"
# on $PV_DEV, and pvcreate then refuses (Can't initialize physical volume ... without -ff).
# Unrelated to -f/--force-reformat: -f only skips confirmation and enables sgdisk --zap-all.
if command -v pvs >/dev/null 2>&1; then
    # pvs --noheadings outputs leading spaces; awk '{print $1}' trims safely
    if timeout 10 pvs --noheadings -o pv_name 2>/dev/null | awk '{print $1}' | grep -Fxq "$PV_DEV"; then
        warn "$PV_DEV still holds LVM physical volume metadata — dropping it first"
        stale_vg="$(timeout 10 pvs --noheadings -o vg_name "$PV_DEV" 2>/dev/null | awk '{print $1}')"
        if [ -n "$stale_vg" ] && timeout 10 vgs --noheadings -o vg_name 2>/dev/null | awk '{print $1}' | grep -Fxq "$stale_vg"; then
            timeout 10 vgchange -an "$stale_vg" || error "Cannot deactivate volume group $stale_vg (unmount its logical volumes, then re-run)"
            timeout 10 vgremove -f "$stale_vg" || error "Cannot remove leftover volume group $stale_vg: a logical volume may still be in use"
        fi
        timeout 10 pvremove -ff -y "$PV_DEV" || error "Cannot drop LVM metadata on $PV_DEV (inspect with pvs)"
    fi
fi

pvcreate -y "$PV_DEV" || error "pvcreate failed: $PV_DEV (if it mentions 'without -ff', a volume group is still attached)"
vgcreate vg "$PV_DEV" || error "vgcreate failed: $PV_DEV"

# Swap size scales with the disk: 10% of capacity, clamped to 2GiB-16GiB
PV_SIZE_BYTES="$(blockdev --getsize64 "$PV_DEV")"
SWAP_MB=$(( PV_SIZE_BYTES / 1024 / 1024 / 10 ))
if [ "$SWAP_MB" -gt 16384 ]; then
    SWAP_MB=16384
fi
if [ "$SWAP_MB" -lt 2048 ]; then
    SWAP_MB=2048
fi

info "Creating logical volumes (swap ${SWAP_MB}MiB / root fills the remainder)..."
lvcreate -y -L "${SWAP_MB}M" vg -n swap
lvcreate -y -l 100%FREE vg -n root

ROOT_DEV="/dev/vg/root"
SWAP_DEV="/dev/vg/swap"

for dev in "$ROOT_DEV" "$SWAP_DEV"; do
    [ -b "$dev" ] || error "Logical volume did not appear: $dev"
done

# Format filesystems (each device formatted exactly once)
info "Formatting filesystems..."
mkfs.ext4 -F -L nixos "$ROOT_DEV"
mkswap -L swap "$SWAP_DEV"

# Mount partitions
info "Mounting partitions..."
mount "$ROOT_DEV" /mnt
mkdir -p /mnt/boot
mount "$EFI_PART" /mnt/boot

# Swap lives on the LVM logical volume
swapon "$SWAP_DEV"

success "Partition and mount complete!"

# =============================================
# Inject Nix daemon config into the Live ISO — see right after "Clone config repository"
# ---------------------------------------------
# The Live ISO ships with a bare /etc/nix/nix.conf that only enables
# cache.nixos.org. nixos-install inherits the running daemon's config, so the
# substituters / trusted-public-keys / experimental-features must be written
# BEFORE any packages are pulled.
#
# That logic now lives in scripts/lib/nix-cache.sh (one of the two places the
# mirror list is allowed to exist — the other is lib/cache.nix) and is sourced
# after cloning below. The only step affected by the move is the
# `nix-env -iA nixos.git` right after this comment (the Live ISO usually ships
# git already; if it does not, one package comes from the ISO's default cache).
# =============================================

# Install git (the installer media usually ships it already)
if ! command -v git &> /dev/null; then
    info "Installing git..."
    nix-env -iA nixos.git -q
fi

# Clone config repository
info "Cloning config repository..."
mkdir -p /mnt/etc/nixos
cd /mnt/etc/nixos
if [ -d .git ]; then
    info "Existing repository detected, running git pull..."
    git pull --ff-only
else
    # --depth 1: fetch only the latest commit; install needs no history and this
    # speeds up cloning noticeably on slow networks
    git clone --depth 1 "$REPO_URL" .
fi

# =============================================
# Write the Live ISO's Nix cache config
# ---------------------------------------------
# The list and the writer live in scripts/lib/nix-cache.sh (the only shell-side
# copy), so this has to run after cloning — the file does not exist before that.
# The installed system's /mnt/etc/nixos config is taken over by nix.settings in
# modules/system/default.nix on the first nixos-rebuild; nothing is written to
# /mnt here.
#
# Guard: when the cloned repo is older than this script (no
# scripts/lib/nix-cache.sh), a bare `source` would abort under set -e — and by
# then the disk is already partitioned. Fall back to the list embedded below and
# warn: slower, but the install completes. It is the only degraded copy in the
# repo, so its keys and substitutersCN must stay byte-identical to lib/cache.nix —
# a single wrong character breaks signature verification.
# =============================================
# shellcheck source=scripts/lib/nix-cache.sh
if [ -f scripts/lib/nix-cache.sh ]; then
    source scripts/lib/nix-cache.sh
    nix_cache_write_live_conf
else
    warn "scripts/lib/nix-cache.sh not found — repo is probably older than this script; using the built-in static mirror list"
    warn "  The canonical list lives in lib/cache.nix / scripts/lib/nix-cache.sh; use -r to point at a revision that has them"
    mkdir -p /etc/nix 2>/dev/null || true
    rm -f /etc/nix/nix.conf 2>/dev/null || true
    if ! cat > /etc/nix/nix.conf << 'NIXEOF'
# --- nixfiles built-in fallback cache config (scripts/lib/nix-cache.sh missing) ---
substituters = https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
experimental-features = nix-command flakes
NIXEOF
    then
        warn "Failed to write /etc/nix/nix.conf; continuing with the ISO's default substituters"
    fi
    if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet nix-daemon 2>/dev/null; then
        systemctl restart nix-daemon 2>/dev/null || true
    fi
fi

# =============================================
# Shared pickers for the target system language / time zone
#
# The time-zone chooser lives in scripts/lib/host-config*.sh, which install.sh
# also sources — one implementation per language instead of four. This has to
# come after cloning (the file does not exist before that).
#
# Guard: a repo older than this script has no such file. Fall back to a plain
# "type a zone name" prompt instead of dying under set -e (same reasoning as the
# nix-cache fallback above).
# =============================================
HOST_CONFIG_LIB="scripts/lib/host-config.sh"
if [ -f "$HOST_CONFIG_LIB" ]; then
    # shellcheck source=scripts/lib/host-config.sh
    source "$HOST_CONFIG_LIB"
else
    warn "scripts/lib/host-config.sh not found — repo is probably older than this script"
    warn "  Falling back to a plain time zone prompt (no keyword search, no tzdb validation)"
    host_config_detect_env_timezone() {
        local tz="${TZ:-}"
        [ -n "$tz" ] || tz="UTC"
        printf '%s\n' "$tz"
    }
    host_config_valid_timezone() {
        # No `grep -q`: under `set -o pipefail` an early exit SIGPIPEs printf.
        printf '%s\n' "$1" | grep -E '^[A-Za-z][A-Za-z0-9_+-]*(/[A-Za-z0-9_+-]+)+$' >/dev/null
    }
    host_config_prompt_timezone() {
        local default tz
        default="$(host_config_detect_env_timezone)"
        if [ ! -t 0 ]; then
            printf '%s\n' "$default"
            return 0
        fi
        printf "Time zone, e.g. Europe/Berlin (empty = %s): " "$default" >&2
        read -r tz || tz=""
        [ -n "$tz" ] || tz="$default"
        printf '%s\n' "$tz"
    }
fi

# =============================================
# Pre-built host detection — skip HOST_TYPE / WM / SHELL prompts
# Only after cloning can we check whether hosts/$TARGET_HOSTNAME exists
# Pre-built hosts (e.g. 'demo') already ship desktop.windowManager/shell in the repo,
# so setup-disk.sh does not need to pass them — install.sh will also skip config generation
# If the user explicitly provided -T/-W/-S on the CLI, those values are still forwarded
# A host left behind by an interrupted install carries .install-incomplete: its
# config may be half generated, so ask the questions instead of inheriting it.
# =============================================
SKIP_PRESET_HOST_PROMPTS="false"
if [ -f "hosts/${TARGET_HOSTNAME}/configuration.nix" ] \
    && [ ! -f "hosts/${TARGET_HOSTNAME}/.install-incomplete" ]; then
    if [ -z "$HOST_TYPE" ] && [ -z "$WINDOW_MANAGER" ] && [ -z "$DESKTOP_SHELL" ]; then
        SKIP_PRESET_HOST_PROMPTS="true"
        info "Repository pre-built host detected at hosts/${TARGET_HOSTNAME} — skipping host type / window manager / shell prompts"
    fi
fi

if [ "$SKIP_PRESET_HOST_PROMPTS" != "true" ]; then
    # Not a pre-built host: need interactive prompts (or recommended defaults on -y / non-TTY)
    if [ -z "$HOST_TYPE" ]; then
        HOST_TYPE="$(prompt_choice "Select host type" desktop desktop laptop server)"
    fi
    if [ "$HOST_TYPE" != "server" ]; then
        if [ -z "$WINDOW_MANAGER" ]; then
            WINDOW_MANAGER="$(prompt_choice "Select window manager" niri niri hyprland)"
        fi
        if [ -z "$DESKTOP_SHELL" ]; then
            DESKTOP_SHELL="$(prompt_choice "Select desktop shell" noctalia noctalia dms)"
        fi
    fi
fi

# =============================================
# Target system language / time zone
#
# Asks here rather than in install.sh because install.sh is always called with
# -y in this flow (non-interactive by definition), so it would never prompt and
# every freshly installed system would silently be en_US/UTC.
#
# Pre-built hosts (config exists, will not be rewritten) skip the questions: the
# time zone stays unset (install.sh then warns with the exact line to add) and
# the language is read back from the config the host ships.
# =============================================
if [ "$SKIP_PRESET_HOST_PROMPTS" != "true" ]; then
    if [ -z "$LOCALE" ]; then
        LOCALE="$(prompt_choice "Select the target system language (does not change this script's prompts)" en_US en_US zh_CN)"
    fi
    if [ "$LOCALE" = "zh_CN" ]; then
        info "zh_CN: the installed system uses Chinese, with the Fcitx5 (WowType) Chinese input method"
    else
        info "en_US: the installed system uses English, with no input method"
    fi
    if [ -z "$TIMEZONE" ]; then
        # -y must stay non-interactive even when stdin happens to be a terminal:
        # the picker only guards on -t 0, so decide here.
        if [ "$NON_INTERACTIVE" = "true" ]; then
            TIMEZONE="$(host_config_detect_env_timezone)"
            info "Time zone not specified, using this environment's zone: $TIMEZONE"
        else
            TIMEZONE="$(host_config_prompt_timezone)"
        fi
    fi
else
    # Pre-built host: no prompt, so inherit the language from its shipped config
    # (an explicit -L still wins, exactly like the interactive path). Without this
    # LOCALE stays empty and the zh_CN-only wowtype hint further down would be
    # skipped on a pre-built zh_CN host. A missing file, a missing line and an
    # unrecognised value all return 1 -> LOCALE stays empty, i.e. exactly the old
    # behaviour (only install.sh learns the locale, from the same file).
    if [ -z "$LOCALE" ] && command -v host_config_detect_locale >/dev/null 2>&1; then
        LOCALE="$(host_config_detect_locale "hosts/${TARGET_HOSTNAME}/configuration.nix" || true)"
        # The summary above runs before cloning, so the shipped config — and with
        # it the language — does not exist yet and that summary omitted its Target
        # language line. Print the same line here, in the same format.
        if [ -n "$LOCALE" ]; then
            info "  Target language:  $LOCALE"
        fi
    fi
fi

if [ -n "$LOCALE" ]; then
    validate_choice "Locale" "$LOCALE" en_US zh_CN
fi
if [ -n "$TIMEZONE" ] && ! host_config_valid_timezone "$TIMEZONE"; then
    error "Invalid time zone: $TIMEZONE (list the valid names with: timedatectl list-timezones)"
fi

# =============================================
# User login password: independent of the disk encryption password
# Priority: env var INITIAL_PASSWORD > preset password (hosts/$HOSTNAME/configuration.nix) > interactive prompt
# Pre-built hosts like 'demo' ship with password = "demo" in the repo, no interactive input needed
# =============================================

# Detect whether the target host configuration.nix has a preset password (non-null, non-empty)
# Contract: found → echo the value and return 0; not found (no file / no password line /
# password=null) → echo nothing and return 1. Callers must rely on the status only: a new
# host has no config file yet, and mistaking that for "preset password found" skips the
# password prompt and ends up writing password = null.
detect_preset_password() {
    local cfg="hosts/${TARGET_HOSTNAME}/configuration.nix"
    [ -f "$cfg" ] || return 1
    local line
    line=$(grep -E '^[[:space:]]*password[[:space:]]*=' "$cfg" | head -1) || true
    [ -n "$line" ] || return 1
    local pwd
    pwd=$(printf '%s\n' "$line" | sed -n 's/.*password[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p')
    [ -n "$pwd" ] || return 1
    printf '%s\n' "$pwd"
}

PRESET_PASSWORD=""
if [ -n "${INITIAL_PASSWORD:-}" ]; then
    info "Using INITIAL_PASSWORD from environment"
elif PRESET_PASSWORD=$(detect_preset_password); then
    info "Preset password found in hosts/${TARGET_HOSTNAME}/configuration.nix, skipping interactive prompt"
    INITIAL_PASSWORD="$PRESET_PASSWORD"
elif [ -t 0 ]; then
    echo
    info "Set the user login password (required, for SDDM/tty login)"
    while true; do
        read -rsp "Initial login password: " INITIAL_PASSWORD
        echo
        if [ -n "$INITIAL_PASSWORD" ]; then
            read -rsp "Confirm password: " INITIAL_PASSWORD_CONFIRM
            echo
            if [ "$INITIAL_PASSWORD" = "$INITIAL_PASSWORD_CONFIRM" ]; then
                break
            fi
            warn "Passwords do not match, please retry"
            INITIAL_PASSWORD=""
        else
            warn "Password cannot be empty"
        fi
    done
else
    error "INITIAL_PASSWORD env var must be set in non-interactive mode (fresh install does not allow empty password)"
fi

# Run install script (array arguments, no eval injection risk)
info "Running install script..."
if [ -n "${WOWTYPE_SRC:-}" ]; then
    info "WOWTYPE_SRC is set: overriding the wowtype input with local sources ($WOWTYPE_SRC)"
elif [ "$LOCALE" = "zh_CN" ]; then
    # WowType only has a purpose on the zh_CN path (fcitx5 input method), so the
    # hint is noise for en_US and is skipped there.
    info "The wowtype input will be fetched from github; on weak networks / intranets use WOWTYPE_SRC=/path"
fi
# The English entry point must call the English installer: pointing it at
# install.sh here used to yield Chinese prompts
chmod +x scripts/install.sh

INSTALL_ARGS=(-y -H "$TARGET_HOSTNAME" -U "$TARGET_USERNAME")
if [ -n "$HOST_TYPE" ]; then
    INSTALL_ARGS+=(-T "$HOST_TYPE")
fi
if [ -n "$WINDOW_MANAGER" ]; then
    INSTALL_ARGS+=(-W "$WINDOW_MANAGER")
fi
if [ -n "$DESKTOP_SHELL" ]; then
    INSTALL_ARGS+=(-S "$DESKTOP_SHELL")
fi
# Cache tier — forwarded only when explicitly given; empty lets install.sh default to cn
if [ -n "$CACHE_REGION" ]; then
    INSTALL_ARGS+=(-R "$CACHE_REGION")
fi
# Target system language / time zone — asked above (or given via -L/-Z).
# Empty only for pre-built hosts, where install.sh warns with the lines to add.
if [ -n "$LOCALE" ]; then
    INSTALL_ARGS+=(-L "$LOCALE")
fi
if [ -n "$TIMEZONE" ]; then
    INSTALL_ARGS+=(-Z "$TIMEZONE")
fi
# User login password — passed via -Q from interactive prompt or env var
if [ -n "$INITIAL_PASSWORD" ]; then
    INSTALL_ARGS+=(-Q "$INITIAL_PASSWORD")
fi

NIXFILES_QUIET_HINTS=true ./scripts/install.sh "${INSTALL_ARGS[@]}"

# install.sh already drops this marker at its own end; repeating it here keeps the
# disk flow correct even if that step is ever skipped (nixos-install itself runs
# afterwards, outside both scripts, so a stale marker would make the next run
# regenerate this host's config for no reason).
rm -f "hosts/$TARGET_HOSTNAME/.install-incomplete"

success "Installation configuration complete!"
info "=========================================="
info "Repository location: /mnt/etc/nixos (auto-cloned and host-config generated by the script)"
info "=========================================="
info "Next steps (run from /mnt/etc/nixos):"
info "  1. Review hosts/$TARGET_HOSTNAME/hardware-configuration.nix"
info "     - Confirm disk UUIDs and mount points are correct"
info "     - If using encryption, ensure luks config is correct"
# If WOWTYPE_SRC overrode the flake input here, nixos-install must repeat the
# same override, otherwise it re-downloads the tarball from github and stalls
# again on weak networks / intranets.
INSTALL_NEXT_ARGS=""
if [ -n "${WOWTYPE_SRC:-}" ]; then
    INSTALL_NEXT_ARGS=" --override-input wowtype path:$WOWTYPE_SRC"
fi
info "  2. Install the system:"
info "       cd /mnt/etc/nixos"
info "       sudo nixos-install --flake .#$TARGET_HOSTNAME$INSTALL_NEXT_ARGS"
info "  3. Reboot system: reboot"
info "=========================================="
