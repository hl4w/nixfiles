#!/usr/bin/env bash
# 共享库：Live 安装介质的 Nix 缓存配置
#
# 为什么单独成文件：
#   安装期真正决定下载源的是 Live ISO 的 /etc/nix/nix.conf（nixos-install
#   继承运行中 daemon 的配置），不是目标系统的 nix.settings。这份清单在
#   Nix 侧另有一份 lib/cache.nix，两者无法互相引用 —— shell 读不了 Nix
#   表达式，Nix 也不该去解析 shell。约定：正式清单只存在于这两处，改动时
#   必须同步。例外是 setup-disk{,_cn}.sh 里那份**降级兜底**清单：仅当本文件
#   缺失（仓库版本比安装脚本旧，clone 之后才发现）时使用，属版本错配路径，
#   不是常规路径；它的公钥与 substitutersCN 必须与 lib/cache.nix 逐字一致，
#   否则签名校验会失败。
#
#   此前 setup-disk{,_cn}.sh 各自内联一份 heredoc，形成 4 份副本，而文档
#   一直写着"由 scripts/lib/nix-cache_cn.sh 写入"——这就是那处漂移的根源。
#   现在两个脚本在 clone 仓库之后 source 本文件，内联副本已删除。
#
# 探测（可选，默认开启）：
#   写配置前并发探测三个源的 /nix-cache-info，按实测延迟重排顺序。
#   只影响本次安装的 Live 环境，不改 lib/cache.nix、不生成 Nix 文件、
#   不动目标系统配置；NIX_CACHE_PROBE=off 可跳过探测直接用静态顺序。
#
# 约定（本文件只定义函数，不执行任何动作）：
#   调用方必须先定义 info / warn / error。

# 静态清单（顺序 = 探测全部失败时的回落顺序）
# 与 lib/cache.nix 的 substitutersCN / trusted-public-keys 逐项保持一致
# （只对应国内档；海外档 substitutersGlobal 由目标系统的 region option 决定，
#  安装期不涉及 —— Live ISO 自身的出口位置由探测排序处理）
NIX_CACHE_SUBSTITUTORS="https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://cache.nixos.org"
NIX_CACHE_TRUSTED_PUBLIC_KEYS="cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="

# ------------------------------------------------------------
# 探测镜像并返回排序后的 substituters（空格分隔的单行）
#
# 规则：
#   1. 可达（HTTP 200）优先于不可达；可达的按 time_total 升序
#   2. 官方源 cache.nixos.org 参与同一套分组排序，但有阈值保护：
#      只有官方比最快的镜像**至少快 2 倍**（official*2 <= fastest_mirror）
#      时才前置；否则仍排在可达镜像之后（原位置）。理由见下方 THRESHOLD。
#   3. 任何异常（无 curl / DNS 失败 / 全部超时 / 结果数量对不上）
#      → 原样返回静态顺序，绝不返回空列表
#   4. NIX_CACHE_PROBE=off 直接返回静态顺序
#
# 作用范围（重要）：这里排出的顺序只用于 Live ISO 的 /etc/nix/nix.conf，
# 影响的是本次 nixos-install 的下载。部署之后的系统顺序来自
# modules/system/default.nix 的 nix.settings（即 lib/cache.nix 的静态列表），
# 与本函数无关 —— 海外/公司外网环境想长期改用官方源，要改 lib/cache.nix。
#
# THRESHOLD 为什么是 2 倍:
#   /nix-cache-info 只有几百字节，time_total 主要体现 DNS + 握手 + RTT，
#   测不出 NAR 吞吐。把"官方 RTT 略低"当成"更快"会让国内用户把跨境链路
#   当成提速（低 RTT、低带宽），代价很大；反过来，官方明显更慢时它本来就
#   排在后面，不需要额外规则。所以只在差距足够大（≥2 倍）时才让官方前置，
#   把"抖动导致的偶发 RTT 领先"挡在外面。
#
# 耗时：三个请求并发、各自 -m 3（DNS/TLS 都计入 -m），最坏 ≈ 3s。
# 输出失败时也只会落回静态顺序，不阻断安装。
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
        # 每源只探一次：-o /dev/null 不落盘，-w 只取 http_code 与总耗时
        ( curl -sS -o /dev/null -m 3 -w '%{http_code} %{time_total}' \
              "$s/nix-cache-info" > "$probe_dir/r$i" 2>/dev/null || true ) &
    done
    wait || true   # 任一探测失败都不影响流程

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
            # 非 200 / 超时 / 无输出：排到最后，但保留在列表里
            printf '1 999 %s %s\n' "$i" "$s" >> "$probe_dir/ranked"
        fi
    done

    # 官方源摘出来：位置由上面的 2 倍阈值决定，不是固定末尾
    official=""
    case "$static_list" in
        *cache.nixos.org*) official="https://cache.nixos.org" ;;
    esac

    ordered=$(sort -k1,1n -k2,2n "$probe_dir/ranked" 2>/dev/null | awk '{print $4}' || true)
    if [ -n "$official" ] && [ -n "$ordered" ]; then
        ordered=$(printf '%s\n' "$ordered" | grep -v -F -x "$official" || true)
    fi

    # 官方源是否前置：只有「可达」且「比最快镜像至少快 2 倍」才前置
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
                    # 没有任何可达镜像：官方是唯一可用源，直接前置
                    official_front=1
                elif awk -v o="$o_time" -v m="$m_time" 'BEGIN { exit !(o * 2 <= m) }'; then
                    official_front=1
                fi
            fi
        fi
    fi

    # 展平成单行：nix.conf 是逐行解析的，值里出现换行会把后面的 URL 当成
    # 一个"未知选项"静默忽略掉，等于悄悄丢掉镜像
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

    # 结果为空或数量与静态清单对不上 → 一律回落静态顺序
    if [ -z "$ordered" ] || [ "${count:-0}" -ne "$total" ]; then
        printf '%s\n' "$static_list"
        return 0
    fi

    printf '%s\n' "$ordered"
    return 0
}

# ------------------------------------------------------------
# 写入 Live ISO 的 /etc/nix/nix.conf 并重启 daemon
#
# 只影响当前运行的安装介质；目标机的 /etc/nix/nix.conf 由
# modules/system/default.nix 的 nix.settings 声明式接管（首次
# nixos-rebuild 后生效），这里不写 /mnt 下的任何 nix.conf。
# ------------------------------------------------------------
nix_cache_write_live_conf() {
    local nix_conf="/etc/nix/nix.conf"
    local substituters

    info "写入 Live ISO 的 Nix 缓存配置（国内镜像优先）..."

    # 探测一次延迟并据此排序；任何失败都落回静态清单
    info "探测镜像延迟（每源 ≤3s，NIX_CACHE_PROBE=off 可跳过）..."
    substituters=$(nix_cache_probe_substituters "$NIX_CACHE_SUBSTITUTORS")
    if [ -z "$substituters" ]; then
        substituters="$NIX_CACHE_SUBSTITUTORS"
    fi
    info "substituters 顺序: $substituters"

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
# --- nixfiles 注入的缓存配置（清单见 lib/cache.nix）---
substituters = $substituters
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
