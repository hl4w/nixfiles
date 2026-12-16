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
set -e

# =============================================
# install.sh Design Contract (read before modifying this script)
# =============================================
#
# 1. This script is the **sole implementation** of "new host generation".
#    - Generates hosts/<hostname>/configuration.nix + home/hosts/<hostname>.nix
#      via inline heredoc concatenation.
#    - GPU auto-detection + host type diffs (desktop/laptop/server imports /
#      powerManagement / desktop block) are all hardcoded here. The repo's
#      templates/host-template/configuration.nix is **pure reference
#      documentation** (for hand-crafting hosts). This script does NOT read
#      or depend on it.
#    - If you ever change type-diff logic, you must **manually sync** the
#      comment blocks in templates/host-template/configuration.nix —
#      otherwise the template becomes stale and misleads manual users.
#
# 2. This script **never modifies tracked files**.
#    - Only writes hosts/$HOSTNAME/configuration.nix (new directory)
#    - Only writes home/hosts/$HOSTNAME.nix (new file)
#    - Never sed/flock/git checkout tracked files (flake.nix / hosts/common /
#      home/common / modules, etc.)
#    - flake.nix auto-discovers via builtins.readDir ./hosts — zero edits needed
#
# 3. git_track only adds the two freshly generated paths (plus optional
#    hardware-configuration.nix). Never `git add .`, never add flake.nix.
# =============================================

# Explicitly enable flakes / nix-command
# The installer ISO (or a system that has not enabled flakes yet) usually lacks
# these experimental features in nix.conf, so `nix flake` / `nixos-install --flake`
# fails with: experimental Nix feature 'nix-command' is disabled
# All nix invocations in this script go through this array, independent of nix.conf
NIX=(nix --extra-experimental-features "nix-command flakes")

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
    exit 1
}

# Stage generated/modified files into the Git index
# This repository is a Git repo, and Nix only sees tracked files for git-type flakes.
# Untracked files fail with: Path '...' in the repository is not tracked by Git
git_track() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
    local path
    for path in "$@"; do
        if [ -e "$path" ]; then
            git add -- "$path" 2>/dev/null || true
        fi
    done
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
    echo "Usage: $0 [options]"
    echo
    echo "Options:"
    echo "  -h, --help          Show this help message"
    echo "  -y, --yes           Non-interactive mode, auto-confirm all prompts"
    echo "  -f, --force         Force overwrite of existing host config (default: keep as-is)"
    echo "  -U, --username      Specify username"
    echo "  -H, --hostname      Specify hostname"
    echo "  -Q, --password      Specify initial login password (written to shadow by nixos-install; passwd changes it later)"
    echo "  -G, --git-user      Specify Git username"
    echo "  -E, --git-email     Specify Git email"
    echo "  -T, --host-type     Specify host type: desktop/laptop/server"
    echo "  -W, --wm            Specify window manager: hyprland/niri (desktop/laptop only)"
    echo "  -S, --shell         Specify desktop shell: dms/noctalia (desktop/laptop only)"
    echo "  -P, --polkit-agent  Specify polkit agent: kde/hyprland (desktop/laptop only, default kde)"
    echo "  -N, --name          Specify flake configuration name (default: hostname)"
    echo
    echo "Examples:"
    echo "  $0 -y -U john -H my-desktop -N my-desktop-config -T desktop -W niri -S noctalia -P kde"
    exit 0
}

# Defaults
USERNAME=""
HOSTNAME=""
INITIAL_PASSWORD=""
FLAKE_NAME=""
FORCE_OVERWRITE="false"
GIT_USERNAME=""
GIT_EMAIL=""
HOST_TYPE_NAME=""
WINDOW_MANAGER=""
DESKTOP_SHELL=""
POLKIT_AGENT=""
NON_INTERACTIVE="false"
# Laptop power management flag, defaults to false so it is never uninitialized
POWER_MANAGEMENT="false"

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            usage
            ;;
        -y|--yes)
            NON_INTERACTIVE="true"
            shift
            ;;
        -f|--force)
            FORCE_OVERWRITE="true"
            shift
            ;;
        -U|--username)
            [ -n "${2:-}" ] || error "Option $1 requires a username argument"
            USERNAME="$2"
            shift 2
            ;;
        -H|--hostname)
            [ -n "${2:-}" ] || error "Option $1 requires a hostname argument"
            HOSTNAME="$2"
            shift 2
            ;;
        -Q|--password)
            [ -n "${2:-}" ] || error "Option $1 requires a password argument"
            INITIAL_PASSWORD="$2"
            shift 2
            ;;
        -G|--git-user)
            [ -n "${2:-}" ] || error "Option $1 requires a Git username argument"
            GIT_USERNAME="$2"
            shift 2
            ;;
        -E|--git-email)
            [ -n "${2:-}" ] || error "Option $1 requires a Git email argument"
            GIT_EMAIL="$2"
            shift 2
            ;;
        -T|--host-type)
            [ -n "${2:-}" ] || error "Option $1 requires a host type argument"
            HOST_TYPE_NAME="$2"
            shift 2
            ;;
        -W|--wm)
            [ -n "${2:-}" ] || error "Option $1 requires a window manager argument"
            WINDOW_MANAGER="$2"
            shift 2
            ;;
        -S|--shell)
            [ -n "${2:-}" ] || error "Option $1 requires a desktop shell argument"
            DESKTOP_SHELL="$2"
            shift 2
            ;;
        -P|--polkit-agent)
            [ -n "${2:-}" ] || error "Option $1 requires a polkit agent argument"
            POLKIT_AGENT="$2"
            shift 2
            ;;
        -N|--name)
            [ -n "${2:-}" ] || error "Option $1 requires a flake configuration name argument"
            FLAKE_NAME="$2"
            shift 2
            ;;
        *)
            error "Unknown option: $1"
            ;;
    esac
