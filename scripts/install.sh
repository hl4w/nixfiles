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
#      through inline heredoc concatenation.
#    - GPU auto-detection and host type diffs (desktop/laptop/server imports /
#      powerManagement / desktop block) are all hardcoded here. The repo's
#      templates/host-template/configuration.nix is **pure reference
#      documentation** (for people creating a host by hand); this script
#      neither reads nor depends on it.
#    - When you change type-diff logic, you must **manually sync** the comment
#      blocks in templates/host-template/configuration.nix — a stale template
#      misleads anyone creating a host by hand.
#
# 2. This script **never modifies tracked files**.
#    - Only writes hosts/$HOSTNAME/configuration.nix (new directory)
#    - Only writes home/hosts/$HOSTNAME.nix (new file)
#    - Never runs sed / flock / git checkout on tracked files (flake.nix /
#      hosts/common / home/common / modules, etc.)
#    - flake.nix auto-discovers new hosts via builtins.readDir ./hosts, so no
#      edit is needed
#
# 3. git_track only adds the two freshly generated paths (plus the optional
#    hardware-configuration.nix). It never runs `git add .` and never adds
#    flake.nix.
# =============================================

# Explicitly enable flakes / nix-command
# The installer ISO (or a system that has not enabled flakes yet) usually lacks
# these experimental features in nix.conf, so `nix flake` and
# `nixos-install --flake` fail with this error:
#   experimental Nix feature 'nix-command' is disabled
# Every nix invocation in this script goes through this array, so the target's
# nix.conf does not matter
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

# ── Weak-network hardening + optional input override ────────────────
# 1) Relax download timeouts: a flake input (e.g. wowtype's github tarball)
#    almost always fails on a weak network with the default 15s connect
#    timeout, showing up as 5 retries followed by an eval error.
NIX+=(--option connect-timeout 60 --option download-attempts 5)

# 2) WOWTYPE_SRC=/path: replace the `wowtype` flake input with local sources.
#    Flake inputs are keyed by narHash -- curling the tar.gz to disk does NOT
#    make nix use it; only --override-input path: does (common for offline or
#    intranet installs). The directory must be the wowtype repo root (it holds
#    flake.nix).
if [ -n "${WOWTYPE_SRC:-}" ]; then
    if [ ! -f "$WOWTYPE_SRC/flake.nix" ]; then
        error "WOWTYPE_SRC=$WOWTYPE_SRC is not a wowtype source root (no flake.nix)"
    fi
    info "Using local wowtype sources to override the flake input: $WOWTYPE_SRC"
    NIX+=(--override-input wowtype "path:$WOWTYPE_SRC")
fi

# 3) NIXFILES_QUIET_HINTS=true: suppress the completion cheat-sheet at the end of
#    this script. setup-disk.sh sets it because it prints its own next steps for
#    the Live ISO (nixos-install + reboot); the two lists would contradict.
#    Read with a default so an unset variable stays silent.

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
    echo "  -R, --cache-region  Binary cache tier: cn/global (default cn)"
    echo "                        global = keep only the official cache.nixos.org (abroad / corporate network)"
    echo "  -L, --locale        Target system language: en_US/zh_CN (default en_US)"
    echo "                        zh_CN = Chinese locale + CJK fonts + fcitx5 input method"
    echo "                        Does not change this script's own prompt language"
    echo "  -Z, --timezone      Target system time zone, e.g. Europe/Berlin (default: current environment's zone)"
    echo "                        List the valid names with: timedatectl list-timezones"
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
# Binary cache tier: cn (default, USTC + Tsinghua + official) / global (official only).
# Only affects newly generated host configs; see the injection in host-config.sh and
# the nixfiles.cache.region option in modules/system/default.nix.
CACHE_REGION="cn"
# Target system language / time zone. Empty = not decided yet: the interactive
# path prompts, -y falls back to the defaults below (en_US, and whatever zone the
# running environment is in — UTC on the Live ISO). Only affects the generated
# host config; see nixfiles.locale / time.timeZone in modules/system/default.nix.
LOCALE=""
TIMEZONE=""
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
        -R|--cache-region)
            [ -n "${2:-}" ] || error "Option $1 requires a tier argument (cn/global)"
            case "$2" in
                cn|global) CACHE_REGION="$2" ;;
                *) error "Invalid cache region: $2 (expected cn or global)" ;;
            esac
            shift 2
            ;;
        -L|--locale)
            [ -n "${2:-}" ] || error "Option $1 requires an argument (en_US/zh_CN)"
            case "$2" in
                en_US|zh_CN) LOCALE="$2" ;;
                *) error "Invalid locale: $2 (expected en_US or zh_CN)" ;;
            esac
            shift 2
            ;;
        -Z|--timezone)
            [ -n "${2:-}" ] || error "Option $1 requires a time zone argument (e.g. Europe/Berlin)"
            TIMEZONE="$2"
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
# repository root. Running from another directory (e.g. sudo
# /path/to/scripts/install.sh) writes host config to the wrong place and
# makes host-entry insertion fail, which ultimately surfaces as
# "does not provide attribute 'nixosConfigurations.<host>'"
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

