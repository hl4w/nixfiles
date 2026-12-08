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
    exit 0
}

# Defaults
NON_INTERACTIVE="false"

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
        *)
            error "Unknown option: $1"
            ;;
    esac
done

info "=========================================="
info "      HL4W Direnv Setup Utility"
info "=========================================="
echo

# direnv hook is handled declaratively by Home Manager
# (programs.direnv.enable = true; auto-injects hook into ~/.zshrc / ~/.bashrc / fish config)
# This script only ensures direnv is installed + allows the current project directory.

info "Initializing direnv..."
if ! command -v direnv &> /dev/null; then
    warn "direnv is not installed, attempting to install..."
    # nix-env -iA nixos.* relies on a configured NixOS channel and is unavailable in flake setups
    nix profile install nixpkgs#direnv
fi

if [ ! -f .envrc ]; then
    warn "No .envrc in the current directory, skipping direnv allow"
else
    info "Allowing direnv configuration for current directory..."
    direnv allow
fi

echo
info "=========================================="
info "           Setup Complete!"
info "=========================================="
echo
info "direnv hook is auto-injected by Home Manager."
info "If direnv does not activate automatically, run:"
info "  direnv setup --shell auto | bash | zsh | fish"