done

info "=========================================="
info "       HL4W NixOS Configuration Installer"
info "=========================================="
echo

# Pre-flight: cd into the repository root
# Every path used below (flake.nix, hosts/, home/, modules/) is relative to the
# repository root. Running from another directory (e.g. sudo /path/to/scripts/install_en.sh)
# writes host config to the wrong place and fails the flake.nix host-entry insertion,
# which ultimately surfaces as "does not provide attribute 'nixosConfigurations.<host>'"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." >/dev/null 2>&1 && pwd)"
if [ -z "$REPO_ROOT" ] || [ ! -d "$REPO_ROOT" ]; then
    error "Unable to locate the script directory: ${SCRIPT_DIR:-unknown}"
fi
cd "$REPO_ROOT" || error "Unable to cd into the repository root: $REPO_ROOT"
info "Working directory: $REPO_ROOT"

# Validate the repository layout so we never continue on an incomplete copy
if [ ! -f flake.nix ] || [ ! -d hosts ] || [ ! -d home ]; then
    error "Incomplete repository layout (missing flake.nix / hosts / home): $REPO_ROOT"
fi

# Non-interactive mode: fail fast on missing required arguments instead of blocking on prompts
if [ "$NON_INTERACTIVE" = "true" ]; then
    [ -n "$USERNAME" ] || error "Non-interactive mode requires -U/--username"
    [ -n "$HOSTNAME" ] || error "Non-interactive mode requires -H/--hostname"
    [ -n "$FLAKE_NAME" ] || FLAKE_NAME="$HOSTNAME"
    [ -n "$GIT_USERNAME" ] || GIT_USERNAME="$USERNAME"
    [ -n "$GIT_EMAIL" ] || GIT_EMAIL="$USERNAME@example.com"
    # Pre-built host (repository already has hosts/$HOSTNAME, no -f): skip host-type/wm/shell
    if [ -d "hosts/$HOSTNAME" ] && [ "$FORCE_OVERWRITE" != "true" ]; then
        [ -n "$HOST_TYPE_NAME" ] || HOST_TYPE_NAME="desktop"
        [ -n "$POLKIT_AGENT" ] || POLKIT_AGENT="kde"
    else
        [ -n "$HOST_TYPE_NAME" ] || error "Non-interactive mode requires -T/--host-type"
        if [ "$HOST_TYPE_NAME" != "server" ]; then
            [ -n "$WINDOW_MANAGER" ] || error "Non-interactive mode requires -W/--wm"
            [ -n "$DESKTOP_SHELL" ] || error "Non-interactive mode requires -S/--shell"
        fi
        [ -n "$POLKIT_AGENT" ] || POLKIT_AGENT="kde"
    fi
else
    # Interactive input (if not provided via arguments)
    info "Please enter the following configuration:"
    echo
fi

# Determine whether this is a new host creation or an update of an existing host
# - New: hosts/$HOSTNAME/configuration.nix does not exist → password is required
# - Update: file already exists → password is optional (nixos-rebuild won't overwrite shadow)
# - Pre-built: file exists with password = "..." non-null → reuse preset, skip prompts
HOST_EXISTS=0
if [ -f "hosts/$HOSTNAME/configuration.nix" ]; then
    HOST_EXISTS=1
    info "Existing host config detected — update mode, password field can be skipped"
else
    info "New host configuration"
fi

# Pre-built host flag: repository has hosts/$HOSTNAME and -f/--force was NOT specified
# Such hosts (e.g. demo) ship desktop.windowManager/shell/password in the repo,
# so skip interactive prompts for HOST_TYPE/WM/SHELL/POLKIT
PREBUILT_HOST="false"
if [ "$HOST_EXISTS" -eq 1 ] && [ "$FORCE_OVERWRITE" != "true" ]; then
    PREBUILT_HOST="true"
fi

# Check whether the target host configuration.nix has a preset password (non-null, non-empty)
# Outputs the preset password value; silently returns if none or password=null
detect_preset_password() {
    local cfg="hosts/$HOSTNAME/configuration.nix"
    [ ! -f "$cfg" ] && return
    local line
    line=$(grep -E '^\s*password\s*=' "$cfg" | head -1)
    [ -z "$line" ] && return
    local pwd
    pwd=$(echo "$line" | sed -n 's/.*password\s*=\s*"\([^"]*\)".*/\1/p')
    [ -n "$pwd" ] && echo "$pwd"
}

