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

# Design contract (read before modifying):
# 1. Sole implementation of "new host generation": it generates
#    hosts/<hostname>/configuration.nix + home/hosts/<hostname>.nix, and its GPU
#    detection / host-type diffs are hardcoded here. templates/host-template/
#    configuration.nix is reference documentation only -- nothing reads it, so keep
#    both in sync by hand when the type diffs change.
# 2. Never rewrites a whole tracked file: it writes only hosts/$HOSTNAME/
#    configuration.nix and home/hosts/$HOSTNAME.nix, and never runs sed / flock /
#    git checkout on flake.nix / hosts/common / home/common / modules. flake.nix
#    discovers hosts via builtins.readDir, so it needs no edit.
# 3. The one exception is the per-option patch in update mode: press Enter on every
#    prompt and nothing changes (see patch_host_options).
# 4. git_track adds only the generated paths, never `git add .` and never flake.nix.
#    Side effect: in update mode the patched config is tracked, so the run leaves a
#    pending change in the index.

# The installer ISO usually lacks flakes / nix-command in nix.conf, which makes
# `nix flake` and `nixos-install --flake` fail with "experimental Nix feature
# 'nix-command' is disabled". Every nix call goes through this array, so the
# target's nix.conf does not matter.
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

# Weak-network hardening: a flake input (e.g. wowtype's github tarball) fails on
# the default 15s connect timeout, showing up as 5 retries then an eval error.
NIX+=(--option connect-timeout 60 --option download-attempts 5)

# WOWTYPE_SRC=/path swaps the `wowtype` flake input for local sources. Inputs are
# keyed by narHash, so curling the tarball to disk does NOT make nix use it -- only
# --override-input path: does (offline / intranet installs). The directory must be
# the wowtype repo root (it holds flake.nix).
if [ -n "${WOWTYPE_SRC:-}" ]; then
    if [ ! -f "$WOWTYPE_SRC/flake.nix" ]; then
        error "WOWTYPE_SRC=$WOWTYPE_SRC is not a wowtype source root (no flake.nix)"
    fi
    info "Using local wowtype sources to override the flake input: $WOWTYPE_SRC"
    NIX+=(--override-input wowtype "path:$WOWTYPE_SRC")
fi

# NIXFILES_QUIET_HINTS=true silences the completion cheat-sheet: setup-disk.sh
# prints its own next steps for the Live ISO and the two lists would contradict.

# Marker written into hosts/<host>/ before generation and removed on success. A host
# that still carries it was interrupted mid-generation, so the next run re-asks
# everything instead of trusting a half-written file (see HOST_EXISTS below).
INSTALL_MARKER_NAME=".install-incomplete"

# Nix sees only tracked files for git-type flakes; an untracked path fails with
# "Path '...' in the repository is not tracked by Git".
git_track() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
    local path
    for path in "$@"; do
        if [ -e "$path" ]; then
            git add -- "$path" 2>/dev/null || true
        fi
    done
    # hosts/<host>/.install-incomplete is local bookkeeping, not part of the
    # flake: `git add hosts/<host>` would otherwise stage the dotfile together
    # with the config and commit it into every generated host.
    git rm --cached --ignore-unmatch -q -- "hosts/$HOSTNAME/$INSTALL_MARKER_NAME" 2>/dev/null || true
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
    echo "  --reconfigure       Ignore the existing hosts/<host>/ config: ask every question"
    echo "                        again and regenerate it (the old directory is backed up first)"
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
    echo "                        zh_CN = Chinese system + Fcitx5 (WowType) Chinese input method"
    echo "                        en_US = English system, no input method"
    echo "                        Does not change this script's own prompt language"
    echo "  -Z, --timezone      Target system time zone, e.g. Europe/Berlin (default: current environment's zone)"
    echo "                        List the valid names with: timedatectl list-timezones"
    echo
    echo "Update mode (config exists, no -f/--reconfigure): window manager / shell / polkit /"
    echo "target language / time zone are still asked one by one, defaulting to the value in the"
    echo "config file — press Enter to keep it. Only the options you change are written back;"
    echo "the file is never rewritten as a whole; -y keeps the values and writes nothing; host type is inferred only — use --reconfigure or -T."
    echo
    echo "Examples:"
    echo "  $0 -y -U john -H my-desktop -N my-desktop-config -T desktop -W niri -S noctalia -P kde"
    exit 0
}

USERNAME=""
HOSTNAME=""
INITIAL_PASSWORD=""
FLAKE_NAME=""
FORCE_OVERWRITE="false"
# Regenerate the existing host config (backup first); unlike -f it also re-opens the
# prompts a pre-built host would skip.
RECONFIGURE="false"
GIT_USERNAME=""
GIT_EMAIL=""
HOST_TYPE_NAME=""
WINDOW_MANAGER=""
DESKTOP_SHELL=""
POLKIT_AGENT=""
NON_INTERACTIVE="false"
# Binary cache tier: cn (USTC + Tsinghua + official) / global (official only).
# Only affects newly generated host configs (nixfiles.cache.region in modules/system).
CACHE_REGION="cn"
# Empty = not decided yet: the interactive path prompts, -y keeps the defaults below.
# Only affects the generated host config (nixfiles.locale / time.timeZone).
LOCALE=""
TIMEZONE=""
# Defaults to false so it is never uninitialized
POWER_MANAGEMENT="false"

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
        --reconfigure)
            RECONFIGURE="true"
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

# Every path below is relative to the repository root. Running from elsewhere (e.g.
# sudo /path/to/scripts/install.sh) writes the host config to the wrong place and
# surfaces as "does not provide attribute 'nixosConfigurations.<host>'".
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." >/dev/null 2>&1 && pwd)"
if [ -z "$REPO_ROOT" ] || [ ! -d "$REPO_ROOT" ]; then
    error "Unable to locate the script directory: ${SCRIPT_DIR:-unknown}"
fi
cd "$REPO_ROOT" || error "Unable to cd into the repository root: $REPO_ROOT"
info "Working directory: $REPO_ROOT"

if [ ! -f flake.nix ] || [ ! -d hosts ] || [ ! -d home ]; then
    error "Incomplete repository layout (missing flake.nix / hosts / home): $REPO_ROOT"
fi

