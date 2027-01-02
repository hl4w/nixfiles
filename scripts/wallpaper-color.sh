#!/usr/bin/env bash
# Author: Silas Zhang (2026)
# shellcheck shell=bash
# Wallpaper color extraction: pywal palette -> terminal, shell and editor configs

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

# Home Manager copies the repo wallpapers into this directory
WALLPAPER_DIR="${HOME}/Pictures/Wallpapers"
DEFAULT_WALLPAPER="default.jpg"
WAL_CACHE="${HOME}/.cache/wal"
COLOR_FILE="${WAL_CACHE}/colors.sh"

SUPPORTED_FORMATS=("jpg" "jpeg" "png" "gif" "webp")

COLOR_NAMES=(
    "background"
    "foreground"
    "cursor"
    "color0"
    "color1"
    "color2"
    "color3"
    "color4"
    "color5"
    "color6"
    "color7"
    "color8"
    "color9"
    "color10"
    "color11"
    "color12"
    "color13"
    "color14"
    "color15"
)

info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

success() {
    echo -e "${GREEN}[OK]${NC} $1"
}

warning() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
    exit 1
}

show_help() {
    echo "Wallpaper Color Extraction Script"
    echo ""
    echo "Usage: $0 [options]"
    echo ""
    echo "Options:"
    echo "  -h, --help          Show this help message"
    echo "  -w, --wallpaper <path>  Specify wallpaper path"
    echo "  -d, --directory     Randomly select from wallpaper directory"
    echo "  -l, --list          List available wallpapers"
    echo "  -c, --current       Show current color scheme"
    echo "  -a, --apply         Apply current color scheme (without changing wallpaper)"
    echo "  -s, --set <wallpaper>   Set specified wallpaper and apply colors"
    echo ""
    echo "Environment Variables:"
    echo "  WALLPAPER_DIR   Wallpaper directory (default: ~/Pictures/Wallpapers)"
    echo "  WAL_CACHE       pywal cache directory (default: ~/.cache/wal)"
}

list_wallpapers() {
    if [ ! -d "$WALLPAPER_DIR" ]; then
        error "Wallpaper directory does not exist - $WALLPAPER_DIR"
        exit 1
    fi
    
    echo "Available wallpapers:"
    echo "------------------------"
    
    # Build find arguments as an array so quoted patterns reach find correctly
    local find_args=(-name "*.${SUPPORTED_FORMATS[0]}")
    for fmt in "${SUPPORTED_FORMATS[@]:1}"; do
        find_args+=(-o -name "*.$fmt")
    done

    find "$WALLPAPER_DIR" -maxdepth 1 -type f \( "${find_args[@]}" \) | \
        sort | \
        while read -r file; do
            local name size
            name=$(basename "$file")
            size=$(du -h "$file" | cut -f1)
            printf "  %-30s %s\n" "$name" "$size"
        done

    local count
    count=$(find "$WALLPAPER_DIR" -maxdepth 1 -type f \( "${find_args[@]}" \) | wc -l)
    echo "------------------------"
    echo "Total: $count wallpapers"
}

show_current_colors() {
    if [ ! -f "$COLOR_FILE" ]; then
        error "Color file does not exist, please run color extraction first"
        exit 1
    fi
    
    echo "Current colors:"
    echo "------------------------"
    source "$COLOR_FILE"
    
    local i=0
    for color_name in "${COLOR_NAMES[@]}"; do
        local var_name="$color_name"
        if [ $i -gt 2 ]; then
            var_name="color$((i-3))"
        fi
        local color_value="${!var_name}"
        printf "  %-12s %s\n" "$color_name:" "$color_value"
        i=$((i + 1))
    done
}

