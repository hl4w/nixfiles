#!/usr/bin/env bash
# Shared library: Nix cache configuration for the Live install medium
#
# Why a separate file:
#   What actually decides the download source during installation is the Live
#   ISO's /etc/nix/nix.conf (nixos-install inherits the running daemon's
#   configuration), not the target system's nix.settings. This list has a
#   sibling on the Nix side, lib/cache.nix, and the two cannot reference each
#   other - shell cannot read Nix expressions, and Nix should not parse shell.
#   Convention: the canonical lists exist only in these two places and must be
#   changed together. The exception is the **fallback** list inside
#   setup-disk{,_cn}.sh: it is used only when this file is missing (the repo is
#   older than the install script, discovered after cloning), which is a
#   version-mismatch path, not the normal one; its keys and substituters must
#   match lib/cache.nix byte for byte, otherwise signature verification fails.
#
#   Previously each setup-disk{,_cn}.sh carried its own inline heredoc, giving
#   four copies, while the docs kept saying "written by
#   scripts/lib/nix-cache.sh" - that drift was the root cause. Now both scripts
#   source this file after cloning the repo, and the inline copies are gone.
#
# Probing (optional, on by default):
#   Before writing the config, probe all three sources' /nix-cache-info
#   concurrently and reorder by measured latency. This only affects the Live
#   environment of the current install: it does not touch lib/cache.nix, does
#   not generate Nix files and does not modify the target system.
#   NIX_CACHE_PROBE=off skips probing and uses the static order.
#
# Convention (this file only defines functions, it performs no action):
#   The caller must define info / warn / error first.

# Static list (order = fallback order when probing fails completely)
# Kept item-by-item identical to substitutersCN / trusted-public-keys in
# lib/cache.nix (domestic tier only; the overseas tier substitutersGlobal is
# decided by the target system's region option and is not involved during
# installation - where the Live ISO itself egresses is handled by the probe)
NIX_CACHE_SUBSTITUTORS="https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://cache.nixos.org"
NIX_CACHE_TRUSTED_PUBLIC_KEYS="cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="