# Shared by both entry points (install.sh / install_cn.sh) so they cannot drift.
HOST_CONFIG_LIB="$SCRIPT_DIR/lib/host-config.sh"
[ -f "$HOST_CONFIG_LIB" ] || error "Missing shared library: $HOST_CONFIG_LIB"
# shellcheck source=lib/host-config.sh
source "$HOST_CONFIG_LIB"

# -y: fail fast on missing arguments instead of blocking on a prompt
if [ "$NON_INTERACTIVE" = "true" ]; then
    [ -n "$USERNAME" ] || error "Non-interactive mode requires -U/--username"
    [ -n "$HOSTNAME" ] || error "Non-interactive mode requires -H/--hostname"
    [ -n "$FLAKE_NAME" ] || FLAKE_NAME="$HOSTNAME"
    [ -n "$GIT_USERNAME" ] || GIT_USERNAME="$USERNAME"
    [ -n "$GIT_EMAIL" ] || GIT_EMAIL="$USERNAME@example.com"
    # Update mode: omitted desktop options / host type keep their current values
    # and nothing is patched; explicit -T/-W/-S/-P still go into the patch.
    # --reconfigure and an unfinished install regenerate, so they need them.
    if [ -d "hosts/$HOSTNAME" ] && [ "$FORCE_OVERWRITE" != "true" ] \
        && [ "$RECONFIGURE" != "true" ] \
        && [ ! -f "hosts/$HOSTNAME/$INSTALL_MARKER_NAME" ]; then
        # Deliberately no pre-fill of HOST_TYPE_NAME / POLKIT_AGENT: they are
        # detected from the config below, and pre-filling would make the summary
        # print a guessed desktop / kde.
        :
    else
        [ -n "$HOST_TYPE_NAME" ] || error "Non-interactive mode requires -T/--host-type"
        if [ "$HOST_TYPE_NAME" != "server" ]; then
            [ -n "$WINDOW_MANAGER" ] || error "Non-interactive mode requires -W/--wm"
            [ -n "$DESKTOP_SHELL" ] || error "Non-interactive mode requires -S/--shell"
            # Only a host with a desktop config carries this option: a server does not
            # import modules/desktops/desktop.nix, so a default would print a value that
            # never exists (and fail eval with "option does not exist").
            [ -n "$POLKIT_AGENT" ] || POLKIT_AGENT="kde"
        fi
    fi
else
    info "Please enter the following configuration:"
    echo
fi

# Asked before the host detection below: every check there reads $HOSTNAME, and an
# early mix-up would make an existing host look new and -Q silently lose its landing
# spot.
if [ -z "$USERNAME" ]; then
    read -p "Username: " -e USERNAME
    if [ -z "$USERNAME" ]; then
        error "Username cannot be empty"
    fi
fi

# Relaxed rule, uppercase allowed: NixOS 26.05's update-users-groups.pl writes
# /etc/passwd directly, bypassing the USER_REGEX check in useradd/adduser.
if ! [[ "$USERNAME" =~ ^[A-Za-z_][A-Za-z0-9_-]*$ ]]; then
    error "Username '$USERNAME' may only contain letters, digits, underscores and hyphens, and must start with a letter or underscore"
fi

if [ -z "$HOSTNAME" ]; then
    read -p "Hostname: " -e HOSTNAME
    if [ -z "$HOSTNAME" ]; then
        error "Hostname cannot be empty"
    fi
fi

# Relaxed RFC 952: uppercase is allowed (kernel and hostnamectl accept it)
if ! [[ "$HOSTNAME" =~ ^[A-Za-z0-9-]+$ ]]; then
    error "Hostname '$HOSTNAME' may only contain letters, digits, and hyphens"
fi

# New vs. existing host:
# - New (no configuration.nix): the password is mandatory -- an empty one locks out
#   SDDM/tty.
# - Update (file exists): the password is optional; nixos-rebuild never overwrites
#   the field already present in /etc/shadow.
# - Pre-built (file carries password = "..."): reuse it and skip the prompt.
# - Unfinished (.install-incomplete still present): a previous run was interrupted,
#   so the file may miss the password line / closing brace / home/hosts/<host>.nix
#   and must not be treated as "already installed".
HOST_EXISTS=0
INSTALL_INCOMPLETE="false"
if [ -f "hosts/$HOSTNAME/configuration.nix" ]; then
    HOST_EXISTS=1
    if [ -f "hosts/$HOSTNAME/$INSTALL_MARKER_NAME" ]; then
        INSTALL_INCOMPLETE="true"
        warn "Host $HOSTNAME has a configuration left by an unfinished install — it will be regenerated (old files are backed up first)"
    elif [ "$RECONFIGURE" = "true" ]; then
        info "Reconfiguring host $HOSTNAME (--reconfigure): old config is backed up, everything is asked again"
    else
        info "Existing host config detected — update mode: every option is still asked, Enter keeps the current value, only changed options are written back"
    fi
else
    info "New host configuration"
fi

# --reconfigure and an unfinished install both regenerate: from here on they act like
# a new host -- the password becomes mandatory, otherwise the rewritten file ends up
# with password = null and fails the hard check.
if [ "$RECONFIGURE" = "true" ] || [ "$INSTALL_INCOMPLETE" = "true" ]; then
    HOST_EXISTS=0
fi

# True = the config exists and is not rewritten this run. It does not mean "skip the
# prompts": update mode asks everything too, defaulting to the file's values.
PREBUILT_HOST="false"
if [ "$HOST_EXISTS" -eq 1 ] && [ "$FORCE_OVERWRITE" != "true" ]; then
    PREBUILT_HOST="true"
fi

# Contract: found -> print the value and return 0; otherwise (no file / no password
# line / password = null) -> print nothing and return 1. Callers must use the exit
# status only: reading empty output as "found" would mistake a new host for a
# pre-built one and end up with password = null.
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

# Priority: -Q > preset password in hosts/$HOSTNAME/configuration.nix > prompt.
# New host: an empty password is an error (nixos-install writes it into shadow and an
# empty one locks out SDDM/tty). Update host: password = null (a rebuild leaves shadow
# untouched). Pre-built host: the preset value is reused, prompt skipped.
if [ -z "$INITIAL_PASSWORD" ]; then
    if PRESET_PASSWORD=$(detect_preset_password); then
        info "Preset password found in hosts/$HOSTNAME/configuration.nix, skipping interactive prompt"
        INITIAL_PASSWORD="$PRESET_PASSWORD"
    elif [ "$NON_INTERACTIVE" = "true" ]; then
        if [ "$HOST_EXISTS" -eq 0 ]; then
            error "Non-interactive mode requires -Q/--password for new hosts (empty password is not allowed)"
        fi
    else
        if [ "$HOST_EXISTS" -eq 0 ]; then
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
            read -rsp "Initial login password (leave empty to keep existing): " INITIAL_PASSWORD
            echo
        fi
    fi
