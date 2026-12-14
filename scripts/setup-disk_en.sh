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

# ---------------------------------------------------------------------------
# Pre-configure /etc/nix/nix.conf on Live ISO — let first rebuild use LAN cache
# ---------------------------------------------------------------------------
# Background:
#   trusted-public-keys is a Nix "restricted setting"; flake nixConfig cannot
#   deliver it (Nix 8.x+ prints "ignoring untrusted flake configuration setting").
#   Default Live ISO /etc/nix/nix.conf has no LAN cache signing key, so first
#   rebuild fails signature check on LAN cache → falls back to GitHub tarballs
#   (slow, WowType and other non-official packages may fail to fetch).
#
# Fix: write /etc/nix/nix.conf (daemon level) BEFORE first rebuild.
#   After deploy, modules/system/default.nix nix.settings fully overrides it
#   (declarative — both key lists must stay identical).
# ---------------------------------------------------------------------------
ensure_nix_conf_cache() {
    local cfg="/etc/nix/nix.conf"

    # Already has LAN key → skip (idempotent)
    if [ -f "$cfg" ] && grep -q 'lan-cache:' "$cfg" 2>/dev/null; then
        info "/etc/nix/nix.conf already has LAN cache key, skipping"
        return 0
    fi

    # /etc/nix not writable (declarative NixOS system, read-only) → skip
    if ! [ -w /etc/nix ]; then
        warn "/etc/nix not writable — skipping LAN cache pre-config (declarative system)"
        return 0
    fi

    # File exists but not writable (Live ISO /etc/nix/nix.conf may be read-only or bind mount)
    if [ -f "$cfg" ] && ! [ -w "$cfg" ]; then
        warn "$cfg exists but is not writable — skipping LAN cache pre-config (possible read-only mount)"
        return 0
    fi

    warn "Writing $cfg — trust LAN cache, avoid GitHub downloads"

    # Must match flake.nix outputs substituters / trusted-public-keys exactly
    mkdir -p /etc/nix
    # Belt-and-suspenders: { ... } 2>/dev/null swallows any write error
    # (bash redirection fails at file-open time, before the command runs)
    { cat > "$cfg" << 'NIXCONF_EOF'
# Written by HL4W scripts — first-rebuild only; after deploy it will be
# fully overridden by modules/system/default.nix nix.settings (declarative)
substituters = http://10.3.2.91:5000 https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://mirrors.bfsu.edu.cn/nix-channels/store https://cache.nixos.org
trusted-public-keys = lan-cache:KdwH4pFcxPsRij2QWyt6Vc4I3cjAjk0ZWg59dVdK8rA= cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
trusted-substituters = http://10.3.2.91:5000
experimental-features = nix-command flakes
NIXCONF_EOF
    } 2>/dev/null || true

    # Verify write actually succeeded
    if ! [ -f "$cfg" ] || ! grep -q 'lan-cache:' "$cfg" 2>/dev/null; then
        warn "Write to $cfg failed (Read-only file system?) — skipping LAN cache pre-config"
        return 0
    fi

    # Reload daemon if running so it picks up new config immediately
    if [ -S /nix/var/nix/daemon-socket/socket ] 2>/dev/null; then
        nix daemon 2>/dev/null || true
    fi

    info "Wrote $cfg — LAN cache (http://10.3.2.91:5000) is first priority"
}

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
    echo "  -e, --crypto        Use LUKS2 encryption (off by default)"
    echo "  -r, --repo-url      Specify config repository URL"
    echo "  -T, --host-type     Specify host type: desktop/laptop/server"
    echo "  -W, --wm            Specify window manager: hyprland/niri"
    echo "  -S, --shell         Specify desktop shell: dms/noctalia"
    echo ""
    echo "Notes:"
    echo "  If -T/-W/-S are omitted, an interactive terminal will prompt for them (Enter = default)."
    echo "  With -y or non-TTY stdin, the defaults desktop/niri/noctalia are used."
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
USE_ENCRYPTION=false
REPO_URL="https://gitee.com/hl4w/nixfiles.git"
HOST_TYPE=""
WINDOW_MANAGER=""
DESKTOP_SHELL=""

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

# Note: HOST_TYPE/WINDOW_MANAGER/DESKTOP_SHELL interactive prompts are deferred until after repo clone
# —— only after cloning can we check whether hosts/$TARGET_HOSTNAME exists as a prebuilt host (e.g. 'demo')
# Prebuilt hosts skip these prompts entirely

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
echo

# Confirm operation
if ! confirm "This operation will erase ALL DATA on $DISK! Continue?"; then
    info "Operation cancelled"
    exit 0
fi

# Unmount possibly mounted partitions + clean all LVM / LUKS remnants
# Timeout every step — stale mounts / disconnected devices can make umount hang for 2+ minutes
info "Cleaning existing mounts, LVM and LUKS devices..."
timeout 5 swapoff -a 2>/dev/null || true
timeout 5 umount -R /mnt 2>/dev/null || true
# Unmount any partition on the disk (NixOS ISO may auto-mount EFI etc.)
for mp in $(timeout 5 lsblk -no MOUNTPOINT "$DISK" 2>/dev/null | grep -v '^$'); do
    timeout 5 umount -R "$mp" 2>/dev/null || true
done
# Deactivate all LVM volume groups (whatever they're named)
if command -v vgchange >/dev/null 2>&1; then
    timeout 5 vgchange -an 2>/dev/null || true
fi
# Close all LUKS mappings (whatever they're named)
if command -v cryptsetup >/dev/null 2>&1; then
    for mapping in $(ls /dev/mapper 2>/dev/null | grep -v '^control$'); do
        timeout 3 cryptsetup luksClose "$mapping" 2>/dev/null || true
    done