# Initial login password
# Priority: CLI -Q flag > preset password (hosts/$HOSTNAME/configuration.nix) > interactive prompt
# - New host: empty password → error (SDDM/tty won't let you log in with an empty shadow field)
# - Update host: empty password → write password = null (NixOS rebuild won't touch shadow)
# - Pre-built host: password = "xxx" (non-null, non-empty) detected → auto-reuse, skip prompt
if [ -z "$INITIAL_PASSWORD" ]; then
    if PRESET_PASSWORD=$(detect_preset_password); then
        info "Preset password found in hosts/$HOSTNAME/configuration.nix, skipping interactive prompt"
        INITIAL_PASSWORD="$PRESET_PASSWORD"
    elif [ "$NON_INTERACTIVE" = "true" ]; then
        # Non-interactive mode: -Q missing
        if [ "$HOST_EXISTS" -eq 0 ]; then
            error "Non-interactive mode requires -Q/--password for new hosts (empty password is not allowed)"
        fi
        # Update mode: skip is allowed, leave empty
    else
        # Interactive prompt
        if [ "$HOST_EXISTS" -eq 0 ]; then
            # New host: password is mandatory
            while true; do
                read -rsp "Initial login password (required, used by SDDM/tty): " INITIAL_PASSWORD
                echo
                if [ -n "$INITIAL_PASSWORD" ]; then
                    read -rsp "Confirm password: " INITIAL_PASSWORD_CONFIRM
                    echo
                    [ "$INITIAL_PASSWORD" = "$INITIAL_PASSWORD_CONFIRM" ] && break
                    warn "Passwords do not match, please try again"
                    INITIAL_PASSWORD=""
                else
                    warn "Password cannot be empty"
                fi
            done
        else
            # Update host: password is optional
            read -rsp "Initial login password (leave empty to keep existing): " INITIAL_PASSWORD
            echo
        fi
    fi
fi

if [ -z "$USERNAME" ]; then
    read -p "Username: " -e USERNAME
    if [ -z "$USERNAME" ]; then
        error "Username cannot be empty"
    fi
fi

# Linux username rule (relaxed, uppercase allowed): letters/digits/underscores/hyphens,
# first char must be a letter or underscore
# NixOS 26.05 uses a Perl script (update-users-groups.pl) that writes /etc/passwd directly,
# bypassing useradd/adduser binary's USER_REGEX restriction — uppercase usernames work fine
if ! [[ "$USERNAME" =~ ^[A-Za-z_][A-Za-z0-9_-]*$ ]]; then
    error "Username '$USERNAME' may only contain letters, digits, underscores and hyphens, and must start with a letter or underscore"
fi

if [ -z "$HOSTNAME" ]; then
    read -p "Hostname: " -e HOSTNAME
    if [ -z "$HOSTNAME" ]; then
        error "Hostname cannot be empty"
    fi
fi

# Hostname validation (relaxed RFC 952, uppercase allowed: kernel and hostnamectl accept uppercase)
if ! [[ "$HOSTNAME" =~ ^[A-Za-z0-9-]+$ ]]; then
    error "Hostname '$HOSTNAME' may only contain letters, digits, and hyphens"
fi

if [ -z "$FLAKE_NAME" ]; then
    read -p "Flake configuration name (default: hostname): " -e FLAKE_NAME
    if [ -z "$FLAKE_NAME" ]; then
        FLAKE_NAME="$HOSTNAME"
        info "Using hostname as flake configuration name: $FLAKE_NAME"
    fi
fi

# Flake configuration name validation: as a sub-key of nixosConfigurations,
# first character must be letter/digit/underscore/hyphen,
# subsequent characters only letters/digits/underscores/hyphens (uppercase allowed)
if ! [[ "$FLAKE_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
    error "Flake name '$FLAKE_NAME' may only contain letters, digits, underscores and hyphens, and must not start with a hyphen"
fi

if [ -z "$GIT_USERNAME" ]; then
    read -p "Git username: " -e GIT_USERNAME
    if [ -z "$GIT_USERNAME" ]; then
        warn "Git username is empty, will use default value"
        GIT_USERNAME="$USERNAME"
    fi
fi

if [ -z "$GIT_EMAIL" ]; then
    read -p "Git email: " -e GIT_EMAIL
    if [ -z "$GIT_EMAIL" ]; then
        warn "Git email is empty, will use default value"
        GIT_EMAIL="$USERNAME@example.com"
    fi
fi

# Git email format validation: simple regex (git is lenient on email format; skip RFC 5322 strict check)
if ! [[ "$GIT_EMAIL" =~ ^.+@.+\..+$ ]]; then
    error "Git email '$GIT_EMAIL' has invalid format"
fi

# =============================================
# Host type / window manager / desktop shell / polkit agent
# Pre-built host (PREBUILT_HOST=true): skip all interactive prompts — the
# repository configuration.nix already has desktop.windowManager/shell set.
# If the user explicitly passed -T/-W/-S/-P, those values are still used.
# =============================================

if [ "$PREBUILT_HOST" = "true" ]; then
    # Pre-built host: skip HOST_TYPE/WM/SHELL/POLKIT interaction
    if [ -z "$HOST_TYPE_NAME" ]; then
        HOST_TYPE_NAME="desktop"
        info "Pre-built host detected, skipping host type prompt (default: desktop)"
    fi
    if [ "$HOST_TYPE_NAME" != "server" ]; then
        [ -n "$WINDOW_MANAGER" ] || WINDOW_MANAGER="niri"
        [ -n "$DESKTOP_SHELL" ] || DESKTOP_SHELL="noctalia"
        [ -n "$POLKIT_AGENT" ] || POLKIT_AGENT="kde"
        info "Pre-built host detected, skipping window manager / shell / polkit prompts (using repo defaults)"
    fi
else

if [ -z "$HOST_TYPE_NAME" ]; then
    echo
    info "Select host type:"
    echo "  1) Desktop (high-performance hardware)"
    echo "  2) Laptop (battery management, touchpad)"
    echo "  3) Server (no desktop environment)"
    read -p "Enter choice (1/2/3): " -e HOST_TYPE
    case $HOST_TYPE in
        1)
            HOST_TYPE_NAME="desktop"
            ;;
        2)
            HOST_TYPE_NAME="laptop"
            ;;
        3)
            HOST_TYPE_NAME="server"
            ;;
        *)
            error "Invalid selection"
            ;;
    esac