fi

if [ -z "$FLAKE_NAME" ]; then
    read -p "Flake configuration name (default: hostname): " -e FLAKE_NAME
    if [ -z "$FLAKE_NAME" ]; then
        FLAKE_NAME="$HOSTNAME"
        info "Using hostname as flake configuration name: $FLAKE_NAME"
    fi
fi

# A nixosConfigurations sub-key: the first character cannot be a hyphen, uppercase is
# fine (nix attribute names support it).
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

# Simple regex: git is lenient on email format, so no RFC 5322 strict check
if ! [[ "$GIT_EMAIL" =~ ^.+@.+\..+$ ]]; then
    error "Git email '$GIT_EMAIL' has invalid format"
fi

# Host type / window manager / desktop shell / polkit agent.
# New and existing hosts are both asked everything; only the default differs (the
# value in the config, which Enter keeps) and only changed options are written back
# (see patch_host_options).

# Captured before any default is filled in: only values the caller asked for (plus
# those appended later when "prompt answer != current value") may reach
# patch_host_options. Letting the fallback defaults through silently turned every host
# into niri/noctalia/kde on a re-run that passed no desktop flags at all.
WINDOW_MANAGER_REQUESTED="$WINDOW_MANAGER"
DESKTOP_SHELL_REQUESTED="$DESKTOP_SHELL"
POLKIT_AGENT_REQUESTED="$POLKIT_AGENT"

# Values already in the existing config (prompt defaults). Three constraints:
#   1) Must run before SKIP_CONFIG_GEN renames the directory into a backup -- after
#      that the file is gone.
#   2) Only for "file exists and is not rewritten": a config left by --reconfigure or
#      an unfinished install may be half-written (missing / duplicated / truncated
#      lines) and inheriting it would spread the damage. Both cases set HOST_EXISTS=0,
#      so the static defaults win there.
#   3) Used only to display "current value" and to detect a change -- never a reason
#      to write. Only *_REQUESTED is.
CFG_PATH="hosts/$HOSTNAME/configuration.nix"
HOST_TYPE_EXISTING=""
WM_EXISTING=""
SHELL_EXISTING=""
POLKIT_EXISTING=""
DESKTOP_CFG_PRESENT="false"
if [ "$HOST_EXISTS" -eq 1 ]; then
    HOST_TYPE_EXISTING="$(host_config_detect_host_type "$CFG_PATH" || true)"
    WM_EXISTING="$(host_config_detect_desktop_option "$CFG_PATH" windowManager || true)"
    SHELL_EXISTING="$(host_config_detect_desktop_option "$CFG_PATH" shell || true)"
    POLKIT_EXISTING="$(host_config_detect_desktop_option "$CFG_PATH" polkitAgent || true)"
    # Only when the file is actually kept: -f/--force regenerates it from
    # HOST_TYPE_NAME, so its desktop options are gone and the answers would have
    # nowhere to land (a `-f -T server` run would ask and discard all three).
    if [ "$FORCE_OVERWRITE" != "true" ] && host_config_has_desktop_options "$CFG_PATH"; then
        DESKTOP_CFG_PRESENT="true"
    fi
fi

# "Current effective value": with no line in the file the module default applies
# (desktop.nix defaults polkitAgent to "kde"). windowManager / shell have none, so a
# missing line means the config is broken -- a display value is still offered, but the
# patch cannot match and such a host needs --reconfigure.
WM_CURRENT="${WM_EXISTING:-niri}"
SHELL_CURRENT="${SHELL_EXISTING:-noctalia}"
POLKIT_CURRENT="${POLKIT_EXISTING:-kde}"

# Host type is inferred and displayed only: it has no option of its own, and changing
# it means editing imports / powerManagement / services.openssh -- not something a
# one-line patch can express. Hence the --reconfigure pointer below.
if [ -z "$HOST_TYPE_NAME" ] && [ -n "$HOST_TYPE_EXISTING" ] && [ "$FORCE_OVERWRITE" != "true" ]; then
    HOST_TYPE_NAME="$HOST_TYPE_EXISTING"
    info "Host type: $HOST_TYPE_NAME (inferred from the config imports, not changed here; use --reconfigure or -T to switch)"
fi

if [ -z "$HOST_TYPE_NAME" ]; then
    if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
        # Only -f / --reconfigure / an unfinished install reach this point; fall back
        # instead of blocking on a read.
        HOST_TYPE_NAME="desktop"
        warn "Non-interactive mode without -T, treating the host type as desktop"
    else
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
fi