# Shared host-config generation code — templates live in
# scripts/lib/host-config.sh, shared by both entry points so the two cannot
# drift apart.
HOST_CONFIG_LIB="$SCRIPT_DIR/lib/host-config.sh"
[ -f "$HOST_CONFIG_LIB" ] || error "Missing shared library: $HOST_CONFIG_LIB"
# shellcheck source=lib/host-config.sh
source "$HOST_CONFIG_LIB"

# Non-interactive mode: fail fast on missing required arguments instead of blocking on prompts
if [ "$NON_INTERACTIVE" = "true" ]; then
    [ -n "$USERNAME" ] || error "Non-interactive mode requires -U/--username"
    [ -n "$HOSTNAME" ] || error "Non-interactive mode requires -H/--hostname"
    [ -n "$FLAKE_NAME" ] || FLAKE_NAME="$HOSTNAME"
    [ -n "$GIT_USERNAME" ] || GIT_USERNAME="$USERNAME"
    [ -n "$GIT_EMAIL" ] || GIT_EMAIL="$USERNAME@example.com"
    # Pre-built host (e.g. demo): desktop.windowManager/shell are already
    # written in the repo. In -y mode SKIP_CONFIG_GEN=true, so
    # HOST_TYPE_NAME/WM/SHELL/POLKIT are unused and need not be passed via the
    # CLI; explicit -T/-W/-S values are still honoured (the -f overwrite case).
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

# Determine whether this creates a new host or updates an existing one
# - New: hosts/$HOSTNAME/configuration.nix is missing → a password is mandatory
#   (an empty password means no login)
# - Update: the file exists (the user runs install.sh to upgrade an existing
#   system) → the password is optional; nixos-rebuild never overwrites the
#   password field already present in /etc/shadow
# - Pre-built: the file exists and carries a non-empty password = "..." →
#   reuse the preset password and skip the prompt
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

# Check whether the target host configuration.nix carries a preset password
# (non-null, non-empty)
# Contract: found → echo the value and return 0; not found (no file / no
# password line / password = null) → echo nothing and return 1. Callers must
# rely on the exit status only — an empty output must never be read as "preset
# password found", or a brand-new host is mistaken for a pre-built one, the
# mandatory password is skipped and the generated config ends up with
# password = null.
detect_preset_password() {
    local cfg="hosts/$HOSTNAME/configuration.nix"
    [ -f "$cfg" ] || return 1
    local line
    line=$(grep -E '^[[:space:]]*password[[:space:]]*=' "$cfg" | head -1) || true
    [ -n "$line" ] || return 1
    local pwd
    pwd=$(printf '%s\n' "$line" | sed -n 's/.*password[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p')
    [ -n "$pwd" ] || return 1
    printf '%s\n' "$pwd"
}

# Initial login password
# Priority: CLI -Q flag > preset password (hosts/$HOSTNAME/configuration.nix) >
# interactive prompt
# - New host: empty password → error (install.sh generates the config and
#   nixos-install writes it into shadow; an empty password locks out SDDM/tty)
# - Update host: empty password → write password = null (NixOS rebuild leaves
#   shadow untouched)
# - Pre-built host: a non-empty password = "xxx" is detected → reused
#   automatically, prompt skipped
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

# Linux username rule (relaxed, uppercase allowed): letters/digits/underscores/
# hyphens, first char must be a letter or underscore
# NixOS 26.05 uses a Perl script (update-users-groups.pl) that writes
# /etc/passwd directly, bypassing the USER_REGEX restriction in the
# useradd/adduser binaries — uppercase usernames work just as well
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

# Flake configuration name validation: as a sub-key of nixosConfigurations, the
# first character may only be a letter or digit, and the following characters
# only letters/digits/underscores/hyphens (uppercase allowed — nix attribute
# names fully support it)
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