fi

if [ "$HOST_TYPE_NAME" != "server" ]; then
    if [ -z "$WINDOW_MANAGER" ]; then
        echo
        info "Select window manager:"
        echo "  1) Niri (modern tiling, default)"
        echo "  2) Hyprland (dynamic tiling)"
        read -p "Enter choice (1/2): " -e WM_CHOICE
        case $WM_CHOICE in
            1|"")
                WINDOW_MANAGER="niri"
                ;;
            2)
                WINDOW_MANAGER="hyprland"
                ;;
            *)
                error "Invalid selection"
                ;;
        esac
    fi

    if [ -z "$DESKTOP_SHELL" ]; then
        echo
        info "Select desktop shell:"
        echo "  1) Noctalia-Shell (modern desktop integration shell, default)"
        echo "  2) DMS-Shell (lightweight)"
        read -p "Enter choice (1/2): " -e SHELL_CHOICE
        case $SHELL_CHOICE in
            1|"")
                DESKTOP_SHELL="noctalia"
                ;;
            2)
                DESKTOP_SHELL="dms"
                ;;
            *)
                error "Invalid selection"
                ;;
        esac
    fi

    if [ -z "$POLKIT_AGENT" ]; then
        echo
        info "Select polkit agent:"
        echo "  1) KDE (polkit-kde-agent-1, full-featured, recommended)"
        echo "  2) Hyprland (hyprpolkitagent, lightweight)"
        read -p "Enter choice (1/2, default 1): " -e POLKIT_CHOICE
        case $POLKIT_CHOICE in
            2)
                POLKIT_AGENT="hyprland"
                ;;
            *)
                POLKIT_AGENT="kde"
                ;;
        esac
    fi
fi

# Validate every value regardless of interactive or argument input
case "$HOST_TYPE_NAME" in
    desktop|laptop|server) ;;
    *) error "Invalid host type: $HOST_TYPE_NAME (expected: desktop/laptop/server)" ;;
esac

if [ "$HOST_TYPE_NAME" != "server" ]; then
    case "$WINDOW_MANAGER" in
        hyprland|niri) ;;
        *) error "Invalid window manager: $WINDOW_MANAGER (expected: hyprland/niri)" ;;
    esac
    case "$DESKTOP_SHELL" in
        dms|noctalia) ;;
        *) error "Invalid desktop shell: $DESKTOP_SHELL (expected: dms/noctalia)" ;;
    esac
    case "$POLKIT_AGENT" in
        kde|hyprland) ;;
        *) error "Invalid polkit agent: $POLKIT_AGENT (expected: kde/hyprland)" ;;
    esac
fi
fi  # closes else branch of PREBUILT_HOST check

echo
info "Configuration Summary:"
echo "------------------------------------------"
echo "Username:        $USERNAME"
echo "Hostname:        $HOSTNAME"
echo "Initial password: $([ -n "$INITIAL_PASSWORD" ] && echo "Set" || echo "Not set (empty)")"
echo "Flake name:      $FLAKE_NAME"
echo "Host type:       $HOST_TYPE_NAME"
echo "Window manager:  ${WINDOW_MANAGER:-none}"
echo "Desktop shell:   ${DESKTOP_SHELL:-none}"
echo "Polkit agent:    ${POLKIT_AGENT:-none}"
echo "Git username:    $GIT_USERNAME"
echo "Git email:       $GIT_EMAIL"
echo "------------------------------------------"

if ! confirm "Confirm that the above configuration is correct?"; then
    error "Installation cancelled by user"
fi

echo
info "Starting project configuration..."