# ------------------------------------------------------------
# Probe the mirrors and return the ordered substituters (single space-separated line)
#
# Rules:
#   1. Reachable (HTTP 200) before unreachable; reachable ones sorted by
#      ascending time_total
#   2. The official cache cache.nixos.org takes part in the same grouped sort
#      but is protected by a threshold: it is hoisted only when it is **at
#      least twice as fast** as the fastest mirror (official*2 <=
#      fastest_mirror); otherwise it stays behind the reachable mirrors (its
#      original position). Rationale in THRESHOLD below.
#   3. Any anomaly (no curl / DNS failure / all timeouts / count mismatch)
#      -> return the static order unchanged, never an empty list
#   4. NIX_CACHE_PROBE=off returns the static order directly
#
# Scope (important): the order produced here is used only for the Live ISO's
# /etc/nix/nix.conf and affects this nixos-install download. After deployment
# the order comes from nix.settings in modules/system/default.nix (i.e. the
# static list in lib/cache.nix) and has nothing to do with this function - to
# switch to the official cache permanently abroad or on a corporate egress,
# edit lib/cache.nix.
#
# Why THRESHOLD is 2x:
#   /nix-cache-info is only a few hundred bytes, so time_total mostly reflects
#   DNS + handshake + RTT and cannot measure NAR throughput. Treating "slightly
#   lower RTT for the official cache" as "faster" would push domestic users
#   onto a cross-border link (low RTT, low bandwidth) at high cost; conversely,
#   an official cache that is clearly slower already belongs at the back and
#   needs no extra rule. So the official cache is hoisted only when the gap is
#   large enough (>= 2x), which keeps jitter-induced RTT wins out.
#
# Cost: three requests concurrently, -m 3 each (DNS/TLS included), worst case
# ~3s. On failure it still falls back to the static order and never blocks the
# install.
# ------------------------------------------------------------
nix_cache_probe_substituters() {
    local static_list="$1"
    local probe_dir i s line code t total official ordered count
    local metrics o_flag o_time m_time official_front

    if [ "${NIX_CACHE_PROBE:-on}" = "off" ]; then
        printf '%s\n' "$static_list"
        return 0
    fi
    if ! command -v curl >/dev/null 2>&1 || ! command -v sort >/dev/null 2>&1; then
        printf '%s\n' "$static_list"
        return 0
    fi

    probe_dir=$(mktemp -d 2>/dev/null || true)
    if [ -z "$probe_dir" ]; then
        printf '%s\n' "$static_list"
        return 0
    fi

    total=0
    i=0
    for s in $static_list; do
        i=$((i + 1))
        total=$((total + 1))
        # One probe per source: -o /dev/null writes nothing, -w keeps only http_code and total time
        ( curl -sS -o /dev/null -m 3 -w '%{http_code} %{time_total}' \
              "$s/nix-cache-info" > "$probe_dir/r$i" 2>/dev/null || true ) &
    done
    wait || true   # a failed probe must not affect the flow

    : > "$probe_dir/ranked"
    i=0
    for s in $static_list; do
        i=$((i + 1))
        line=""
        if [ -s "$probe_dir/r$i" ]; then
            line=$(cat "$probe_dir/r$i" 2>/dev/null || true)
        fi
        code=${line%% *}
        t=${line#* }
        if [ "$code" = "200" ] && [ "$t" != "$line" ]; then
            printf '0 %s %s %s\n' "$t" "$i" "$s" >> "$probe_dir/ranked"
        else
            # non-200 / timeout / no output: last, but still in the list
            printf '1 999 %s %s\n' "$i" "$s" >> "$probe_dir/ranked"
        fi
    done

    # Pull the official cache out: its position is decided by the 2x threshold above, not fixed at the end
    official=""
    case "$static_list" in
        *cache.nixos.org*) official="https://cache.nixos.org" ;;
    esac

    ordered=$(sort -k1,1n -k2,2n "$probe_dir/ranked" 2>/dev/null | awk '{print $4}' || true)
    if [ -n "$official" ] && [ -n "$ordered" ]; then
        ordered=$(printf '%s\n' "$ordered" | grep -v -F -x "$official" || true)
    fi

    # Hoist the official cache: only when it is reachable AND at least twice as fast as the fastest mirror
    official_front=0
    if [ -n "$official" ]; then
        metrics=$(awk -v off="$official" '
            $4 == off { oflag = $1; ot = $2 }
            $4 != off && $1 == 0 { if (mt == "" || $2 + 0 < mt + 0) mt = $2 }
            END {
                if (oflag == "") oflag = "-"
                if (ot == "") ot = "-"
                if (mt == "") mt = "-"
                print oflag, ot, mt
            }
        ' "$probe_dir/ranked" 2>/dev/null || true)
        if [ -n "$metrics" ]; then
            o_flag=${metrics%% *}
            metrics=${metrics#* }
            o_time=${metrics%% *}
            m_time=${metrics#* }
            if [ "$o_flag" = "0" ]; then
                if [ "$m_time" = "-" ]; then
                    # no reachable mirror at all: the official cache is the only usable source, hoist it
                    official_front=1
                elif awk -v o="$o_time" -v m="$m_time" 'BEGIN { exit !(o * 2 <= m) }'; then
                    official_front=1
                fi
            fi
        fi
    fi

    # Flatten to one line: nix.conf is parsed line by line, so a newline inside
    # the value turns the remaining URLs into an "unknown option" that is
    # silently ignored - i.e. the mirrors are quietly dropped
    ordered=$(printf '%s\n' "$ordered" | tr '\n' ' ' || true)
    while [ "${ordered% }" != "$ordered" ]; do
        ordered=${ordered% }
    done

    if [ -n "$official" ]; then
        if [ "$official_front" -eq 1 ]; then
            ordered="${official}${ordered:+ $ordered}"
        else
            ordered="${ordered:+$ordered }$official"
        fi
    fi

    count=$(printf '%s\n' "$ordered" | wc -w 2>/dev/null | tr -d ' ' || true)
    rm -rf "$probe_dir" 2>/dev/null || true

    # Empty result or count mismatch against the static list -> always fall back to the static order
    if [ -z "$ordered" ] || [ "${count:-0}" -ne "$total" ]; then
        printf '%s\n' "$static_list"
        return 0
    fi

    printf '%s\n' "$ordered"
    return 0
}

# ------------------------------------------------------------
# Write the Live ISO's /etc/nix/nix.conf and restart the daemon
#
# Only the currently running install medium is affected; the target machine's
# /etc/nix/nix.conf is taken over declaratively by nix.settings in
# modules/system/default.nix (effective after the first nixos-rebuild), and no
# nix.conf under /mnt is written here.
# ------------------------------------------------------------
nix_cache_write_live_conf() {
    local nix_conf="/etc/nix/nix.conf"
    local substituters

    info "Writing the Live ISO Nix cache configuration (domestic mirrors first)..."

    # Probe latency once and order by it; any failure falls back to the static list
    info "Probing mirror latency (<=3s per source, NIX_CACHE_PROBE=off skips it)..."
    substituters=$(nix_cache_probe_substituters "$NIX_CACHE_SUBSTITUTORS")
    if [ -z "$substituters" ]; then
        substituters="$NIX_CACHE_SUBSTITUTORS"
    fi
    info "substituters order: $substituters"

    mkdir -p /etc/nix 2>/dev/null || true

    # Live ISO overlayfs: the /etc/nix directory is writable (creating a new
    # file works), but the existing nix.conf shipped in the squashfs is a
    # read-only file, so overwriting it fails. On overlayfs unlink only puts a
    # whiteout in the upper layer, hence rm -f before writing.
    if [ -e "$nix_conf" ] && ! rm -f "$nix_conf" 2>/dev/null; then
        # rm failed too - this mount point does not allow modification at all, fall back to tmpfs
        warn "Cannot remove the existing $nix_conf, mounting tmpfs to provide a writable layer"
        mount -t tmpfs tmpfs /etc/nix 2>/dev/null \
            || error "Cannot make /etc/nix writable - check that the Live ISO booted in writable mode"
    fi

    # Overwrite: the Live ISO's nix.conf is the upstream default template with no custom substituters
    cat > "$nix_conf" << EOF
# --- cache configuration injected by nixfiles (list lives in lib/cache.nix) ---
substituters = $substituters
trusted-public-keys = $NIX_CACHE_TRUSTED_PUBLIC_KEYS
experimental-features = nix-command flakes
EOF

    # Restart the daemon so it reads the new config (nix-daemon already runs on the Live ISO)
    if command -v systemctl &> /dev/null && systemctl is-active --quiet nix-daemon 2>/dev/null; then
        systemctl restart nix-daemon 2>/dev/null \
            || warn "Failed to restart nix-daemon (harmless, the next package pull reads the new config)"
    fi
    info "Nix cache configuration applied: $nix_conf"
}