# =============================================
# Target system language / time zone
#
# Scope: the *installed* system only. This script's own prompts stay English
# (install_cn.sh stays Chinese) — the two are independent, which is why the
# option is called "target system language" everywhere in the UI.
#
# Priority: CLI flag (-L/-Z) > interactive prompt > existing value > default
#   existing locale  = whatever hosts/$HOSTNAME/configuration.nix already says,
#                      so a re-run without -L never flips zh_CN back to en_US
#                      (this is exactly the -f rewrite case)
#   existing zone    = the same rule for time.timeZone, so -f without -Z does
#                      not move the machine back to the environment's zone
#   default locale   = en_US (a fresh install with no choice is English)
#   default timezone = this environment's zone (UTC on the Live ISO)
#
# Pre-built host (config exists, no -f): the config will not be rewritten, so
# asking would be a lie — use the value already in the file (or the default) and
# let the later warn block print the exact lines to add by hand.
# =============================================
# What the caller actually asked for, before any default is filled in. The
# warn block further down only speaks up about explicitly requested values —
# nagging "add nixfiles.locale = \"en_US\";" to someone who never asked would be
# noise.
LOCALE_REQUESTED="$LOCALE"
TIMEZONE_REQUESTED="$TIMEZONE"

# Value already written in this host's configuration.nix, if any. Inherited by
# every fallback below instead of hardcoding en_US: -f rewrites that file, and a
# re-run without -L must not turn a zh_CN machine into an English one. A new host
# has no file yet, so an empty result is normal — the helper returns 1 there and
# `|| true` keeps `set -e` quiet.
LOCALE_EXISTING="$(host_config_detect_locale "hosts/$HOSTNAME/configuration.nix" || true)"
# Same for the zone: explicit -Z > value already in the file > this environment's
# zone > UTC. Without this, -f would reset a machine sitting in Asia/Shanghai to
# the Live ISO's UTC merely because -Z was omitted.
TIMEZONE_EXISTING="$(host_config_detect_timezone "hosts/$HOSTNAME/configuration.nix" || true)"

if [ "$PREBUILT_HOST" = "true" ] && [ -z "$LOCALE" ] && [ -z "$TIMEZONE" ]; then
    # Never written back, only shown in the summary below: keep it truthful.
    LOCALE="${LOCALE_EXISTING:-en_US}"
    TIMEZONE="${TIMEZONE_EXISTING:-$(host_config_detect_env_timezone)}"
    # A pre-built host config is not rewritten, so a bad detected zone must not
    # abort the run: fall back to UTC. The warn block below prints the line to
    # add when the file has no time.timeZone of its own.
    host_config_valid_timezone "$TIMEZONE" || TIMEZONE="UTC"
    info "Pre-built host detected: its configuration is not rewritten, so target language / time zone are not asked"
else
    if [ -z "$LOCALE" ]; then
        if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
            LOCALE="${LOCALE_EXISTING:-en_US}"
            if [ -n "$LOCALE_EXISTING" ]; then
                info "Target system language not specified, keeping the existing value: $LOCALE"
            else
                info "Target system language not specified, using default: en_US"
            fi
        else
            echo
            info "Select the target system language (does not change this script's own prompts):"
            if [ "$LOCALE_EXISTING" = "zh_CN" ]; then
                echo "  1) English (en_US)"
                echo "  2) Simplified Chinese (zh_CN: Chinese locale + CJK fonts + fcitx5 input method) (current value)"
            else
                echo "  1) English (en_US, default)"
                echo "  2) Simplified Chinese (zh_CN: Chinese locale + CJK fonts + fcitx5 input method)"
            fi
            read -p "Enter choice (1/2, default ${LOCALE_EXISTING:-en_US}): " -e LOCALE_CHOICE
            case "$LOCALE_CHOICE" in
                2|zh_CN) LOCALE="zh_CN" ;;
                1|en_US) LOCALE="en_US" ;;
                # Empty / unrecognised input keeps whatever the file already has.
                *) LOCALE="${LOCALE_EXISTING:-en_US}" ;;
            esac
        fi
    fi

    if [ -z "$TIMEZONE" ]; then
        if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
            if [ -n "$TIMEZONE_EXISTING" ]; then
                TIMEZONE="$TIMEZONE_EXISTING"
                info "Time zone not specified, keeping the existing value: $TIMEZONE"
            else
                TIMEZONE="$(host_config_detect_env_timezone)"
                info "Time zone not specified, using this environment's zone: $TIMEZONE"
            fi
        else
            TIMEZONE="$(host_config_prompt_timezone "$TIMEZONE_EXISTING")"
        fi
    fi
fi

case "$LOCALE" in
    en_US|zh_CN) ;;
    *) error "Invalid locale: $LOCALE (expected en_US or zh_CN)" ;;
esac

