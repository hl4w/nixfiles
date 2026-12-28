#!/usr/bin/env bash
# 共享库：Live 安装介质的 Nix 缓存配置
#
# 为什么单独成文件：
#   安装期真正决定下载源的是 Live ISO 的 /etc/nix/nix.conf（nixos-install
#   继承运行中 daemon 的配置），不是目标系统的 nix.settings。这份清单在
#   Nix 侧另有一份 lib/cache.nix，两者无法互相引用 —— shell 读不了 Nix
#   表达式，Nix 也不该去解析 shell。约定：清单只允许存在于这两处，改动时
#   必须同步。
#
#   此前 setup-disk{,_en}.sh 各自内联一份 heredoc，形成 4 份副本，而文档
#   一直写着"由 scripts/lib/nix-cache.sh 写入"——这就是那处漂移的根源。
#   现在两个脚本在 clone 仓库之后 source 本文件，内联副本已删除。
#
# 约定（本文件只定义函数，不执行任何动作）：
#   调用方必须先定义 info / warn / error。

# 与 lib/cache.nix 的 substituters / trusted-public-keys 逐项保持一致
NIX_CACHE_SUBSTITUTERS="https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://cache.nixos.org"
NIX_CACHE_TRUSTED_PUBLIC_KEYS="cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="

# ------------------------------------------------------------
# 写入 Live ISO 的 /etc/nix/nix.conf 并重启 daemon
#
# 只影响当前运行的安装介质；目标机的 /etc/nix/nix.conf 由
# modules/system/default.nix 的 nix.settings 声明式接管（首次
# nixos-rebuild 后生效），这里不写 /mnt 下的任何 nix.conf。
# ------------------------------------------------------------
nix_cache_write_live_conf() {
    local nix_conf="/etc/nix/nix.conf"

    info "写入 Live ISO 的 Nix 缓存配置（国内镜像优先）..."
    mkdir -p /etc/nix 2>/dev/null || true

    # Live ISO 的 overlayfs：/etc/nix 目录可写（新建文件能成功），但由
    # squashfs 带下来的已有 nix.conf 是只读文件，直接覆盖会失败。unlink
    # 在 overlayfs 上只在上层打 whiteout，所以先 rm -f 再写。
    if [ -e "$nix_conf" ] && ! rm -f "$nix_conf" 2>/dev/null; then
        # rm 也失败 —— 这个挂载点完全不允许修改，挂 tmpfs 兜底
        warn "无法删除已有的 $nix_conf，挂 tmpfs 提供可写层"
        mount -t tmpfs tmpfs /etc/nix 2>/dev/null \
            || error "无法让 /etc/nix 变得可写——请检查 Live ISO 是否以可写模式启动"
    fi

    # 覆盖式写入：Live ISO 的 nix.conf 是上游默认模板，没有自定义 substituters
    cat > "$nix_conf" << EOF
# --- gitea-nixfiles 注入的缓存配置（清单见 lib/cache.nix）---
substituters = $NIX_CACHE_SUBSTITUTERS
trusted-public-keys = $NIX_CACHE_TRUSTED_PUBLIC_KEYS
experimental-features = nix-command flakes
EOF

    # 重启 daemon 让它读新配置（Live ISO 里 nix-daemon 已经在跑）
    if command -v systemctl &> /dev/null && systemctl is-active --quiet nix-daemon 2>/dev/null; then
        systemctl restart nix-daemon 2>/dev/null \
            || warn "nix-daemon 重启失败（不影响，下次拉包自动读取新配置）"
    fi
    info "Nix 缓存配置已生效: $nix_conf"
}
