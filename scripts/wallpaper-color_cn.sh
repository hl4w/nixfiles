#!/usr/bin/env bash
# Author: Silas Zhang (2026)
# shellcheck shell=bash
# 壁纸取色：用 pywal 取出的配色下发到终端、Shell 与编辑器配置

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

# Home Manager 会把项目里的壁纸复制到这个目录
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
    echo "壁纸取色配色脚本"
    echo ""
    echo "用法: $0 [选项]"
    echo ""
    echo "选项:"
    echo "  -h, --help          显示帮助信息"
    echo "  -w, --wallpaper <path>  指定壁纸路径"
    echo "  -d, --directory     从壁纸目录随机选择"
    echo "  -l, --list          列出可用壁纸"
    echo "  -c, --current       显示当前配色"
    echo "  -a, --apply         应用当前配色（不更换壁纸）"
    echo "  -s, --set <wallpaper>   设置指定壁纸并配色"
    echo ""
    echo "环境变量:"
    echo "  WALLPAPER_DIR   壁纸目录（默认: ~/Pictures/Wallpapers）"
    echo "  WAL_CACHE       pywal 缓存目录（默认: ~/.cache/wal）"
}

list_wallpapers() {
    if [ ! -d "$WALLPAPER_DIR" ]; then
        error "壁纸目录不存在 - $WALLPAPER_DIR"
        exit 1
    fi
    
    echo "可用壁纸:"
    echo "------------------------"
    
    # 用数组拼 find 参数，保证带引号的模式原样传给 find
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
    echo "共 $count 张壁纸"
}

show_current_colors() {
    if [ ! -f "$COLOR_FILE" ]; then
        error "配色文件不存在，请先运行取色"
        exit 1
    fi
    
    echo "当前配色:"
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
# 自动生成的 pywal 配色配置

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

# Noctalia（flake 锁定的 noctalia-shell 4.7.6）的自定义配色读
# $XDG_CONFIG_HOME/noctalia/colors.json（Commons/Settings.qml 的 configDir）；
# Commons/Color.qml 用 FileView + watchChanges 监听它，写入即热重载。
# 格式是 JSON，键名沿用 Material Design 3 命名并统一加 m 前缀，共 16 个键。
# 旧写法 ~/.config/noctalia-shell/colors.conf 目录名和格式都不对，从来没被读过。
update_shell_colors() {
    [ ! -f "$COLOR_FILE" ] && return

    source "$COLOR_FILE"

    local noctalia_dir="${XDG_CONFIG_HOME:-$HOME/.config}/noctalia"
    if [ -d "$noctalia_dir" ]; then
        local noctalia_colors="$noctalia_dir/colors.json"
        # 先写临时文件再 mv：Noctalia 的 FileView 是 watchChanges + 200ms 防抖，
        # 直接原地覆盖有概率让它读到写了一半的 JSON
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
        success "Noctalia 配色已更新"
    fi

    # DMS 不写：dms-shell 并没有 ~/.config/dms-shell/colors.conf 这种约定（包内是
    # share/quickshell/dms，动态取色走它自己的 matugen 链路），路径未经验证，
    # 故删除而不是继续瞎写。
}

update_neovim() {
    [ ! -d "${HOME}/.config/nvim" ] && return
    
    source "$COLOR_FILE"
    
    mkdir -p "${HOME}/.config/nvim/colors"
    cat > "${HOME}/.config/nvim/colors/wal.vim" << EOF
" 自动生成的 pywal Neovim 配色
set background=dark

hi clear
if exists("syntax_on")
  syntax reset
endif

let g:colors_name = "wal"

" 基础颜色
hi Normal guifg=$foreground guibg=$background
hi Cursor guifg=$background guibg=$cursor
hi LineNr guifg=$color8 guibg=$background
hi Comment guifg=$color8 guibg=NONE italic

" 语法高亮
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

" 搜索高亮
hi Search guifg=$background guibg=$color3
hi IncSearch guifg=$background guibg=$color3

" 状态行
hi StatusLine guifg=$foreground guibg=$color8
hi StatusLineNC guifg=$color8 guibg=$color9

" 折叠
hi Folded guifg=$color8 guibg=$color9
hi FoldColumn guifg=$color8 guibg=$background

" 括号匹配
hi MatchParen guifg=$color15 guibg=$color9

" 诊断
hi DiagnosticError guifg=$color1
hi DiagnosticWarn guifg=$color3
hi DiagnosticInfo guifg=$color4
hi DiagnosticHint guifg=$color6
EOF
}

set_wallpaper() {
    local wallpaper="$1"
    
    # Hyprland 下通过 hyprpaper 设置；空监视器名表示应用到所有显示器
    if command -v hyprctl &> /dev/null; then
        hyprctl hyprpaper unload all >/dev/null 2>&1 || true
        hyprctl hyprpaper preload "$wallpaper" >/dev/null 2>&1 || true
        hyprctl hyprpaper wallpaper ",$wallpaper" >/dev/null 2>&1 || true
        success "壁纸已设置 (Hyprland/hyprpaper)"
    else
        warning "未检测到 Hyprland，跳过壁纸设置（仅更新配色）"
    fi
}

apply_colors() {
    if [ ! -f "$COLOR_FILE" ]; then
        error "配色文件不存在，请先运行取色"
        exit 1
    fi
    
    info "应用配色..."
    
    # 用缓存里的配色重新渲染所有模板
    wal -R 2>/dev/null || true
    
    update_starship
    update_terminal
    update_neovim
    update_shell_colors
    
    success "配色已应用！"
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
                    error "选项 $1 缺少壁纸路径"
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
                    error "选项 $1 缺少壁纸名称"
                fi
                wallpaper="$2"
                action="set"
                shift
                ;;
            *)
                error "未知选项: $1"
                ;;
        esac
        shift
    done
    
    # 仅在需要取色的动作中检查 pywal（-h/-l/-c 已提前退出）
    if ! command -v wal &> /dev/null; then
        error "pywal 未安装，请在 Home Manager 配置中启用 pywal"
    fi
    
    # 创建必要的目录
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
                error "壁纸目录中没有找到壁纸文件"
                exit 1
            fi
            
            wallpaper="${wallpapers[RANDOM % ${#wallpapers[@]}]}"
            info "随机选择壁纸: $(basename "$wallpaper")"
            ;;
        
        set)
            if [ -z "$wallpaper" ]; then
                wallpaper="${WALLPAPER_DIR}/${DEFAULT_WALLPAPER}"
                if [ ! -f "$wallpaper" ]; then
                    error "默认壁纸不存在 - $wallpaper"
                    exit 1
                fi
                info "使用默认壁纸: $DEFAULT_WALLPAPER"
            else
                if [ ! -f "$wallpaper" ]; then
                    wallpaper="${WALLPAPER_DIR}/${wallpaper}"
                    if [ ! -f "$wallpaper" ]; then
                        error "壁纸不存在 - $wallpaper"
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
    
    info "从壁纸提取颜色: $(basename "$wallpaper")"
    wal -i "$wallpaper"

    apply_colors
    
    set_wallpaper "$wallpaper"
    
    echo ""
    success "完成！配色已根据壁纸自动调整。"
}

main "$@"