# Validate here rather than at nixos-rebuild time: a typo like "Asia/Shangai"
# would otherwise only surface as a missing /etc/localtime target after install.
if ! host_config_valid_timezone "$TIMEZONE"; then
    error "Invalid time zone: $TIMEZONE (list the valid names with: timedatectl list-timezones)"
fi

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
echo "Target locale:   $LOCALE"
echo "Target timezone: $TIMEZONE"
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

# Password needs extra escaping for double quotes and backslashes, because the
# Nix string literal wraps the value in double quotes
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

# The existing config is not rewritten (SKIP_CONFIG_GEN=true), so the password
# given in this run has nowhere to go. Refuse explicitly instead of dropping it
# silently: a dropped password leaves the account locked to "!" in shadow, and
# the install stage stays silent about it.
# The only allowed case is a preset password in the config that equals the
# password given here (pre-built hosts such as demo). Erroring beats writing
# into an existing config: this script must never modify tracked files, and the
# config has two possible syntaxes, so a sed insertion can silently land in the
# wrong place.
if [ "$SKIP_CONFIG_GEN" = "true" ]; then
    EXISTING_PASSWORD="$(detect_preset_password || true)"
    if [ -n "$INITIAL_PASSWORD" ] && [ "$INITIAL_PASSWORD" != "$EXISTING_PASSWORD" ]; then
        error "Host $HOSTNAME already has a configuration that will not be rewritten, so the password given here cannot reach hosts/$HOSTNAME/configuration.nix; rerun with -f/--force, edit that file directly, or run passwd after installation"
    fi
fi

# Same reasoning for --cache-region: its only landing spot is a newly generated
# configuration.nix. When the host config exists and -f was not given we never
# touch the file (contract: no editing tracked files), but we must print the exact
# line to add, otherwise the user assumes the tier took effect.
if [ "$SKIP_CONFIG_GEN" = "true" ] && [ "$CACHE_REGION" = "global" ]; then
    warn "Host $HOSTNAME keeps its existing configuration, so --cache-region=global was not written"
    warn "  To use the global tier, add this line to hosts/$HOSTNAME/configuration.nix:"
    warn "    nixfiles.cache.region = \"global\";"
fi

# Same for --locale / --timezone: the only landing spot is a newly generated
# configuration.nix. Detect the option by name (not by value) — the existing
# file is authoritative, we only speak up when the line is entirely absent.
if [ "$SKIP_CONFIG_GEN" = "true" ]; then
    if [ -n "$LOCALE_REQUESTED" ] \
        && ! grep -qE '^[[:space:]]*nixfiles\.locale[[:space:]]*=' "hosts/$HOSTNAME/configuration.nix"; then
        warn "Host $HOSTNAME keeps its existing configuration, so --locale=$LOCALE_REQUESTED was not written"
        warn "  Its language now follows the module default (en_US). To use $LOCALE_REQUESTED, add:"
        warn "    nixfiles.locale = \"$LOCALE_REQUESTED\";"
    fi
    if [ -n "$TIMEZONE_REQUESTED" ] \
        && ! grep -qE '^[[:space:]]*time\.timeZone[[:space:]]*=' "hosts/$HOSTNAME/configuration.nix"; then
        warn "Host $HOSTNAME keeps its existing configuration, so --timezone=$TIMEZONE_REQUESTED was not written"
        warn "  Without a line of its own it falls back to UTC. To use $TIMEZONE_REQUESTED, add:"
        warn "    time.timeZone = \"$TIMEZONE_REQUESTED\";"
    fi
fi

# =============================================
# Generate host configuration.nix
# =============================================
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
host_config_write_files
# Hard check: the freshly generated config must carry a non-empty password. Without it
# nixos-install locks the account to "!", which only shows up as "cannot log in after
# installation" — stop here instead.
grep -qE '^[[:space:]]*password[[:space:]]*=[[:space:]]*"[^"]+"' "hosts/$HOSTNAME/configuration.nix" \
    || error "Generated hosts/$HOSTNAME/configuration.nix has no valid password, aborting (otherwise the installed system cannot log in)"
fi  # SKIP_CONFIG_GEN — skip configuration.nix + home config generation

# =============================================
# Git stage — only the newly-generated host files
# Hardware config is user-generated per-machine and not committed automatically
# flake.nix auto-discovers hosts via builtins.readDir; install.sh must not touch it
# =============================================
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
    host_config_git_track
fi

