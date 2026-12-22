#!/usr/bin/env bash
# Shared library: write the in-network cache config into the Live ISO's
# /etc/nix/nix.conf
#
# Why this exists:
#   nixos-install / nix run / nix-env all fetch through the local nix-daemon,
#   and the daemon only reads /etc/nix/nix.conf. The Live ISO ships a bare
#   config with cache.nixos.org only, so without this file the install path
#   gets zero LAN-cache benefit -- and that is exactly when disko / nixpkgs
#   are downloaded.
#
# Who uses it:
#   - scripts/install-disk.sh (repo is already on disk, sources this library)
#   - scripts/setup-disk{,_en}.sh keep an **equivalent inline copy**: that
#     script writes the config BEFORE cloning the repo, so scripts/lib/ does
#     not exist yet and it cannot source this file. The values therefore live
#     in two places and must be kept in sync.
#
# Calling convention:
#   The caller must define info / warn (fallbacks are provided here if not).
#   A non-zero return means the config could not be written; the caller
#   decides whether that is fatal (recommended: fatal, otherwise the install
#   silently degrades to the official cache and looks hung).
#
# Where the values come from (three places must agree):
#   flake.nix nixConfig.extra-substituters / extra-trusted-public-keys
#   modules/system/default.nix nix.settings fallback list

# LAN cache + Chinese mirrors + official fallback (order = priority)
NIX_CACHE_SUBSTITUTERS="http://10.3.2.89/nixos2605 https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://mirrors.bfsu.edu.cn/nix-channels/store https://cache.nixos.org"
NIX_CACHE_TRUSTED_KEYS="nixos2605:Z6j7XFbGt5AczhhYUqSCt2SUrbqGQbbL306sej1QbKY= cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="

# The caller may not define these (the library must be sourceable stand-alone)
if ! declare -F info >/dev/null 2>&1; then info() { echo "[INFO] $*"; }; fi
if ! declare -F warn >/dev/null 2>&1; then warn() { echo "[WARN] $*" >&2; }; fi

# Write and activate. Optional argument: target path (default /etc/nix/nix.conf)
nix_cache_ensure_live_conf() {
    local conf="${1:-/etc/nix/nix.conf}"
    local dir
    dir=$(dirname -- "$conf")

    if [ "$(id -u)" != 0 ]; then
        warn "writing $conf requires root (not root, skipping cache injection)"
        return 1
    fi

    info "Writing the Live ISO Nix cache config (LAN cache first)..."
    mkdir -p "$dir" 2>/dev/null || true

    # Live ISO overlayfs: the directory and new files are writable, but an
    # existing nix.conf from the squashfs is read-only -- overwriting it fails
    # with "Read-only file system". rm -f only drops a whiteout in the upper
    # layer and leaves the read-only lower layer alone, so recreating the file
    # afterwards is unrestricted.
    if [ -e "$conf" ] && ! rm -f "$conf" 2>/dev/null; then
        warn "cannot remove existing $conf, mounting tmpfs to get a writable layer"
        mount -t tmpfs tmpfs "$dir" 2>/dev/null \
            || { warn "cannot make $dir writable -- check if the Live ISO booted in writable mode"; return 1; }
    fi

    # Expanded heredoc: all values live at the top of this file
    cat > "$conf" <<NIXEOF
# --- gitea-nixfiles injected cache config (scripts/lib/nix-cache.sh) ---
substituters = $NIX_CACHE_SUBSTITUTORS
trusted-public-keys = $NIX_CACHE_TRUSTED_KEYS
experimental-features = nix-command flakes
NIXEOF

    [ -s "$conf" ] || { warn "failed to write $conf (file is empty)"; return 1; }

    # Let an already-running daemon pick up the new config. NixOS activates
    # nix-daemon through a socket, so new connections re-read the config
    # anyway; a restart failure here is harmless.
    if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet nix-daemon 2>/dev/null; then
        systemctl restart nix-daemon 2>/dev/null \
            || warn "nix-daemon restart failed (harmless; new connections re-read the config)"
    fi

    info "Nix cache config active: $conf"
    return 0
}
