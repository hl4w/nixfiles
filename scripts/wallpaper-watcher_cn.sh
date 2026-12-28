#!/usr/bin/env bash
# Author: Silas Zhang (2026)
# shellcheck shell=bash
# 壁纸变化监听器
# 当壁纸文件变化时自动触发配色更新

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

# 配置变量
WALLPAPER_DIR="${HOME}/Pictures/Wallpapers"
WAL_CACHE="${HOME}/.cache/wal"
CURRENT_WALLPAPER_FILE="${WAL_CACHE}/wal"
WATCH_INTERVAL="${WATCH_INTERVAL:-5}"  # 检查间隔（秒），默认 5 秒以降低 CPU 占用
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

# 获取当前壁纸路径
get_current_wallpaper() {
    # pywal 的 ~/.cache/wal/wal 文件内容就是当前壁纸路径（纯文本，非 key=value）
    if [ -f "$CURRENT_WALLPAPER_FILE" ]; then
        local wp
        wp=$(head -n 1 "$CURRENT_WALLPAPER_FILE" | tr -d '"')
        [ -n "$wp" ] && echo "$wp" && return
    fi
    
    # 尝试从常见配置文件获取
    # Noctalia 不在此列：它把壁纸存在自己的 settings.json（JSON）里，
    # 由 shell 自己管理，这里读不到也不该读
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
    
    # 返回默认壁纸
    echo "${WALLPAPER_DIR}/default.jpg"
}

# 应用配色
apply_colors() {
    local wallpaper="$1"
    
    # 防止频繁触发
    local current_time=$(date +%s)
    if [ $((current_time - LAST_TRIGGER_TIME)) -lt 5 ]; then
        return
    fi
    LAST_TRIGGER_TIME=$current_time
    
    info "检测到壁纸变化，应用配色..."
    
    if [ -f "$wallpaper" ]; then
        # 使用 pywal 提取颜色并应用
        if command -v wal &> /dev/null; then
            info "使用 pywal 从壁纸提取颜色..."
            if ! wal -i "$wallpaper" 2>/dev/null; then
                warn "pywal 取色失败: $wallpaper"
                return 0
            fi

            # 生成终端模板（wal -t 会写 ~/.cache/wal/colors-<terminal>.ini）
            # foot/kitty/alacritty 在配置里 include 这些文件实现动态配色
            wal -t -o foot -o kitty -o alacritty >/dev/null 2>&1 || true

            # 生成 rofi 背景：先缩放到 75% 再 blur 50x30 得到模糊版
            # （参考 gitea-nixfiles25 的 wallpaper.sh），失败则退回原图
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
            
            # 更新额外配置
            update_starship
            update_shell_colors
        else
            warn "pywal 未安装，跳过取色"
            return 0
        fi
    else
        warn "壁纸文件不存在: $wallpaper"
        return 0
    fi
}

# 更新 Starship 配置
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

# 更新 Shell 配色
update_shell_colors() {
    if [ ! -f "${WAL_CACHE}/colors.sh" ]; then
        return
    fi
    
    source "${WAL_CACHE}/colors.sh"
    
    # 更新 Noctalia 配色
    # Noctalia（flake 锁定的 4.7.6）真正读的是 $XDG_CONFIG_HOME/noctalia/colors.json：
    # Commons/Color.qml 用 FileView + watchChanges 监听它，写入即热重载。
    # 旧的 ~/.config/noctalia-shell/colors.conf 目录名和格式都不对，从来没生效过。
    local noctalia_dir="${XDG_CONFIG_HOME:-$HOME/.config}/noctalia"
    if [ -d "$noctalia_dir" ]; then
        local noctalia_colors="$noctalia_dir/colors.json"
        # 先写临时文件再 mv：FileView 是 watchChanges + 200ms 防抖，
        # 原地覆盖可能被读到半截 JSON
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

    # DMS 不写：dms-shell 并没有 ~/.config/dms-shell/colors.conf 这种约定
    # （包内是 share/quickshell/dms，动态取色走它自己的 matugen 链路），
    # 路径未经验证，故删除而不是继续瞎写。
}

# 主循环
main() {
    info "启动壁纸变化监听器..."
    
    # 等待文件系统就绪
    sleep 5
    
    # 创建必要目录
    mkdir -p "$WALLPAPER_DIR"
    mkdir -p "$WAL_CACHE"
    
    # 获取初始壁纸
    last_wallpaper=$(get_current_wallpaper)
    last_modified=0
    
    if [ -n "$last_wallpaper" ] && [ -f "$last_wallpaper" ]; then
        last_modified=$(stat -c "%Y" "$last_wallpaper" 2>/dev/null || echo 0)
        info "监控壁纸: $(basename "$last_wallpaper")"
    fi
    
    while true; do
        current_wallpaper=$(get_current_wallpaper)
        
        if [ -n "$current_wallpaper" ] && [ -f "$current_wallpaper" ]; then
            current_modified=$(stat -c "%Y" "$current_wallpaper" 2>/dev/null || echo 0)
            
            # 检查壁纸是否变化（路径变化或文件修改时间变化）
            if [ "$current_wallpaper" != "$last_wallpaper" ] || [ "$current_modified" -ne "$last_modified" ]; then
                info "壁纸变化: $(basename "$last_wallpaper") -> $(basename "$current_wallpaper")"
                apply_colors "$current_wallpaper"
                
                last_wallpaper="$current_wallpaper"
                last_modified="$current_modified"
            fi
        fi
        
        # 额外检查 pywal 缓存目录变化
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