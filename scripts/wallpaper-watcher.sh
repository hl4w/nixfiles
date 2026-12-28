#!/usr/bin/env bash
# Author: Silas Zhang (2026)
# shellcheck shell=bash
# Wallpaper change watcher
# Automatically triggers color scheme update when wallpaper file changes

# NixOS compatibility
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

# Configuration variables
WALLPAPER_DIR="${HOME}/Pictures/Wallpapers"
WAL_CACHE="${HOME}/.cache/wal"
CURRENT_WALLPAPER_FILE="${WAL_CACHE}/wal"
WATCH_INTERVAL="${WATCH_INTERVAL:-5}"  # Check interval (seconds), default 5 to keep CPU usage low
LAST_TRIGGER_TIME=0
LAST_CACHE_MODIFIED=0

info() {
    echo -e "${GREEN}[WATCHER]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WATCHER WARN]${NC} $1"
}

error() {
    echo -e "${RED}[WATCHER ERROR]${NC} $1"
    exit 1
}

# Get current wallpaper path
get_current_wallpaper() {
    # pywal's ~/.cache/wal/wal holds the current wallpaper path as plain text
    if [ -f "$CURRENT_WALLPAPER_FILE" ]; then
        local wp
        wp=$(head -n 1 "$CURRENT_WALLPAPER_FILE" | tr -d '"')
        [ -n "$wp" ] && echo "$wp" && return
    fi
    
    # Try common config files
    # Noctalia is not listed: it keeps its wallpaper in its own settings.json (JSON)
    # and manages it itself, so there is nothing for this watcher to read
    local config_files=(
        "${HOME}/.config/hypr/hyprpaper.conf"
        "${HOME}/.config/DankMaterialShell/config.conf"
        "${HOME}/.config/sway/config"
    )
    
    for cfg in "${config_files[@]}"; do
        if [ -f "$cfg" ]; then
            local wp
            wp=$(grep -i "wallpaper" "$cfg" | head -n 1 | awk '{print $2}')
            [ -n "$wp" ] && echo "$wp" && return
        fi
    done
    
    # Return default wallpaper
    echo "${WALLPAPER_DIR}/default.jpg"
}

# Apply colors
apply_colors() {
    local wallpaper="$1"
    
    # Prevent frequent triggers
    local current_time=$(date +%s)
    if [ $((current_time - LAST_TRIGGER_TIME)) -lt 5 ]; then
        return
    fi
    LAST_TRIGGER_TIME=$current_time
    
    info "Wallpaper change detected, applying colors..."
    
    if [ -f "$wallpaper" ]; then
        # Use pywal to extract colors and apply
        if command -v wal &> /dev/null; then
            info "Extracting colors from wallpaper using pywal..."
            # Never abort the watcher on a failed extraction; just skip this round
            if ! wal -i "$wallpaper" 2>/dev/null; then
                warn "pywal color extraction failed: $wallpaper"
                return 0
            fi

            # Generate terminal templates (wal -t writes ~/.cache/wal/colors-<terminal>.ini)
            # foot/kitty/alacritty include these files in their config for dynamic theming
            wal -t -o foot -o kitty -o alacritty >/dev/null 2>&1 || true

            # Build the rofi background: resize to 75% then blur 50x30 for the
            # blurred variant (matching wallpaper.sh in gitea-nixfiles25)
            _wp=$(head -n 1 "${WAL_CACHE}/wal" 2>/dev/null | tr -d '"' || true)
            if [ -n "$_wp" ] && [ -f "$_wp" ]; then
                _blur="${HOME}/.cache/blurred_wallpaper.png"
                if command -v magick >/dev/null 2>&1 \
                    && magick "$_wp" -resize 75% "$_blur" 2>/dev/null \
                    && magick "$_blur" -blur 50x30 "$_blur" 2>/dev/null; then
                    printf '* { current-image: url("%s", height); }\n' "$_blur" > "${HOME}/.cache/current_wallpaper.rasi"
                else
                    printf '* { current-image: url("%s", height); }\n' "$_wp" > "${HOME}/.cache/current_wallpaper.rasi"
                fi
            fi
            
            # Update extra configs
            update_starship
            update_shell_colors
        else
            warn "pywal is not installed, skipping color extraction"
            return 0
        fi
    else
        warn "Wallpaper file does not exist: $wallpaper"
        return 0
    fi
}