# The three desktop options are asked only when the host really has a desktop config
# (DESKTOP_CFG_PRESENT, or host type != server): a server does not import
# modules/desktops/desktop.nix, so writing them fails eval with "does not exist".
if [ "$HOST_TYPE_NAME" != "server" ] || [ "$DESKTOP_CFG_PRESENT" = "true" ]; then

    if [ -z "$WINDOW_MANAGER" ]; then
        if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
            WINDOW_MANAGER="$WM_CURRENT"
            if [ -n "$WM_EXISTING" ]; then
                info "Window manager not specified, keeping the value in the config: $WINDOW_MANAGER"
            else
                info "Window manager not specified, using default: $WINDOW_MANAGER"
            fi
        else
            if [ -n "$WM_EXISTING" ]; then WM_TAG=" (current)"; WM_KEEP="Enter keeps"; else WM_TAG=" (default)"; WM_KEEP="Enter = default"; fi
            echo
            info "Select window manager:"
            echo "  1) Niri (modern tiling)$([ "$WM_CURRENT" = "niri" ] && echo "$WM_TAG")"
            echo "  2) Hyprland (dynamic tiling)$([ "$WM_CURRENT" = "hyprland" ] && echo "$WM_TAG")"
            read -p "Enter choice (1/2, $WM_KEEP $WM_CURRENT): " -e WM_CHOICE
            case $WM_CHOICE in
                1)
                    WINDOW_MANAGER="niri"
                    ;;
                2)
                    WINDOW_MANAGER="hyprland"
                    ;;
                "")
                    WINDOW_MANAGER="$WM_CURRENT"
                    ;;
                *)
                    error "Invalid selection: $WM_CHOICE (expected 1/2)"
                    ;;
            esac
        fi
    fi

    if [ -z "$DESKTOP_SHELL" ]; then
        if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
            DESKTOP_SHELL="$SHELL_CURRENT"
            if [ -n "$SHELL_EXISTING" ]; then
                info "Desktop shell not specified, keeping the value in the config: $DESKTOP_SHELL"
            else
                info "Desktop shell not specified, using default: $DESKTOP_SHELL"
            fi
        else
            if [ -n "$SHELL_EXISTING" ]; then SHELL_TAG=" (current)"; SHELL_KEEP="Enter keeps"; else SHELL_TAG=" (default)"; SHELL_KEEP="Enter = default"; fi
            echo
            info "Select desktop shell:"
            echo "  1) Noctalia-Shell (modern desktop integration shell)$([ "$SHELL_CURRENT" = "noctalia" ] && echo "$SHELL_TAG")"
            echo "  2) DMS-Shell (lightweight)$([ "$SHELL_CURRENT" = "dms" ] && echo "$SHELL_TAG")"
            read -p "Enter choice (1/2, $SHELL_KEEP $SHELL_CURRENT): " -e SHELL_CHOICE
            case $SHELL_CHOICE in
                1)
                    DESKTOP_SHELL="noctalia"
                    ;;
                2)
                    DESKTOP_SHELL="dms"
                    ;;
                "")
                    DESKTOP_SHELL="$SHELL_CURRENT"
                    ;;
                *)
                    error "Invalid selection: $SHELL_CHOICE (expected 1/2)"
                    ;;
            esac
        fi
    fi

    if [ -z "$POLKIT_AGENT" ]; then
        if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
            POLKIT_AGENT="$POLKIT_CURRENT"
            if [ -n "$POLKIT_EXISTING" ]; then
                info "Polkit agent not specified, keeping the value in the config: $POLKIT_AGENT"
            else
                info "Polkit agent not specified, using default: $POLKIT_AGENT"
            fi
        else
            if [ -n "$POLKIT_EXISTING" ]; then POLKIT_TAG=" (current)"; POLKIT_KEEP="Enter keeps"; else POLKIT_TAG=" (default)"; POLKIT_KEEP="Enter = default"; fi
            echo
            info "Select polkit agent:"
            echo "  1) KDE (polkit-kde-agent-1, full-featured)$([ "$POLKIT_CURRENT" = "kde" ] && echo "$POLKIT_TAG")"
            echo "  2) Hyprland (hyprpolkitagent, lightweight)$([ "$POLKIT_CURRENT" = "hyprland" ] && echo "$POLKIT_TAG")"
            read -p "Enter choice (1/2, $POLKIT_KEEP $POLKIT_CURRENT): " -e POLKIT_CHOICE
            case $POLKIT_CHOICE in
                1)
                    POLKIT_AGENT="kde"
                    ;;
                2)
                    POLKIT_AGENT="hyprland"
                    ;;
                "")
                    POLKIT_AGENT="$POLKIT_CURRENT"
                    ;;
                *)
                    error "Invalid selection: $POLKIT_CHOICE (expected 1/2)"
                    ;;
            esac
        fi
    fi
fi

# No desktop config means no desktop.* options at all: a polkit patch would append
# `desktop.polkitAgent = "...";` and the next eval would fail with "option ... does
# not exist". -P is documented as desktop/laptop only, so it is dropped here.
if [ "$HOST_TYPE_NAME" = "server" ] && [ "$DESKTOP_CFG_PRESENT" != "true" ]; then
    if [ -n "$POLKIT_AGENT" ]; then
        warn "Ignoring polkit agent '$POLKIT_AGENT': this server has no desktop configuration (no desktop.* options exist)"
    fi
    POLKIT_AGENT=""
    POLKIT_AGENT_REQUESTED=""
fi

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

# Target system language / time zone.
# Scope: the installed system only -- this script's own prompts stay English
# (install_cn.sh stays Chinese), hence the name "target system language" in the UI.
# Priority: -L/-Z > prompt > existing value > default. Inheriting the existing value
# matters: -f rewrites the file, so a re-run without -L/-Z must not flip zh_CN back to
# en_US or move the machine back to the environment's zone. Defaults: en_US, and UTC
# when the file has no line (a new host uses this environment's zone). Existing hosts
# are asked as well; Enter keeps the current value, only changes are patched back.
#
# Only explicitly requested values (plus those appended later when "prompt answer !=
# current value") ever reach the file.
LOCALE_REQUESTED="$LOCALE"
TIMEZONE_REQUESTED="$TIMEZONE"

# Value already in this host's configuration.nix. A new host has no file, so an empty
# result is normal -- the helper returns 1 and `|| true` keeps `set -e` quiet.
LOCALE_EXISTING="$(host_config_detect_locale "$CFG_PATH" || true)"
# Same for the zone: without it, -f would reset an Asia/Shanghai machine to the Live
# ISO's UTC merely because -Z was omitted.
TIMEZONE_EXISTING="$(host_config_detect_timezone "$CFG_PATH" || true)"

# With no line in the file the module default applies (nixfiles.locale is en_US,
# time.timeZone is lib.mkDefault "UTC"). A new host has no file, so its zone defaults
# to this environment's (usually UTC on the Live ISO).
if [ "$HOST_EXISTS" -eq 1 ]; then
    LOCALE_CURRENT="${LOCALE_EXISTING:-en_US}"
    TIMEZONE_CURRENT="${TIMEZONE_EXISTING:-UTC}"
else
    LOCALE_CURRENT="en_US"
    TIMEZONE_CURRENT="$(host_config_detect_env_timezone)"
fi