update_starship() {
    [ ! -f "$COLOR_FILE" ] && return
    
    source "$COLOR_FILE"
    
    mkdir -p "${HOME}/.config/starship"
    
    cat > "${HOME}/.config/starship/wal.toml" << EOF
# Auto-generated pywal color config

[character]
success_symbol = "[➜]($color2)"
error_symbol = "[✗]($color1)"

[git_branch]
symbol = " "
style = "bold $color4"

[git_status]
ahead = "⇡"
behind = "⇣"
conflicted = "⚔"
deleted = "✗"
renamed = "➜"
staged = "[✓]($color2)"
modified = "[✗]($color1)"
untracked = "?"

[directory]
style = "bold $color6"

[package]
style = "bold $color5"

[nodejs]
style = "bold $color3"

[python]
style = "bold $color3"

[rust]
style = "bold $color6"

[nix_shell]
style = "bold $color5"

[cmd_duration]
style = "bold $color2"

[exit_code]
style = "bold $color1"
EOF
}

update_terminal() {
    if [ -f "${HOME}/.config/alacritty/alacritty.toml" ]; then
        wal -t -o alacritty 2>/dev/null || true
    fi
    
    if [ -f "${HOME}/.config/kitty/kitty.conf" ]; then
        wal -t -o kitty 2>/dev/null || true
    fi
    
    if [ -f "${HOME}/.config/foot/foot.ini" ]; then
        wal -t -o foot 2>/dev/null || true
    fi
}

# Noctalia (noctalia-shell 4.7.6, the version pinned in the flake) reads its custom colors
# from $XDG_CONFIG_HOME/noctalia/colors.json (configDir in Commons/Settings.qml);
# Commons/Color.qml watches it via FileView + watchChanges, so writing reloads live.
# Format is JSON, Material Design 3 key names with an `m` prefix, 16 keys in total.
# The old ~/.config/noctalia-shell/colors.conf had the wrong dir and format, never used.
update_shell_colors() {
    [ ! -f "$COLOR_FILE" ] && return

    source "$COLOR_FILE"

    local noctalia_dir="${XDG_CONFIG_HOME:-$HOME/.config}/noctalia"
    if [ -d "$noctalia_dir" ]; then
        local noctalia_colors="$noctalia_dir/colors.json"
        # Write to a temp file and mv: Noctalia's FileView is watchChanges + 200ms debounce,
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
        success "Noctalia colors updated"
    fi

    # No DMS writing: dms-shell has no ~/.config/dms-shell/colors.conf convention (the
    # package installs share/quickshell/dms and themes itself via matugen), and the path
    # was never verified, so it is dropped instead of written blindly.
}

update_neovim() {
    [ ! -d "${HOME}/.config/nvim" ] && return
    
    source "$COLOR_FILE"
    
    mkdir -p "${HOME}/.config/nvim/colors"
    cat > "${HOME}/.config/nvim/colors/wal.vim" << EOF
" Auto-generated pywal Neovim colors
set background=dark

hi clear
if exists("syntax_on")
  syntax reset
endif

let g:colors_name = "wal"

" Basic colors
hi Normal guifg=$foreground guibg=$background
hi Cursor guifg=$background guibg=$cursor
hi LineNr guifg=$color8 guibg=$background
hi Comment guifg=$color8 guibg=NONE italic

" Syntax highlighting
hi Constant guifg=$color11
hi String guifg=$color11
hi Character guifg=$color11
hi Number guifg=$color11
hi Boolean guifg=$color11
hi Float guifg=$color11

hi Identifier guifg=$color7
hi Function guifg=$color4
hi Statement guifg=$color5
hi Keyword guifg=$color5
hi Operator guifg=$color5
hi Exception guifg=$color5

hi PreProc guifg=$color6
hi Include guifg=$color6
hi Define guifg=$color6
hi Macro guifg=$color6
hi PreCondit guifg=$color6

hi Type guifg=$color3
hi StorageClass guifg=$color3
hi Structure guifg=$color3
hi Typedef guifg=$color3

hi Special guifg=$color13
hi SpecialChar guifg=$color13
hi Tag guifg=$color13
hi Delimiter guifg=$color8
hi SpecialComment guifg=$color8
hi Debug guifg=$color1

" Search highlighting
hi Search guifg=$background guibg=$color3
hi IncSearch guifg=$background guibg=$color3

" Status line
hi StatusLine guifg=$foreground guibg=$color8
hi StatusLineNC guifg=$color8 guibg=$color9

" Folding
hi Folded guifg=$color8 guibg=$color9
hi FoldColumn guifg=$color8 guibg=$background

" Parenthesis matching
hi MatchParen guifg=$color15 guibg=$color9

" Diagnostics
hi DiagnosticError guifg=$color1
hi DiagnosticWarn guifg=$color3
hi DiagnosticInfo guifg=$color4
hi DiagnosticHint guifg=$color6
EOF
}