# Update Starship config
update_starship() {
    if [ ! -f "${WAL_CACHE}/colors.sh" ]; then
        return
    fi
    
    source "${WAL_CACHE}/colors.sh"
    
    mkdir -p "${HOME}/.config/starship"
    
    cat > "${HOME}/.config/starship/wal.toml" << EOF
[character]
success_symbol = "[➜]($color2)"
error_symbol = "[✗]($color1)"

[git_branch]
symbol = " "
style = "bold $color4"

[git_status]
staged = "[✓]($color2)"
modified = "[✗]($color1)"

[directory]
style = "bold $color6"

[package]
style = "bold $color5"
EOF
}

# Update Shell colors
update_shell_colors() {
    if [ ! -f "${WAL_CACHE}/colors.sh" ]; then
        return
    fi
    
    source "${WAL_CACHE}/colors.sh"
    
    # Update Noctalia colors
    # Noctalia (4.7.6 as pinned in the flake) reads $XDG_CONFIG_HOME/noctalia/colors.json:
    # Commons/Color.qml watches it via FileView + watchChanges, so writing reloads live.
    # The old ~/.config/noctalia-shell/colors.conf was wrong in both directory and format
    # and never took effect.
    local noctalia_dir="${XDG_CONFIG_HOME:-$HOME/.config}/noctalia"
    if [ -d "$noctalia_dir" ]; then
        local noctalia_colors="$noctalia_dir/colors.json"
        # Write to a temp file and mv: FileView is watchChanges + 200ms debounce,
        # so overwriting in place can make it read a half-written JSON
        cat > "${noctalia_colors}.tmp" << EOF
{
  "mPrimary": "$color4",
  "mOnPrimary": "$background",
  "mSecondary": "$color5",
  "mOnSecondary": "$background",
  "mTertiary": "$color6",
  "mOnTertiary": "$background",
  "mError": "$color1",
  "mOnError": "$background",
  "mSurface": "$background",
  "mOnSurface": "$foreground",
  "mSurfaceVariant": "$color0",
  "mOnSurfaceVariant": "$color7",
  "mOutline": "$color8",
  "mShadow": "$background",
  "mHover": "$color0",
  "mOnHover": "$foreground"
}
EOF
        mv -f "${noctalia_colors}.tmp" "$noctalia_colors"
    fi

    # No DMS writing: dms-shell has no such ~/.config/dms-shell/colors.conf convention
    # (the package installs share/quickshell/dms and does dynamic theming through its
    # own matugen pipeline). The path was never verified, so it is dropped altogether.
}

# Main loop
main() {
    info "Starting wallpaper change watcher..."
    
    # Wait for filesystem to be ready
    sleep 5
    
    # Create necessary directories
    mkdir -p "$WALLPAPER_DIR"
    mkdir -p "$WAL_CACHE"
    
    # Get initial wallpaper
    last_wallpaper=$(get_current_wallpaper)
    last_modified=0
    
    if [ -n "$last_wallpaper" ] && [ -f "$last_wallpaper" ]; then
        last_modified=$(stat -c "%Y" "$last_wallpaper" 2>/dev/null || echo 0)
        info "Monitoring wallpaper: $(basename "$last_wallpaper")"
    fi
    
    while true; do
        current_wallpaper=$(get_current_wallpaper)
        
        if [ -n "$current_wallpaper" ] && [ -f "$current_wallpaper" ]; then
            current_modified=$(stat -c "%Y" "$current_wallpaper" 2>/dev/null || echo 0)
            
            # Check if wallpaper changed (path changed or file modification time changed)
            if [ "$current_wallpaper" != "$last_wallpaper" ] || [ "$current_modified" -ne "$last_modified" ]; then
                info "Wallpaper changed: $(basename "$last_wallpaper") -> $(basename "$current_wallpaper")"
                apply_colors "$current_wallpaper"
                
                last_wallpaper="$current_wallpaper"
                last_modified="$current_modified"
            fi
        fi
        
        # Extra check for pywal cache directory changes
        if [ -d "$WAL_CACHE" ]; then
            local cache_modified
            cache_modified=$(stat -c "%Y" "$WAL_CACHE" 2>/dev/null || echo 0)
            if [ "$cache_modified" -ne "$LAST_CACHE_MODIFIED" ]; then
                LAST_CACHE_MODIFIED="$cache_modified"
            fi
        fi
        
        sleep "$WATCH_INTERVAL"
    done
}

main "$@"