if [ -z "$LOCALE" ]; then
    if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
        LOCALE="$LOCALE_CURRENT"
        if [ -n "$LOCALE_EXISTING" ]; then
            info "Target system language not specified, keeping the existing value: $LOCALE"
        else
            info "Target system language not specified, using default: $LOCALE"
        fi
    else
        echo
        info "Select the target system language (does not change this script's own prompts):"
        if [ "$LOCALE_CURRENT" = "zh_CN" ]; then
            echo "  1) English (en_US)"
            echo "  2) Simplified Chinese (zh_CN) — Chinese system + Fcitx5 (WowType) Chinese input method (current)"
        else
            echo "  1) English (en_US) (current)"
            echo "  2) Simplified Chinese (zh_CN) — Chinese system + Fcitx5 (WowType) Chinese input method"
        fi
        read -p "Enter choice (1/2, current $LOCALE_CURRENT, Enter keeps): " -e LOCALE_CHOICE
        case "$LOCALE_CHOICE" in
            2|zh_CN) LOCALE="zh_CN" ;;
            1|en_US) LOCALE="en_US" ;;
            "") LOCALE="$LOCALE_CURRENT" ;;
            *) error "Invalid selection: $LOCALE_CHOICE (expected 1/2)" ;;
        esac
    fi
fi

if [ -z "$TIMEZONE" ]; then
    if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
        TIMEZONE="$TIMEZONE_CURRENT"
        if [ -n "$TIMEZONE_EXISTING" ]; then
            info "Time zone not specified, keeping the existing value: $TIMEZONE"
        else
            info "Time zone not specified, using the current effective value: $TIMEZONE"
        fi
    else
        if [ "$HOST_EXISTS" -eq 1 ] && [ -z "$TIMEZONE_EXISTING" ]; then
            info "The config has no time.timeZone — the current effective value is the module default, UTC"
        fi
        # The picker needs the *current effective value*: otherwise Enter yields the
        # environment's zone, differs from the current value and needlessly patches a
        # line into the file. A new host has no current value, so its picker keeps
        # using the environment's zone.
        if [ "$HOST_EXISTS" -eq 1 ]; then
            TIMEZONE="$(host_config_prompt_timezone "$TIMEZONE_CURRENT")"
        else
            TIMEZONE="$(host_config_prompt_timezone "")"
        fi
        # The picker returns an empty string when stdin is not a TTY; fall back
        [ -n "$TIMEZONE" ] || TIMEZONE="$TIMEZONE_CURRENT"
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

# Update mode: patch only what the user changed.
# *_REQUESTED means "a value allowed to reach the existing file", set by an explicit
# CLI flag or by an interactive answer that differs from the current value. Enter ->
# same as current -> REQUESTED stays empty -> no patch -> empty git diff. That
# invariant is what makes "press Enter on all six" a no-op.
# Compare against *_CURRENT (module defaults folded in), never *_EXISTING: configs
# such as demo have no polkitAgent / locale / timeZone line, so an empty string would
# classify Enter as a change. Only when HOST_EXISTS=1.
if [ "$HOST_EXISTS" -eq 1 ]; then
    # A server is not asked the three desktop questions, so those stay empty -- an
    # empty value must never reach the patch: it would insert a line for an option the
    # config does not have, failing eval.
    if [ -n "$WINDOW_MANAGER" ] && [ "$WINDOW_MANAGER" != "$WM_CURRENT" ]; then
        WINDOW_MANAGER_REQUESTED="$WINDOW_MANAGER"
    fi
    if [ -n "$DESKTOP_SHELL" ] && [ "$DESKTOP_SHELL" != "$SHELL_CURRENT" ]; then
        DESKTOP_SHELL_REQUESTED="$DESKTOP_SHELL"
    fi
    if [ -n "$POLKIT_AGENT" ] && [ "$POLKIT_AGENT" != "$POLKIT_CURRENT" ]; then
        POLKIT_AGENT_REQUESTED="$POLKIT_AGENT"
    fi
    if [ "$LOCALE" != "$LOCALE_CURRENT" ]; then
        LOCALE_REQUESTED="$LOCALE"
    fi
    if [ "$TIMEZONE" != "$TIMEZONE_CURRENT" ]; then
        TIMEZONE_REQUESTED="$TIMEZONE"
    fi
fi

# -y / a non-TTY stdin in update mode keeps the current values and writes nothing: a
# patch only happens for an explicit flag, or for a difference found above.
if [ "$NON_INTERACTIVE" = "true" ] && [ "$HOST_EXISTS" -eq 1 ] \
    && [ -z "$WINDOW_MANAGER_REQUESTED$DESKTOP_SHELL_REQUESTED$POLKIT_AGENT_REQUESTED" ] \
    && [ -z "$LOCALE_REQUESTED$TIMEZONE_REQUESTED" ]; then
    info "Non-interactive mode (-y): keeping the values in the existing config, $CFG_PATH is left untouched"
fi

echo
info "Configuration Summary:"
echo "------------------------------------------"
echo "Username:        $USERNAME"
echo "Hostname:        $HOSTNAME"
echo "Initial password: $([ -n "$INITIAL_PASSWORD" ] && echo "Set" || echo "Not set (empty)")"
echo "Reconfigure:     $([ "$RECONFIGURE" = "true" ] && echo "yes (--reconfigure: old config backed up, regenerating)" || echo "no")"
if [ "$INSTALL_INCOMPLETE" = "true" ]; then
    echo "Unfinished host: yes (previous install did not complete, regenerating)"
fi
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