set_wallpaper() {
    local wallpaper="$1"
    
    # Under Hyprland use hyprpaper; an empty monitor name applies to all outputs
    if command -v hyprctl &> /dev/null; then
        hyprctl hyprpaper unload all >/dev/null 2>&1 || true
        hyprctl hyprpaper preload "$wallpaper" >/dev/null 2>&1 || true
        hyprctl hyprpaper wallpaper ",$wallpaper" >/dev/null 2>&1 || true
        success "Wallpaper set (Hyprland/hyprpaper)"
    else
        warning "Hyprland not detected, skipping wallpaper change (colors only)"
    fi
}

apply_colors() {
    if [ ! -f "$COLOR_FILE" ]; then
        error "Color file does not exist, please run color extraction first"
        exit 1
    fi
    
    info "Applying colors..."
    
    # Re-apply the cached palette to every template
    wal -R 2>/dev/null || true
    
    update_starship
    update_terminal
    update_neovim
    update_shell_colors
    
    success "Colors applied!"
}

main() {
    local action="apply"
    local wallpaper=""
    
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help)
                show_help
                exit 0
                ;;
            -w|--wallpaper)
                if [ -z "${2:-}" ]; then
                    error "Option $1 requires a wallpaper path"
                fi
                wallpaper="$2"
                action="set"
                shift
                ;;
            -d|--directory)
                action="random"
                ;;
            -l|--list)
                list_wallpapers
                exit 0
                ;;
            -c|--current)
                show_current_colors
                exit 0
                ;;
            -a|--apply)
                action="apply"
                ;;
            -s|--set)
                if [ -z "${2:-}" ]; then
                    error "Option $1 requires a wallpaper name"
                fi
                wallpaper="$2"
                action="set"
                shift
                ;;
            *)
                error "Unknown option: $1"
                ;;
        esac
        shift
    done
    
    # Only require pywal for actions that need color extraction (-h/-l/-c already exit)
    if ! command -v wal &> /dev/null; then
        error "pywal is not installed, enable pywal in your Home Manager configuration"
    fi
    
    # Create necessary directories
    mkdir -p "$WALLPAPER_DIR"
    mkdir -p "$WAL_CACHE"
    
    case "$action" in
        random)
            local wallpapers=()
            for fmt in "${SUPPORTED_FORMATS[@]}"; do
                for file in "$WALLPAPER_DIR"/*."$fmt"; do
                    [ -f "$file" ] && wallpapers+=("$file")
                done
            done
            
            if [ ${#wallpapers[@]} -eq 0 ]; then
                error "No wallpaper files found in wallpaper directory"
                exit 1
            fi
            
            wallpaper="${wallpapers[RANDOM % ${#wallpapers[@]}]}"
            info "Randomly selected wallpaper: $(basename "$wallpaper")"
            ;;
        
        set)
            if [ -z "$wallpaper" ]; then
                wallpaper="${WALLPAPER_DIR}/${DEFAULT_WALLPAPER}"
                if [ ! -f "$wallpaper" ]; then
                    error "Default wallpaper does not exist - $wallpaper"
                    exit 1
                fi
                info "Using default wallpaper: $DEFAULT_WALLPAPER"
            else
                if [ ! -f "$wallpaper" ]; then
                    wallpaper="${WALLPAPER_DIR}/${wallpaper}"
                    if [ ! -f "$wallpaper" ]; then
                        error "Wallpaper does not exist - $wallpaper"
                        exit 1
                    fi
                fi
            fi
            ;;
        
        apply)
            apply_colors
            exit 0
            ;;
    esac
    
    info "Extracting colors from wallpaper: $(basename "$wallpaper")"
    wal -i "$wallpaper"

    apply_colors
    
    set_wallpaper "$wallpaper"
}

main "$@"