# =============================================
# Generate hardware configuration
# =============================================
echo
host_config_generate_hardware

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
#    right after cloning the repo, so nix has never fetched them yet; when github
#    is unreachable it sits in TCP retries, which looks like a freeze.
#    → timeout bounds the wait, and an expired run counts as "skip", so the
#      install never dies here.
# 2. flake.nix sets nixConfig (now only experimental-features). Evaluated as an
#    untrusted user, nix asks on stdin "do you want to allow configuration
#    setting 'experimental-features'…".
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

# Host-scoped health check: builds only the checks whose attribute name starts
# with "<host>-".
#
# Why not `nix flake check` any more:
#   it evaluates every nixosConfigurations entry and walks every
#   checks.<system>.* -- one eval plus one validation per host. The install gate
#   only has to answer "is this host's config still sound?", so the scope is
#   narrowed to this host; whole-repo checking stays a manual command (see the
#   completion hints).
#
# Why list the attribute names instead of hardcoding "<host>-niri-config":
#   lib/checks dispatches by desktop.windowManager and server hosts produce no
#   check at all, so the script must not assume the combination. Names come from
#   a pure attrNames projection, which triggers no build.
#
# Failure policy: nothing in here may abort the install (set -e) -- every nix
#   call is captured with `|| rc=$?`, and "no matching check" is reported
#   explicitly instead of silently counting as a pass. The check is a helpful
#   gate, not a requirement: a failed name listing or a failed check only warns,
#   and the call site's `|| true` keeps nixos-install running.
#
# Cost: building this host's checks pulls the niri / Hyprland closures into the
#   live ISO (that is exactly what --no-build used to avoid), so it stays behind
#   an optional prompt.
validate_host_checks() {
    local to=()
    if command -v timeout >/dev/null 2>&1; then
        to=(timeout -k 5 "$EVAL_TIMEOUT")
    else
        warn "timeout command not found; running without a time limit (Ctrl-C to abort)"
    fi

    info "Listing checks.x86_64-linux attribute names (pure eval, nothing built)..."
    local names rc=0
    names=$("${to[@]}" "${NIX[@]}" eval --json --no-write-lock-file \
        --option accept-flake-config true \
        ".#checks.x86_64-linux" --apply builtins.attrNames \
        </dev/null) || rc=$?
    if [ "$rc" -ne 0 ]; then
        warn "❌ Could not list checks (exit code $rc) -- skipped, install continues (not blocking)"
        warn "   Re-run manually: nix eval --json .#checks.x86_64-linux --apply builtins.attrNames"
        return 1
    fi

    # Names look like <host>-niri-config / <host>-hyprland-config / cache-sources-sync.
    # Keep only this host's -- cache-sources-sync is host-independent and not part
    # of the install gate.
    local matched=() name
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        case "$name" in
            "$FLAKE_NAME"-*) matched+=("$name") ;;
        esac
    done < <(printf '%s' "$names" | grep -oE '"[^"]*"' | tr -d '"')

    if [ "${#matched[@]}" -eq 0 ]; then
        warn "Host $FLAKE_NAME has no matching check; skipping the host-scoped check"
        warn "  This is neither a pass nor a failure: server hosts produce no desktop-config check."
        warn "  For whole-repo coverage run manually: nix flake check --no-build"
        return 0
    fi

    info "Checking only host $FLAKE_NAME (${#matched[@]} check(s)): ${matched[*]}"
    local failed=0 name
    for name in "${matched[@]}"; do
        if "${NIX[@]}" build --no-link \
            --option accept-flake-config true \
            ".#checks.x86_64-linux.$name" </dev/null; then
            info "✅ check passed: $name"
        else
            warn "❌ check failed: $name (see the nix output above; install is unaffected)"
            failed=$((failed + 1))
        fi
    done
    [ "$failed" -eq 0 ]
}

if confirm "Also run a host-scoped health check (builds only $FLAKE_NAME's checks, slower)?"; then
    validate_host_checks || true
fi

# Skipped when setup-disk.sh calls us (it prints its own next steps); a direct
# `install.sh` run still prints the whole block.
if [ "${NIXFILES_QUIET_HINTS:-false}" != "true" ]; then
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
echo "# Check configuration syntax (eval only, builds no checks):"
echo "  nix flake check --no-build"
echo ""
echo "# ^ whole-repo: evaluates every host. Run it after changing shared modules"
echo "#   (hosts/common/, modules/) or before a release; slower with many hosts, so"
echo "#   the install flow never does the full sweep."
echo ""
echo "# Check only this host's checks (the optional step install.sh can run):"
echo "  nix eval --json .#checks.x86_64-linux --apply builtins.attrNames"
echo "  nix build --no-link .#checks.x86_64-linux.<host>-niri-config"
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
fi  # NIXFILES_QUIET_HINTS