fi

# Wipe old partition table and filesystem signatures
# Order matters: dd first (wipes GPT header before udev re-reads), then partx to
# force kernel to drop old partition nodes, then wipefs for filesystem signatures
info "Wiping old partition table and filesystem signatures..."
# 1. dd first — wipe GPT header (1 MiB covers protective MBR + GPT header + start of GPT array)
timeout 5 dd if=/dev/zero of="$DISK" bs=1M count=1 status=none conv=notrunc 2>/dev/null || true
# 2. Force kernel to drop old partition nodes (partx is more thorough than blockdev)
timeout 3 partx -d "$DISK" 2>/dev/null || true
timeout 3 blockdev --rereadpt "$DISK" 2>/dev/null || true
# 3. Then wipefs for all filesystem signatures (ext4/vfat/LVM2_member/LUKS...)
timeout 10 wipefs -af "$DISK" 2>/dev/null || true
sync

# =============================================
# Create GPT partition table — parted + forced kernel refresh
#
# parted may print "unable to inform the kernel of the change, probably
# because it/they are in use" after mklabel/mkpart. This is ONLY a warning!
# parted already wrote the GPT to disk successfully; the ioctl request was
# rejected by the kernel because it still considers old partitions "in use".
# The real problem is that the kernel keeps the stale partition table cached,
# so subsequent steps can't find /dev/sda1.
#
# Solution: after parted runs (warning is OK), FORCE the kernel to drop old
# partition nodes and re-read the on-disk GPT using four layers of brute force:
#   1. partprobe                normal path (may succeed now)
#   2. Loop /sys/block/xxx/xxxY   remove every old partition node explicitly
#   3. partprobe + blockdev     tell kernel to re-read GPT
#   4. udevadm settle + sleep   wait for /dev nodes to appear
#
# EFI partition size auto-scales with disk capacity:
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

# parted may warn about kernel refusal — that's fine, GPT was written to disk.
# Now FORCE the kernel to catch up:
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
    printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksFormat -q --type=luks2 --key-file=- "$DATA_PART"
    printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksOpen --key-file=- "$DATA_PART" cryptroot
    unset CRYPT_PASSWORD CRYPT_PASSWORD_CONFIRM

    PV_DEV="/dev/mapper/cryptroot"
else
    info "Unencrypted mode: creating an LVM physical volume on the data partition"
    PV_DEV="$DATA_PART"
fi

# Both modes use LVM: / and swap are logical volumes; /home lives under / with no separate partition
info "Creating LVM physical volume and volume group..."
pvcreate -y "$PV_DEV"
vgcreate vg "$PV_DEV"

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
# Pre-built host detection — skip HOST_TYPE / WM / SHELL prompts
# Only after cloning can we check whether hosts/$TARGET_HOSTNAME exists
# Pre-built hosts (e.g. 'demo') already ship desktop.windowManager/shell in the repo,
# so setup-disk.sh does not need to pass them — install.sh will also skip config generation
# If the user explicitly provided -T/-W/-S on the CLI, those values are still forwarded
# =============================================
SKIP_PRESET_HOST_PROMPTS="false"
if [ -f "hosts/${TARGET_HOSTNAME}/configuration.nix" ]; then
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
# User login password —— independent from disk encryption
# Priority: env var INITIAL_PASSWORD > preset password (hosts/$HOSTNAME/configuration.nix) > interactive prompt
# Pre-built hosts like 'demo' ship with password = "demo" in the repo, no interactive input needed
# =============================================

# Detect whether the target host configuration.nix has a preset password (non-null, non-empty)
# Echoes the preset value if found; silently returns otherwise
detect_preset_password() {
    local cfg="hosts/${TARGET_HOSTNAME}/configuration.nix"
    [ ! -f "$cfg" ] && return
    local line
    line=$(grep -E '^\s*password\s*=' "$cfg" | head -1)
    [ -z "$line" ] && return
    local pwd
    pwd=$(echo "$line" | sed -n 's/.*password\s*=\s*"\([^"]*\)".*/\1/p')
    [ -n "$pwd" ] && echo "$pwd"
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
chmod +x scripts/install.sh

# Pre-configure Live ISO /etc/nix/nix.conf — let first rebuild use LAN cache
# (trusted-public-keys is restricted, flake nixConfig cannot deliver it)
ensure_nix_conf_cache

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
# User login password — passed via -Q from interactive prompt or env var
if [ -n "$INITIAL_PASSWORD" ]; then
    INSTALL_ARGS+=(-Q "$INITIAL_PASSWORD")
fi

./scripts/install.sh "${INSTALL_ARGS[@]}"

success "Installation configuration complete!"
info "=========================================="
info "Repository location: /mnt/etc/nixos (auto-cloned and host-config generated by the script)"
info "=========================================="
info "Next steps (run from /mnt/etc/nixos):"
info "  1. Review hosts/$TARGET_HOSTNAME/hardware-configuration.nix"
info "     - Confirm disk UUIDs and mount points are correct"
info "     - If using encryption, ensure luks config is correct"
info "  2. Install the system:"
info "       cd /mnt/etc/nixos"
info "       sudo nixos-install --flake .#$TARGET_HOSTNAME"
info "     If you see experimental Nix feature 'nix-command' is disabled, use:"
info "       sudo NIX_CONFIG='experimental-features = nix-command flakes' nixos-install --flake .#$TARGET_HOSTNAME"
info "  3. Reboot system: reboot"
info "=========================================="
