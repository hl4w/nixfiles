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
    echo "  -G, --git-user      Specify Git username"
    echo "  -E, --git-email     Specify Git email"
    echo "  -T, --host-type     Specify host type: desktop/laptop/server"
    echo "  -W, --wm            Specify window manager: hyprland/niri (desktop/laptop only)"
    echo "  -S, --shell         Specify desktop shell: dms/noctalia (desktop/laptop only)"
    echo "  -P, --polkit-agent  Specify polkit agent: kde/hyprland (desktop/laptop only, default kde)"
    echo "  -N, --name          Specify flake configuration name (default: hostname)"
    echo
    echo "Examples:"
    echo "  $0 -y -U john -H my-desktop -N my-desktop-config -T desktop -W hyprland -S dms -P kde"
    exit 0
}

# Defaults
USERNAME=""
HOSTNAME=""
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
    [ -n "$HOST_TYPE_NAME" ] || error "Non-interactive mode requires -T/--host-type"
    [ -n "$FLAKE_NAME" ] || FLAKE_NAME="$HOSTNAME"
    [ -n "$GIT_USERNAME" ] || GIT_USERNAME="$USERNAME"
    [ -n "$GIT_EMAIL" ] || GIT_EMAIL="$USERNAME@example.com"
    if [ "$HOST_TYPE_NAME" != "server" ]; then
        [ -n "$WINDOW_MANAGER" ] || error "Non-interactive mode requires -W/--wm"
        [ -n "$DESKTOP_SHELL" ] || error "Non-interactive mode requires -S/--shell"
        [ -n "$POLKIT_AGENT" ] || POLKIT_AGENT="kde"
    fi
else
    # Interactive input (if not provided via arguments)
    info "Please enter the following configuration:"
    echo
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
        echo "  1) Hyprland (dynamic tiling, recommended)"
        echo "  2) Niri (modern tiling, good for laptops)"
        read -p "Enter choice (1/2): " -e WM_CHOICE
        case $WM_CHOICE in
            1)
                WINDOW_MANAGER="hyprland"
                ;;
            2)
                WINDOW_MANAGER="niri"
                ;;
            *)
                error "Invalid selection"
                ;;
        esac
    fi

    if [ -z "$DESKTOP_SHELL" ]; then
        echo
        info "Select desktop shell:"
        echo "  1) DMS-Shell (lightweight display manager shell)"
        echo "  2) Noctalia-Shell (modern desktop integration shell)"
        read -p "Enter choice (1/2): " -e SHELL_CHOICE
        case $SHELL_CHOICE in
            1)
                DESKTOP_SHELL="dms"
                ;;
            2)
                DESKTOP_SHELL="noctalia"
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

echo
info "Configuration Summary:"
echo "------------------------------------------"
echo "Username:        $USERNAME"
echo "Hostname:        $HOSTNAME"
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
unset -f _escape_nix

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
    # Import WM-specific configuration + WM theme colors based on selection
    case $WINDOW_MANAGER in
        hyprland)
            echo "    ../common/hyprland.nix" >> "home/hosts/$HOSTNAME.nix"
            echo "    ../common/theme-hyprland.nix" >> "home/hosts/$HOSTNAME.nix"
            ;;
        niri)
            echo "    ../common/niri.nix" >> "home/hosts/$HOSTNAME.nix"
            echo "    ../common/theme-niri.nix" >> "home/hosts/$HOSTNAME.nix"
            ;;
    esac
    # Shell-specific autostart module
    # DMS: auto-started by systemd user service from programs.dms-shell.enable,
    #      no extra module needed; Noctalia: XDG autostart only, import explicitly
    case $DESKTOP_SHELL in
        noctalia)
            echo "    ../common/shell-noctalia-autostart.nix" >> "home/hosts/$HOSTNAME.nix"
            ;;
    esac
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
if confirm "Verify configuration correctness?"; then
    info "Verifying flake configuration..."
    # Safety net: stage every generated file to avoid "Path ... is not tracked by Git"
    git_track "hosts/$HOSTNAME/configuration.nix" "home/hosts/$HOSTNAME.nix"
    if [ -f "hosts/$HOSTNAME/hardware-configuration.nix" ]; then
        git_track "hosts/$HOSTNAME/hardware-configuration.nix"
    fi
    if "${NIX[@]}" flake check; then
        info "✅ Flake configuration verified successfully"
    else
        warn "❌ Flake configuration verification failed, please check error messages"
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