_escape_nix() {
    local s=$1
    s=${s//\\/\\\\}   # \ → \\
    s=${s//\//\\/}    # / → \/
    printf '%s' "$s"
}
USERNAME_ESC=$(_escape_nix "$USERNAME")
GIT_USERNAME_ESC=$(_escape_nix "$GIT_USERNAME")
GIT_EMAIL_ESC=$(_escape_nix "$GIT_EMAIL")

# The Nix string literal wraps the value in double quotes, hence the extra escaping
_escape_nix_string() {
    local s=$1
    s=${s//\\/\\\\}   # \ → \\
    s=${s//\"/\\\"}   # " → \"
    printf '%s' "$s"
}
INITIAL_PASSWORD_ESC=$(_escape_nix_string "$INITIAL_PASSWORD")
unset -f _escape_nix _escape_nix_string

# Write back the options the user changed (update mode). Rewriting the file would lose
# hand-tuned settings (demo's devTools / wallpaperColor=false, docker=false), so only
# those lines move. The only write source is *_REQUESTED: empty means "leave alone",
# which is why pressing Enter everywhere leaves git diff empty.
# Both Nix styles must work: `desktop.windowManager = "niri";` (dot) and
# `desktop = { ... windowManager = "..."; ... };` (block).
#
# Four hard requirements:
#   1) Read and write share the same anchored regex (as in
#      host_config_detect_desktop_option). An unanchored s/// also rewrote commented
#      example lines (demo has "#   nixfiles.locale = ..."), so the log said it worked
#      while the file said otherwise.
#   2) A time zone always contains "/", so the delimiter must be | -- with s/ sed fails
#      with "unknown option to `s'".
#   3) A missing line is inserted in dot form before the file's last }, never at a
#      guessed position inside the block. Nix merges `desktop = { ... };
#      desktop.polkitAgent = "x";` just fine.
#   4) All edits go out as one sed -i (multiple -e), insertions included, so an
#      interrupt cannot leave a half-patched file -- update mode has no
#      .install-incomplete marker to catch that.
patch_host_options() {
    local cfg="hosts/$HOSTNAME/configuration.nix"
    [ -f "$cfg" ] || return 0

    # Same read rules as host_config_detect_desktop_option
    local blk_start='^[[:space:]]*desktop[[:space:]]*=[[:space:]]*{'
    local blk_end='^[[:space:]]*};'
    local -a SUB=() ADD=()
    local changed="" cur bad=""

    # Substitutions: dot form and inside the desktop block
    if [ -n "$WINDOW_MANAGER_REQUESTED" ]; then
        SUB+=(-e "s|^\([[:space:]]*\)desktop\.windowManager[[:space:]]*=[[:space:]]*\"[^\"]*\"|\1desktop.windowManager = \"$WINDOW_MANAGER_REQUESTED\"|")
        SUB+=(-e "/$blk_start/,/$blk_end/s|^\([[:space:]]*\)windowManager[[:space:]]*=[[:space:]]*\"[^\"]*\"|\1windowManager = \"$WINDOW_MANAGER_REQUESTED\"|")
        changed="$changed windowManager=$WINDOW_MANAGER_REQUESTED"
    fi
    if [ -n "$DESKTOP_SHELL_REQUESTED" ]; then
        SUB+=(-e "s|^\([[:space:]]*\)desktop\.shell[[:space:]]*=[[:space:]]*\"[^\"]*\"|\1desktop.shell = \"$DESKTOP_SHELL_REQUESTED\"|")
        SUB+=(-e "/$blk_start/,/$blk_end/s|^\([[:space:]]*\)shell[[:space:]]*=[[:space:]]*\"[^\"]*\"|\1shell = \"$DESKTOP_SHELL_REQUESTED\"|")
        changed="$changed shell=$DESKTOP_SHELL_REQUESTED"
    fi
    if [ -n "$POLKIT_AGENT_REQUESTED" ]; then
        SUB+=(-e "s|^\([[:space:]]*\)desktop\.polkitAgent[[:space:]]*=[[:space:]]*\"[^\"]*\"|\1desktop.polkitAgent = \"$POLKIT_AGENT_REQUESTED\"|")
        SUB+=(-e "/$blk_start/,/$blk_end/s|^\([[:space:]]*\)polkitAgent[[:space:]]*=[[:space:]]*\"[^\"]*\"|\1polkitAgent = \"$POLKIT_AGENT_REQUESTED\"|")
        changed="$changed polkitAgent=$POLKIT_AGENT_REQUESTED"
    fi
    if [ -n "$LOCALE_REQUESTED" ]; then
        SUB+=(-e "s|^\([[:space:]]*\)nixfiles\.locale[[:space:]]*=[[:space:]]*\"[^\"]*\"|\1nixfiles.locale = \"$LOCALE_REQUESTED\"|")
        changed="$changed locale=$LOCALE_REQUESTED"
    fi
    if [ -n "$TIMEZONE_REQUESTED" ]; then
        # The zone contains /, hence the | delimiter (hard requirement 2 above)
        SUB+=(-e "s|^\([[:space:]]*\)time\.timeZone[[:space:]]*=[[:space:]]*\"[^\"]*\"|\1time.timeZone = \"$TIMEZONE_REQUESTED\"|")
        changed="$changed timeZone=$TIMEZONE_REQUESTED"
    fi

    [ "${#SUB[@]}" -gt 0 ] || return 0
    sed -i "${SUB[@]}" "$cfg"

    # A substitution that did not match means the file has no such line at all: read
    # with the same helper and add only what is still missing.
    if [ -n "$POLKIT_AGENT_REQUESTED" ] \
        && [ "$(host_config_detect_desktop_option "$cfg" polkitAgent || true)" != "$POLKIT_AGENT_REQUESTED" ]; then
        ADD+=(-e "\$s|^|  desktop.polkitAgent = \"$POLKIT_AGENT_REQUESTED\";\n|")
    fi
    if [ -n "$LOCALE_REQUESTED" ] \
        && [ "$(host_config_detect_locale "$cfg" || true)" != "$LOCALE_REQUESTED" ]; then
        ADD+=(-e "\$s|^|  nixfiles.locale = \"$LOCALE_REQUESTED\";\n|")
    fi
    if [ -n "$TIMEZONE_REQUESTED" ] \
        && [ "$(host_config_detect_timezone "$cfg" || true)" != "$TIMEZONE_REQUESTED" ]; then
        ADD+=(-e "\$s|^|  time.timeZone = \"$TIMEZONE_REQUESTED\";\n|")
    fi

    if [ "${#ADD[@]}" -gt 0 ]; then
        if [ "$(tail -n 1 "$cfg" | tr -d '[:space:]')" = "}" ]; then
            sed -i "${ADD[@]}" "$cfg"
        else
            warn "last line of hosts/$HOSTNAME/configuration.nix is not }, skipping insertion; add by hand:$changed"
        fi
    fi

    # Read back with the same rules instead of trusting the log
    if [ -n "$WINDOW_MANAGER_REQUESTED" ]; then
        cur="$(host_config_detect_desktop_option "$cfg" windowManager || true)"
        [ "$cur" = "$WINDOW_MANAGER_REQUESTED" ] || bad="$bad windowManager"
    fi
    if [ -n "$DESKTOP_SHELL_REQUESTED" ]; then
        cur="$(host_config_detect_desktop_option "$cfg" shell || true)"
        [ "$cur" = "$DESKTOP_SHELL_REQUESTED" ] || bad="$bad shell"
    fi
    if [ -n "$POLKIT_AGENT_REQUESTED" ]; then
        cur="$(host_config_detect_desktop_option "$cfg" polkitAgent || true)"
        [ "$cur" = "$POLKIT_AGENT_REQUESTED" ] || bad="$bad polkitAgent"
    fi
    if [ -n "$LOCALE_REQUESTED" ]; then
        cur="$(host_config_detect_locale "$cfg" || true)"
        [ "$cur" = "$LOCALE_REQUESTED" ] || bad="$bad locale"
    fi
    if [ -n "$TIMEZONE_REQUESTED" ]; then
        cur="$(host_config_detect_timezone "$cfg" || true)"
        [ "$cur" = "$TIMEZONE_REQUESTED" ] || bad="$bad timeZone"
    fi
    if [ -n "$bad" ]; then
        warn "value still differs after writing:$bad — check $cfg by hand (maybe a lib.mkForce / variable form)"
    fi

    # Parse-only syntax check: an insertion-induced syntax error would otherwise only
    # surface at nixos-rebuild (the eval below does not abort on failure). --parse only
    # parses -- no network, no flake evaluation.
    if command -v nix-instantiate >/dev/null 2>&1; then
        if ! nix-instantiate --parse "$cfg" >/dev/null 2>&1; then
            error "$cfg does not parse after patching (syntax error). Restore it with: git checkout -- $cfg, or fix it by hand"
        fi
    else
        warn "nix-instantiate not found, skipping the post-patch syntax check"
    fi

    info "Updated $cfg:$changed (those options only, everything else untouched)"
}

info "Detecting GPU hardware..."

GPU_TYPE=""
GPU_KERNEL_PARAMS=""
GPU_IMPORTS=""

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
elif lspci 2>/dev/null | grep -qiE "(vga|3d).*amd|ati|radeon"; then
    GPU_TYPE="amd"
    info "AMD/ATI GPU detected"
    GPU_KERNEL_PARAMS='
  boot.kernelParams = [
    "amdgpu.si_support=1"
    "amdgpu.cik_support=1"
  ];'
elif lspci 2>/dev/null | grep -qiE "(vga|3d).*intel"; then
    GPU_TYPE="intel"
    info "Intel integrated GPU detected (using kernel default driver parameters)"
else
    GPU_TYPE="unknown"
    info "Unknown GPU type, using generic configuration"
fi

echo "  GPU Type:      ${GPU_TYPE}"
echo "------------------------------------------"

# Create host configuration directory. An existing dir is kept by default; only
# -f / --reconfigure overwrite (after a backup), and -y follows the default. An
# interrupted install is regenerated too: its file may miss the password line, the
# desktop block or the closing brace, so "keep existing" would keep garbage.

# Backup directory created by this run (empty = none). Old backups are pruned against
# this path, never by timestamp sort -- two runs in the same second share a timestamp.
NEW_BACKUP_PATH=""

# Move hosts/$HOSTNAME to hosts/<host>_backup_<timestamp>[_n] and record the path. The
# numeric suffix matters: a second run in the same second would otherwise mv into an
# existing directory and nest the source inside the target (hosts/x_backup_T/x),
# making the backups impossible to tell apart or to prune.
backup_host_dir() {
    local dst n=1
    dst="hosts/${HOSTNAME}_backup_$(date +%Y%m%d_%H%M%S)"
    while [ -e "$dst" ]; do
        dst="hosts/${HOSTNAME}_backup_$(date +%Y%m%d_%H%M%S)_$n"
        n=$((n + 1))
    done
    mv "hosts/$HOSTNAME" "$dst"
    NEW_BACKUP_PATH="$dst"
}

SKIP_CONFIG_GEN="false"
if [ -d "hosts/$HOSTNAME" ]; then
    if [ "$RECONFIGURE" = "true" ]; then
        warn "Host $HOSTNAME already exists (--reconfigure), will regenerate"
        info "Backing up existing configuration..."
        backup_host_dir
    elif [ "$FORCE_OVERWRITE" = "true" ]; then
        warn "Host $HOSTNAME already exists (--force), will overwrite"
        info "Backing up existing configuration..."
        backup_host_dir
    elif [ "$INSTALL_INCOMPLETE" = "true" ]; then
        # A half-generated config must not be "kept": back it up and start over.
        warn "Host $HOSTNAME: previous install did not finish, regenerating"
        info "Backing up existing configuration..."
        backup_host_dir
    elif [ "$NON_INTERACTIVE" = "true" ]; then
        info "Host $HOSTNAME already exists — keeping existing config (use -f to force overwrite)"
        SKIP_CONFIG_GEN="true"
    else
        warn "Host $HOSTNAME already exists"
        if confirm "Keep existing configuration? (Say No to overwrite)"; then
            info "Keeping existing configuration"
            SKIP_CONFIG_GEN="true"
        else
            info "Backing up existing configuration..."
            backup_host_dir
        fi
    fi
fi

if [ "$SKIP_CONFIG_GEN" != "true" ]; then
    info "Creating host configuration directory..."
    mkdir -p "hosts/$HOSTNAME"
    # Written before the templates so a Ctrl-C / crash mid-generation leaves a trace
    # the next run can act on (re-ask and regenerate instead of silently reusing a
    # half-written config). Removed at the end, or by setup-disk.sh.
    : > "hosts/$HOSTNAME/$INSTALL_MARKER_NAME"
else
    info "Skipping config generation (using existing hosts/$HOSTNAME/)"
fi

# The existing config is not rewritten, so a password given in this run has nowhere to
# go: refuse instead of dropping it silently, or the account stays locked to "!" in
# shadow. The only allowed case is a preset password that already matches (pre-built
# hosts such as demo). Erroring beats patching: the password has two possible
# syntaxes, so a sed insertion could land in the wrong place.
if [ "$SKIP_CONFIG_GEN" = "true" ]; then
    EXISTING_PASSWORD="$(detect_preset_password || true)"
    if [ -n "$INITIAL_PASSWORD" ] && [ "$INITIAL_PASSWORD" != "$EXISTING_PASSWORD" ]; then
        error "Host $HOSTNAME already has a configuration that will not be rewritten, so the password given here cannot reach hosts/$HOSTNAME/configuration.nix; rerun with -f/--force, edit that file directly, or run passwd after installation"
    fi
fi

# Same for --cache-region: its only landing spot is a newly generated
# configuration.nix, so print the exact line to add instead of letting the user assume
# the tier took effect.
if [ "$SKIP_CONFIG_GEN" = "true" ] && [ "$CACHE_REGION" = "global" ]; then
    warn "Host $HOSTNAME keeps its existing configuration, so --cache-region=global was not written"
    warn "  To use the global tier, add this line to hosts/$HOSTNAME/configuration.nix:"
    warn "    nixfiles.cache.region = \"global\";"
fi

# Update mode with a change -> patch the existing configuration.nix. The gate is
# SKIP_CONFIG_GEN, not PREBUILT_HOST: the extra condition would skip the patch on the
# interactive "keep the existing config" path. Placed after the password /
# cache-region checks on purpose -- patching writes a tracked file, so it must not
# happen on a run those checks are about to abort.
if [ "$SKIP_CONFIG_GEN" = "true" ]; then
    NEED_PATCH="false"
    [ -n "$WINDOW_MANAGER_REQUESTED" ] && NEED_PATCH="true"
    [ -n "$DESKTOP_SHELL_REQUESTED" ] && NEED_PATCH="true"
    [ -n "$POLKIT_AGENT_REQUESTED" ] && NEED_PATCH="true"
    [ -n "$LOCALE_REQUESTED" ] && NEED_PATCH="true"
    [ -n "$TIMEZONE_REQUESTED" ] && NEED_PATCH="true"
    if [ "$NEED_PATCH" = "true" ]; then
        patch_host_options
    fi
fi

# Prune right after the patch branch: with no backup this run NEW_BACKUP_PATH is empty
# and the helper returns without touching anything -- it never guesses "which one is
# newest" and never removes another host's backups.
host_config_prune_backups "$HOSTNAME" "$NEW_BACKUP_PATH"

if [ "$SKIP_CONFIG_GEN" != "true" ]; then
host_config_write_files
# Hard check: the generated config must carry a non-empty password, or nixos-install
# locks the account to "!" and it only shows up as "cannot log in after installation".
grep -qE '^[[:space:]]*password[[:space:]]*=[[:space:]]*"[^"]+"' "hosts/$HOSTNAME/configuration.nix" \
    || error "Generated hosts/$HOSTNAME/configuration.nix has no valid password, aborting (otherwise the installed system cannot log in)"
# Keep only this run's backup. Placement matters: it must run after the marker is
# written (pruning earlier could wipe the only config still worth rolling back to) and
# only once generation succeeded, so a failure path never prunes.
host_config_prune_backups "$HOSTNAME" "$NEW_BACKUP_PATH"
fi  # SKIP_CONFIG_GEN — skip configuration.nix + home config generation

# Git stage, only the newly generated host files. The hardware config is per-machine
# and not committed automatically; flake.nix must not be touched.
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
    host_config_git_track
fi

echo
host_config_generate_hardware

echo

# Stage generated files first: flakes only read tracked files, and an untracked
# host config makes the eval below fail with "Path ... is not tracked by Git".
git_track "hosts/$HOSTNAME/configuration.nix" "home/hosts/$HOSTNAME.nix"
HOST_HW="hosts/$HOSTNAME/hardware-configuration.nix"
if [ -f "$HOST_HW" ]; then
    git_track "$HOST_HW"
fi

# Per-host eval gate: the cheap way to learn before installing that the current code
# broke the combination this host is about to use.
#
# Why force config.system.build.toplevel.drvPath: option evaluation is lazy per option,
# so forcing a cheap leaf (config.networking.hostName) never surfaces errors inside
# environment.systemPackages / boot.* / Home Manager submodules -- only toplevel walks
# the whole module tree. .drvPath rather than nix build means instantiate only
# (evaluate + emit the derivation graph), no realisation.
#
# Why timeout and </dev/null are mandatory (it hung for real):
# 1. The first eval must fetch the flake inputs (nixpkgs, home-manager), and
#    setup-disk.sh calls this right after cloning, so they are never cached yet; when
#    github is unreachable nix sits in TCP retries and looks frozen. -> timeout bounds
#    the wait and an expired run counts as "skip", so the install never dies here.
# 2. flake.nix sets nixConfig, and evaluated as an untrusted user nix asks on stdin "do
#    you want to allow configuration setting 'experimental-features'"; with an
#    inherited pipe/TTY that answer never comes. -> </dev/null gives an immediate EOF,
#    and --option accept-flake-config true avoids the prompt entirely.
# 3. Never capture stderr: downloads, warnings and that prompt all go to stderr, so
#    capturing made them invisible and unanswerable ("no output at all"). Only stdout
#    (the drvPath) is captured; stderr stays on the terminal.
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

    # timeout comes from coreutils on the ISO; without it, run unbounded but keep
    # </dev/null (that is the part that prevents blocking).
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

# Host-scoped health check: builds only the checks whose attribute name starts with
# "<host>-". `nix flake check` would evaluate every nixosConfigurations entry and walk
# every checks.<system>.* (one eval plus one validation per host), while the install
# gate only has to answer "is this host's config still sound?"; whole-repo checking
# stays a manual command (see the completion hints).
#
# Why list the attribute names instead of hardcoding "<host>-niri-config": lib/checks
# dispatches by desktop.windowManager and server hosts produce no check at all, so the
# combination cannot be assumed. attrNames is a pure projection, it builds nothing.
#
# Failure policy: nothing here may abort the install (set -e) -- every nix call is
# captured with `|| rc=$?`, and "no matching check" is reported explicitly instead of
# silently counting as a pass. A failed listing or check only warns, and the call
# site's `|| true` keeps nixos-install running.
#
# Cost: building these checks pulls the niri / Hyprland closures into the live ISO, so
# it stays behind an optional prompt.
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
    # Keep only this host's: cache-sources-sync is host-independent and not part of
    # the install gate.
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

# Config finished (generated or deliberately kept): drop the marker so the next run
# sees a complete config and stays in update mode. Must stay outside the hint block
# below, which setup-disk.sh silences.
if [ -f "hosts/$HOSTNAME/$INSTALL_MARKER_NAME" ]; then
    rm -f "hosts/$HOSTNAME/$INSTALL_MARKER_NAME"
    info "Removed $INSTALL_MARKER_NAME — hosts/$HOSTNAME/ is complete"
fi

# Skipped when setup-disk.sh calls us (it prints its own next steps); a direct
# `install.sh` run still prints the whole block.
if [ "${NIXFILES_QUIET_HINTS:-false}" != "true" ]; then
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
