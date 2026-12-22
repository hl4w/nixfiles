#!/usr/bin/env bash
# 共享库：把内网缓存配置写进 Live ISO 的 /etc/nix/nix.conf
#
# 为什么需要：
#   nixos-install / nix run / nix-env 都通过本机 nix-daemon 取包，daemon 只读
#   /etc/nix/nix.conf。Live ISO 自带的那份只有 cache.nixos.org，不写这个文件，
#   安装阶段就完全用不上内网缓存 —— 而 disko / nixpkgs 的下载恰恰发生在这一步。
#
# 谁在用：
#   - scripts/install-disk.sh（仓库已在本地，直接 source 本库）
#   - scripts/setup-disk{,_en}.sh 内有一份**等价的内联实现**：那个脚本在
#     clone 仓库**之前**就要写这份配置，此时 scripts/lib/ 还不存在，无法 source。
#     所以取值在本库、setup-disk.sh 两处各有一份，改动时必须同步。
#
# 调用约定：
#   调用方需已定义 info / warn（未定义时本库提供兜底实现）。
#   返回非 0 表示写配置失败，由调用方决定是否致命（建议致命：否则会静默退化成
#   只用官方源，安装慢到以为卡死）。
#
# 取值来源（三处必须一致）：
#   flake.nix 的 nixConfig.extra-substituters / extra-trusted-public-keys
#   modules/system/default.nix 的 nix.settings 兜底列表

# 内网缓存 + 国内镜像 + 官方兜底（顺序即优先级）
NIX_CACHE_SUBSTITUTERS="http://10.3.2.89/nixos2605 https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://mirrors.bfsu.edu.cn/nix-channels/store https://cache.nixos.org"
NIX_CACHE_TRUSTED_KEYS="nixos2605:Z6j7XFbGt5AczhhYUqSCt2SUrbqGQbbL306sej1QbKY= cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="

# 调用方可能没定义这两个函数（本库要能被独立 source）
if ! declare -F info >/dev/null 2>&1; then info() { echo "[INFO] $*"; }; fi
if ! declare -F warn >/dev/null 2>&1; then warn() { echo "[WARN] $*" >&2; }; fi

# 写入并生效，参数可选：目标路径（默认 /etc/nix/nix.conf）
nix_cache_ensure_live_conf() {
    local conf="${1:-/etc/nix/nix.conf}"
    local dir
    dir=$(dirname -- "$conf")

    if [ "$(id -u)" != 0 ]; then
        warn "写入 $conf 需要 root（当前非 root，跳过缓存注入）"
        return 1
    fi

    info "写入 Live ISO 的 Nix 缓存配置（内网缓存优先）..."
    mkdir -p "$dir" 2>/dev/null || true

    # Live ISO 的 overlayfs：目录可写、新建文件可写，但 squashfs 带下来的已有
    # nix.conf 是只读的，直接覆盖会报 "Read-only file system"。
    # rm -f 在 overlayfs 上只是在 upper 层打一个 whiteout，不触碰只读底层，
    # 删掉之后再创建就是全新文件，不受只读限制。
    if [ -e "$conf" ] && ! rm -f "$conf" 2>/dev/null; then
        warn "无法删除已有的 $conf，挂 tmpfs 提供可写层"
        mount -t tmpfs tmpfs "$dir" 2>/dev/null \
            || { warn "无法让 $dir 变得可写——请检查 Live ISO 是否以可写模式启动"; return 1; }
    fi

    # 变量展开写入（值集中在文件顶部，避免散落）
    cat > "$conf" <<NIXEOF
# --- gitea-nixfiles 注入的缓存配置（scripts/lib/nix-cache.sh）---
substituters = $NIX_CACHE_SUBSTITUTERS
trusted-public-keys = $NIX_CACHE_TRUSTED_KEYS
experimental-features = nix-command flakes
NIXEOF

    [ -s "$conf" ] || { warn "写入 $conf 失败（文件为空）"; return 1; }

    # 让已经在跑的 daemon 读到新配置。NixOS 的 nix-daemon 是 socket 激活的，
    # 新连接本来就会重读配置，所以这里失败也不影响后续拉包。
    if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet nix-daemon 2>/dev/null; then
        systemctl restart nix-daemon 2>/dev/null \
            || warn "nix-daemon 重启失败（不影响，新连接会自动读取新配置）"
    fi

    info "Nix 缓存配置已生效: $conf"
    return 0
}