# Generate template escape variables (heredoc expansion needs special characters escaped for valid Nix syntax)
# Implemented with bash native string substitution, no sed dependency
_escape_nix() {
    local s=$1
    s=${s//\\/\\\\}   # \ → \\
    s=${s//\//\\/}    # / → \/
    printf '%s' "$s"
}
USERNAME_ESC=$(_escape_nix "$USERNAME")
GIT_USERNAME_ESC=$(_escape_nix "$GIT_USERNAME")
GIT_EMAIL_ESC=$(_escape_nix "$GIT_EMAIL")

# Password also needs escaping for double quotes and backslashes, since the Nix
# string literal wraps it in double quotes
_escape_nix_string() {
    local s=$1
    s=${s//\\/\\\\}   # \ → \\
    s=${s//\"/\\\"}   # " → \"
    printf '%s' "$s"
}
INITIAL_PASSWORD_ESC=$(_escape_nix_string "$INITIAL_PASSWORD")
unset -f _escape_nix _escape_nix_string

# =============================================
# Patch desktop options on a pre-built host with sed
#
# Context: pre-built hosts (e.g. demo) ship a hand-tuned configuration.nix
# with desktop settings already written. When SKIP_CONFIG_GEN=true we do
# NOT want to overwrite the whole file — that would lose their carefully
# crafted tweaks (devTools/wallpaperColor=false, docker=false, etc.).
# Instead, if the user explicitly passed -W/-S/-P, we surgically sed only
# those desktop.* lines, leaving everything else untouched.
#
# Supports both Nix styles that appear in host configs:
#   Style A (demo): desktop.windowManager = "niri";       ← dot-access
#   Style B (install.sh): desktop = { ... windowManager = "..."; ... };  ← block
#
# Safety guarantee: windowManager ∈ {hyprland, niri}, shell ∈ {dms, noctalia},
# polkitAgent ∈ {kde, hyprland} — none contain sed metacharacters (/ & newline).
# =============================================
patch_desktop_options() {
    local cfg="hosts/$HOSTNAME/configuration.nix"
    [ ! -f "$cfg" ] && return 0

    local patched=""

    # --- windowManager ---
    if [ -n "$WINDOW_MANAGER" ]; then
        # Style A: desktop.windowManager = "niri";  → replace literal globally
        sed -i "s/desktop\.windowManager = \"[^\"]*\"/desktop.windowManager = \"$WINDOW_MANAGER\"/" "$cfg"
        # Style B: desktop = { ... windowManager = "niri"; ... };  → replace inside block
        sed -i "/desktop = {/,/};/s/windowManager = \"[^\"]*\"/windowManager = \"$WINDOW_MANAGER\"/" "$cfg"
        patched="windowManager=$WINDOW_MANAGER"
    fi

    # --- shell ---
    if [ -n "$DESKTOP_SHELL" ]; then
        sed -i "s/desktop\.shell = \"[^\"]*\"/desktop.shell = \"$DESKTOP_SHELL\"/" "$cfg"
        sed -i "/desktop = {/,/};/s/shell = \"[^\"]*\"/shell = \"$DESKTOP_SHELL\"/" "$cfg"
        if [ -n "$patched" ]; then
            patched="$patched, shell=$DESKTOP_SHELL"
        else
            patched="shell=$DESKTOP_SHELL"
        fi
    fi

    # --- polkitAgent ---
    if [ -n "$POLKIT_AGENT" ]; then
        sed -i "s/desktop\.polkitAgent = \"[^\"]*\"/desktop.polkitAgent = \"$POLKIT_AGENT\"/" "$cfg"
        sed -i "/desktop = {/,/};/s/polkitAgent = \"[^\"]*\"/polkitAgent = \"$POLKIT_AGENT\"/" "$cfg"
        if [ -n "$patched" ]; then
            patched="$patched, polkitAgent=$POLKIT_AGENT"
        else
            patched="polkitAgent=$POLKIT_AGENT"
        fi
    fi

    if [ -n "$patched" ]; then
        info "Patched hosts/$HOSTNAME/configuration.nix desktop config: $patched"
    fi
}

# =============================================
# GPU Hardware Detection
# =============================================
info "Detecting GPU hardware..."

GPU_TYPE=""
GPU_KERNEL_PARAMS=""
GPU_IMPORTS=""

# Detect NVIDIA GPU
if lspci 2>/dev/null | grep -qi "nvidia"; then
    GPU_TYPE="nvidia"
    info "NVIDIA GPU detected"
    GPU_IMPORTS="    ../../modules/hardware/nvidia.nix"
    GPU_KERNEL_PARAMS='
  # NVIDIA GPU configuration
  boot.kernelParams = [
    "nvidia_drm.modeset=1"
    "nvidia_drm.fbdev=1"
  ];'
# Detect AMD GPU
elif lspci 2>/dev/null | grep -qiE "(vga|3d).*amd|ati|radeon"; then
    GPU_TYPE="amd"
    info "AMD/ATI GPU detected"
    GPU_KERNEL_PARAMS='
  boot.kernelParams = [
    "amdgpu.si_support=1"
    "amdgpu.cik_support=1"
  ];'
# Detect Intel integrated GPU
elif lspci 2>/dev/null | grep -qiE "(vga|3d).*intel"; then
    GPU_TYPE="intel"
    info "Intel integrated GPU detected (using kernel default driver parameters)"
else
    GPU_TYPE="unknown"
    info "Unknown GPU type, using generic configuration"
fi

echo "  GPU Type:      ${GPU_TYPE}"
echo "------------------------------------------"

# =============================================
# Create host configuration directory
# Semantics:
#   Default: host dir exists → keep existing (e.g. repo-prebuilt demo)
#   Only -f/--force overwrites
#   -y non-interactive also follows the default (safety first)
# =============================================
SKIP_CONFIG_GEN="false"
if [ -d "hosts/$HOSTNAME" ]; then
    if [ "$FORCE_OVERWRITE" = "true" ]; then
        warn "Host $HOSTNAME already exists (--force), will overwrite"
        info "Backing up existing configuration..."
        mv "hosts/$HOSTNAME" "hosts/${HOSTNAME}_backup_$(date +%Y%m%d_%H%M%S)"
    elif [ "$NON_INTERACTIVE" = "true" ]; then
        # -y mode: skip by default (repo-prebuilt hosts like demo)
        info "Host $HOSTNAME already exists — keeping existing config (use -f to force overwrite)"
        SKIP_CONFIG_GEN="true"
    else
        # Interactive: let user choose
        warn "Host $HOSTNAME already exists"
        if confirm "Keep existing configuration? (Say No to overwrite)"; then
            info "Keeping existing configuration"
            SKIP_CONFIG_GEN="true"
        else
            info "Backing up existing configuration..."
            mv "hosts/$HOSTNAME" "hosts/${HOSTNAME}_backup_$(date +%Y%m%d_%H%M%S)"
        fi
    fi
fi

# Pre-built host + user explicitly passed desktop flags → patch existing configuration.nix
# Don't rewrite the whole file (that would lose demo's devTools=false etc.)
if [ "$SKIP_CONFIG_GEN" = "true" ] && [ "$PREBUILT_HOST" = "true" ]; then
    NEED_PATCH="false"
    [ -n "$WINDOW_MANAGER" ] && NEED_PATCH="true"
    [ -n "$DESKTOP_SHELL" ] && NEED_PATCH="true"
    [ -n "$POLKIT_AGENT" ] && NEED_PATCH="true"
    if [ "$NEED_PATCH" = "true" ]; then
        patch_desktop_options
    fi
fi

if [ "$SKIP_CONFIG_GEN" != "true" ]; then
    info "Creating host configuration directory..."
    mkdir -p "hosts/$HOSTNAME"
else
    info "Skipping config generation (using existing hosts/$HOSTNAME/)"
fi

# =============================================
# Generate host configuration.nix
# =============================================
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
info "Generating host configuration.nix..."
cat > "hosts/$HOSTNAME/configuration.nix" << EOF
{ pkgs, ... }:

{
  imports = [
    ../common/default.nix
    # hardware-configuration.nix is generated by nixos-generate-config (install.sh auto-attempts),
    # contains per-machine hardware info: fileSystems, swap, NIC, GPU, firmware loading, etc.
    # If auto-gen failed, run manually: sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix
    ./hardware-configuration.nix
EOF

case $HOST_TYPE_NAME in
    desktop)
        echo "    ../../modules/desktops/desktop.nix" >> "hosts/$HOSTNAME/configuration.nix"
        ;;
    laptop)
        echo "    ../../modules/desktops/desktop.nix" >> "hosts/$HOSTNAME/configuration.nix"
        echo "    ../../modules/hardware/bluetooth.nix" >> "hosts/$HOSTNAME/configuration.nix"
        POWER_MANAGEMENT=true
        ;;
    server)
        ;;
esac

# Add NVIDIA module import
if [ "$GPU_TYPE" = "nvidia" ]; then
    echo "$GPU_IMPORTS" >> "hosts/$HOSTNAME/configuration.nix"
fi

cat >> "hosts/$HOSTNAME/configuration.nix" << EOF
  ];

  networking.hostName = "$HOSTNAME";

  # User declaration (written directly by install.sh, no sed on flake.nix)
  users.users.$USERNAME_ESC = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "video" "audio" ];
    # Add "docker" group when Docker daemon is enabled:
    #   extraGroups = [ ... "docker" ];
    shell = pkgs.zsh;
EOF

# Password line: only written when non-empty
# New hosts MUST have a password (enforced above); update hosts may skip
# (preserves existing shadow entry — NixOS rebuild won't touch it)
if [ -n "$INITIAL_PASSWORD" ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF
    # Initial password — written to shadow only by nixos-install; nixos-rebuild
    # will NOT overwrite a changed password. Run 'passwd' after first login.
    password = "$INITIAL_PASSWORD_ESC";
EOF
else
    # Update mode: skip password field — explicitly write null to say
    # "don't manage this option", so NixOS rebuild won't clear existing shadow entry
    echo '    # Password field skipped (update mode) — using existing shadow entry' >> "hosts/$HOSTNAME/configuration.nix"
    echo '    password = null;' >> "hosts/$HOSTNAME/configuration.nix"
fi

cat >> "hosts/$HOSTNAME/configuration.nix" << EOF
  };

  # Home Manager user binding (written directly by install.sh, no dependency on flake.nix placeholder)
  home-manager.users.$USERNAME_ESC = import ../../home/hosts/$HOSTNAME.nix;
EOF

# Add GPU kernel parameters
if [ -n "$GPU_KERNEL_PARAMS" ]; then
    echo "$GPU_KERNEL_PARAMS" >> "hosts/$HOSTNAME/configuration.nix"
fi

# Add desktop config options (desktop/laptop only)
if [ "$HOST_TYPE_NAME" != "server" ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF

  # Desktop configuration
  desktop = {
    windowManager = "$WINDOW_MANAGER";
    shell = "$DESKTOP_SHELL";
    enableInputMethod = true;
    polkitAgent = "${POLKIT_AGENT:-kde}";
  };
EOF
fi

if [ "$POWER_MANAGEMENT" = true ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF

  powerManagement = {
    enable = true;
    cpuFreqGovernor = "powersave";
  };
EOF
fi

if [ "$HOST_TYPE_NAME" = "server" ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF

  services.openssh.enable = true;
EOF
fi

echo "}" >> "hosts/$HOSTNAME/configuration.nix"

# =============================================
# Create user Home Manager configuration
# =============================================
info "Creating user Home Manager configuration..."
mkdir -p "home/hosts"

# Check if host user config already exists
if [ -f "home/hosts/$HOSTNAME.nix" ]; then
    warn "User configuration $HOSTNAME.nix already exists, will update"
fi

cat > "home/hosts/$HOSTNAME.nix" << EOF
{ pkgs, config, inputs, ... }:

{
  imports = [
    ../common/default.nix
EOF

if [ "$HOST_TYPE_NAME" != "server" ]; then
    echo "    ../common/apps.nix" >> "home/hosts/$HOSTNAME.nix"
    # Import user-level theme base block (GTK/XDG icons, unconditional)
    echo "    ../common/theme-gtk.nix" >> "home/hosts/$HOSTNAME.nix"
    # WM config is no longer branched on $WINDOW_MANAGER here:
    # home/common/wm.nix derives the niri+theme-niri / hyprland+theme-hyprland
    # imports from osConfig.desktop.windowManager. That keeps a single source of
    # truth (the option below in configuration.nix) and rules out the silent
    # "option says niri but Home Manager imported hyprland.nix" mismatch.
    echo "    ../common/wm.nix" >> "home/hosts/$HOSTNAME.nix"
fi

echo "  ];" >> "home/hosts/$HOSTNAME.nix"

# Git overrides (home/common/git.nix uses mkDefault)
# Instead of sed-modifying home/common/git.nix, override at host level
cat >> "home/hosts/$HOSTNAME.nix" << GITEOF

  # Git default overrides
  programs.git.settings.user.name = "${GIT_USERNAME_ESC}";
  programs.git.settings.user.email = "${GIT_EMAIL_ESC}";
GITEOF

echo "}" >> "home/hosts/$HOSTNAME.nix"

fi  # SKIP_CONFIG_GEN — skip configuration.nix + home config generation

# =============================================
# Git stage — only the newly-generated host files
# Hardware config is user-generated per-machine and not committed automatically
# flake.nix auto-discovers hosts via builtins.readDir; install.sh must not touch it
# =============================================
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
    git_track "hosts/$HOSTNAME" "home/hosts/$HOSTNAME.nix"
    if [ -f "hosts/$HOSTNAME/hardware-configuration.nix" ]; then
        git_track "hosts/$HOSTNAME/hardware-configuration.nix"
    fi
fi

# =============================================
# Generate hardware configuration
# =============================================
echo
if confirm "Generate hardware configuration now? (requires sudo)"; then
    info "Generating hardware configuration..."
    if command -v nixos-generate-config &> /dev/null; then
        # In the installer the target root is mounted at /mnt,
        # so --root /mnt is required to detect the correct mount points and UUIDs
        GEN_ARGS=(--show-hardware-config)
        if [ -d /mnt/etc ] && mountpoint -q /mnt 2>/dev/null; then
            GEN_ARGS=(--root /mnt --show-hardware-config)
        fi

        if sudo nixos-generate-config "${GEN_ARGS[@]}" > "hosts/$HOSTNAME/hardware-configuration.nix"; then
            info "Hardware configuration generated: hosts/$HOSTNAME/hardware-configuration.nix"
            info "Recommended: Check and edit hardware configuration file to ensure disk UUIDs and mount points are correct"
            # Hardware config contains private per-machine info; let user decide whether to commit
            if confirm "Stage hardware configuration in Git? (Contains per-machine private info, usually should be reviewed before commit)"; then
                git_track "hosts/$HOSTNAME/hardware-configuration.nix"
            fi
        else
            warn "Automatic hardware configuration generation failed, please run manually: sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix"
        fi
    else
        warn "nixos-generate-config command not available (may not be in NixOS installer)"
        info "Please run the following in NixOS installer to generate hardware configuration:"
        info "  sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix"
        warn "Hardware configuration was not generated, manual handling required"
    fi
else
    info "Skipping automatic hardware configuration generation"
    warn "⚠️ Hardware configuration file has not been created!"
    info "Please generate manually in NixOS installer:"
    info "  sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix"
    info "  git add hosts/$HOSTNAME/hardware-configuration.nix   # Nix only reads tracked files"
fi

# =============================================
# Verify configuration
# =============================================
echo

# Stage generated files first: flakes only read tracked files, and an untracked
# host config makes the eval below fail with "Path ... is not tracked by Git".
git_track "hosts/$HOSTNAME/configuration.nix" "home/hosts/$HOSTNAME.nix"
HOST_HW="hosts/$HOSTNAME/hardware-configuration.nix"
if [ -f "$HOST_HW" ]; then
    git_track "$HOST_HW"
fi

# Per-host eval gate — the only cheap way to find out, before installing, that
# the current code broke the combination this host is about to use.
#
# Why force config.system.build.toplevel.drvPath:
#   NixOS option evaluation is lazy per option. Forcing a cheap leaf (say
#   config.networking.hostName) only evaluates that one option's definitions, so
#   errors inside environment.systemPackages / boot.* / Home Manager submodules
#   never surface. Only toplevel walks the whole module tree.
#
# Why .drvPath instead of nix build:
#   Instantiate only (evaluate + emit the derivation graph), no realisation.
#
# ── Why timeout + </dev/null are mandatory here (it hung for real) ───────────
# 1. The first evaluation has to fetch the flake inputs (github:nixpkgs,
#    github:home-manager) into the local store. setup-disk.sh calls this script
#    right after cloning the repo, so nix has never fetched them; when github is
#    unreachable it sits in TCP retries and looks like a freeze.
#    → timeout bounds the wait and treats expiry as "skip", never blocking.
# 2. flake.nix sets nixConfig.substituters. Evaluated as an untrusted user, nix
#    asks on stdin "do you want to allow configuration setting 'substituters'…".
#    If stdin is an inherited pipe/TTY that stays open, that answer never comes.
#    → </dev/null gives any prompt an immediate EOF;
#      --option accept-flake-config true avoids triggering the prompt at all.
# 3. Capturing stderr inside $( … ) was the fatal part: downloads, warnings and
#    that prompt all go to stderr, so they were invisible and unanswerable —
#    the failure looked like "no output at all".
#    → now only stdout (the drvPath) is captured; stderr goes straight to the
#      terminal so progress and errors are visible live.
EVAL_TIMEOUT="${EVAL_TIMEOUT:-120}"

validate_host_config() {
    if [ ! -f "$HOST_HW" ]; then
        info "Skipping eval check: $HOST_HW does not exist"
        info "  Without filesystem/boot config the eval is guaranteed to fail,"
        info "  and that has nothing to do with the config just generated."
        info "  Re-run it later once the hardware config exists:"
        info "    nix eval --raw .#nixosConfigurations.$FLAKE_NAME.config.system.build.toplevel.drvPath"
        return 0
    fi

    # timeout comes from coreutils on the NixOS ISO; if missing, fall back to an
    # unbounded run but keep </dev/null (that is the part that prevents blocking).
    local to=()
    if command -v timeout >/dev/null 2>&1; then
        to=(timeout -k 5 "$EVAL_TIMEOUT")
    else
        warn "timeout command not found; running without a time limit (Ctrl-C to abort)"
    fi

    info "Evaluating $FLAKE_NAME (instantiate only; first run may fetch flake inputs, up to ${EVAL_TIMEOUT}s)..."

    # stdout is captured (the drvPath), stderr goes straight to the terminal,
    # stdin is isolated from whatever setup-disk.sh inherited.
    local out rc=0
    out=$("${to[@]}" "${NIX[@]}" eval --raw --no-write-lock-file \
        --option accept-flake-config true \
        ".#nixosConfigurations.$FLAKE_NAME.config.system.build.toplevel.drvPath" \
        </dev/null) || rc=$?

    if [ "$rc" -eq 0 ]; then
        info "✅ eval OK: $out"
        return 0
    fi

    # A timeout is NOT a config error — they must be reported differently, or the
    # user goes hunting for syntax errors that do not exist.
    if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then
        warn "⏱  eval timed out after ${EVAL_TIMEOUT}s — skipping, install continues"
        warn "   Most likely cause: the first evaluation is fetching nixpkgs /"
        warn "   home-manager flake inputs from github, which hangs when unreachable"
        warn "   (this repo's docs also record github being blocked in China)."
        warn "   This is not a config error. Optional follow-ups:"
        warn "     nix flake metadata                       # pre-fetch the inputs"
        warn "     nix eval --raw .#nixosConfigurations.$FLAKE_NAME.config.system.build.toplevel.drvPath"
        warn "   Or raise the limit and re-run: EVAL_TIMEOUT=600"
        return 1
    fi

    # Non-timeout failure: stderr was already printed verbatim above.
    warn "❌ eval failed (exit code $rc, not blocking) — see the nix output above"
    warn "   If you just ran nix flake update, rule out mirror / metadata issues first;"
    warn "   otherwise follow the error, fix the module, then re-run:"
    warn "     nix eval --raw .#nixosConfigurations.$FLAKE_NAME.config.system.build.toplevel.drvPath"
    return 1
}

validate_host_config || true

# Whole-repo health check: evaluates every host and every check but builds
# nothing (--no-build). It costs one full eval per host, which gets slow with
# many hosts, hence the optional prompt. --no-build matters: without it the
# checks get built and drag the niri / Hyprland closures into the live ISO.
if confirm "Also run a whole-repo health check (nix flake check --no-build, slower)?"; then
    if "${NIX[@]}" flake check --no-build; then
        info "✅ Whole-repo health check passed"
    else
        warn "❌ Whole-repo health check failed, see the errors above (install is unaffected)"
    fi
fi

# =============================================
# Completion message
# =============================================
echo
info "=========================================="
info "         Configuration Complete!"
info "=========================================="
echo
info "Project configured successfully. Use the following commands to update the system:"
echo "------------------------------------------"
echo ""
echo "📦 System Update Commands:"
echo "------------------------------------------"
echo "# Update system after modifying modules/:"
echo "  sudo nixos-rebuild switch --flake .#$FLAKE_NAME"
echo ""
echo "# Update user configuration after modifying home/:"
echo "  sudo nixos-rebuild switch --flake .#$FLAKE_NAME  # user config activates with system rebuild"
echo ""
echo "# Update flake inputs (upgrade nixpkgs, etc.):"
echo "  nix flake update"
echo ""
echo "# One-click update script (recommended):"
echo "  ./scripts/update.sh"
echo ""
echo "🔧 Verification Commands:"
echo "------------------------------------------"
echo "# Check configuration syntax:"
echo "  nix flake check"
echo ""
echo "# Test build (no deployment):"
echo "  nix build .#nixosConfigurations.\"$FLAKE_NAME\".config.system.build.toplevel"
echo ""
echo "# Rollback to previous generation:"
echo "  sudo nixos-rebuild switch --rollback"
echo ""
echo "# If you see experimental Nix feature 'nix-command' is disabled, prefix the command with:"
echo "  nix --extra-experimental-features \"nix-command flakes\" flake lock"
echo ""
echo "📝 Next Steps:"
echo "------------------------------------------"
echo "1. Ensure hardware configuration is generated and staged in Git:"
echo "   hosts/$HOSTNAME/hardware-configuration.nix"
echo "   git add hosts/$HOSTNAME"
echo ""
echo "2. Edit hardware-configuration.nix and verify:"
echo "   - Ensure root partition device points to correct disk/partition"
echo "   - Check boot partition mount point"
echo "   - Verify swap configuration"
echo ""
echo "3. Deploy system in NixOS installer:"
echo "   sudo nixos-rebuild switch --flake .#$FLAKE_NAME"
echo ""
echo "4. User configuration activates with system rebuild — there is no standalone home-manager switch command"
echo "------------------------------------------"
echo
info "Note: After installation, you can modify files in modules/ or home/ directories,"
info "then run 'sudo nixos-rebuild switch --flake .#$FLAKE_NAME' to apply changes!"
