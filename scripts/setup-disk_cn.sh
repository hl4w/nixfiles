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
set -euo pipefail

# 颜色输出
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

info() { echo -e "${BLUE}[INFO]${NC} $*"; }
success() { echo -e "${GREEN}[SUCCESS]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; exit 1; }

confirm() {
    if [ "$NON_INTERACTIVE" = "true" ]; then
        return 0
    fi
    read -p "$1 (y/n) " -n 1 -r
    echo
    [[ $REPLY =~ ^[Yy]$ ]]
}

usage() {
    echo "用法: $0 [选项] <磁盘设备> <主机名> <用户名>"
    echo
    echo "选项:"
    echo "  -h, --help          显示此帮助信息"
    echo "  -y, --yes           非交互式模式，自动确认所有提示"
    echo "  -f, --force-reformat 跳过清盘确认，并追加更彻底的 GPT 残留清除（不忽略复检失败）"
    echo "  -e, --crypto        使用 LUKS2 加密（默认不加密）"
    echo "  -r, --repo-url      指定配置仓库 URL"
    echo "  -T, --host-type     指定主机类型: desktop/laptop/server"
    echo "  -W, --wm            指定窗口管理器: hyprland/niri"
    echo "  -S, --shell         指定桌面 Shell: dms/noctalia"
    echo "  -R, --cache-region  指定二进制缓存源档位: cn/global（默认 cn）"
    echo "                        global = 海外/公司外网只留官方源 cache.nixos.org"
    echo "  -L, --locale        指定目标系统语言: en_US/zh_CN（默认 en_US）"
    echo "                        zh_CN = 中文系统 + Fcitx5(WowType)中文输入法"
    echo "                        en_US = 英文系统，无输入法"
    echo "                        只影响装出来的系统，不改变本脚本自身的提示语言"
    echo "  -Z, --timezone      指定目标系统时区，如 Asia/Shanghai（默认取当前环境时区）"
    echo "                        可用 timedatectl list-timezones 查看合法取值"
    echo
    echo "说明:"
    echo "  未指定 -T/-W/-S 时，在交互终端中会提示选择（直接回车使用默认值）；"
    echo "  使用 -y 或 stdin 非终端时按默认值 desktop/niri/noctalia 处理。"
    echo
    echo "  -y 只决定「是否询问」，-f 只决定「清盘前是否再确认 / 是否加强清除」，两者独立；"
    echo "  无论是否 -f，清理后都会复检该盘：仍有挂载 / swap / 文件系统签名残留时，"
    echo "  脚本会列出占用者并报错退出，不会带着残留继续分区。"
    echo
    echo "示例:"
    echo "  $0 -y /dev/nvme0n1 my-desktop john"
    echo "  $0 -y -T desktop -W niri -S noctalia /dev/nvme0n1 my-desktop john"
    exit 0
}

# 根据设备名推导分区名：nvme/mmcblk/loop 需要 p1，sda/vda 直接用 1
part_name() {
    local disk="$1" index="$2"
    case "$disk" in
        /dev/nvme*|/dev/mmcblk*|/dev/loop*) echo "${disk}p${index}" ;;
        *) echo "${disk}${index}" ;;
    esac
}

# 校验显式传入的取值是否在允许列表内
# 用法: validate_choice <名称> <取值> <允许值...>
validate_choice() {
    local name="$1" value="$2"
    shift 2
    local allowed
    for allowed in "$@"; do
        [ "$value" = "$allowed" ] && return 0
    done
    error "$name 取值无效: $value（可选: $*）"
}

# 交互式选择：仅在交互终端且非 -y 模式时提示，结果输出到 stdout
# 用法: prompt_choice <提示语> <默认值> <可选值...>
prompt_choice() {
    local prompt="$1" default="$2" choice opt i
    shift 2
    local options=("$@")

    # 非交互模式或 stdin 不是终端时直接返回默认值，避免自动化流程卡住
    if [ "$NON_INTERACTIVE" = true ] || [ ! -t 0 ]; then
        warn "未指定，使用默认值: $default" >&2
        echo "$default"
        return 0
    fi

    while true; do
        echo -e "${YELLOW}${prompt}${NC}" >&2
        i=1
        for opt in "${options[@]}"; do
            if [ "$opt" = "$default" ]; then
                echo "  $i) $opt（默认）" >&2
            else
                echo "  $i) $opt" >&2
            fi
            i=$((i + 1))
        done
        printf "请选择 [1-%d，直接回车使用默认值 %s]: " "${#options[@]}" "$default" >&2
        read -r choice || choice=""

        # 空输入：使用默认值
        if [ -z "$choice" ]; then
            echo "$default"
            return 0
        fi
        # 数字编号
        if [[ "$choice" =~ ^[0-9]+$ ]] && [ "$choice" -ge 1 ] && [ "$choice" -le "${#options[@]}" ]; then
            echo "${options[$((choice - 1))]}"
            return 0
        fi
        # 直接输入名称
        for opt in "${options[@]}"; do
            if [ "$choice" = "$opt" ]; then
                echo "$opt"
                return 0
            fi
        done
        warn "无效选择: $choice，请重新输入" >&2
    done
}

# 默认值
NON_INTERACTIVE=false
FORCE_REFORMAT=false
USE_ENCRYPTION=false
REPO_URL="https://gitee.com/hl4w/nixfiles.git"
HOST_TYPE=""
WINDOW_MANAGER=""
DESKTOP_SHELL=""
# 二进制缓存源档位；空 = 不传，由 install_cn.sh 用默认值 cn
CACHE_REGION=""
# 目标系统语言 / 时区；空 = 不传（克隆仓库后再问，因为预置主机是否需要提问
# 取决于 hosts/<名>/configuration.nix 是否已存在）
LOCALE=""
TIMEZONE=""

# 解析命令行参数
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            usage
            ;;
        -y|--yes)
            NON_INTERACTIVE=true
            shift
            ;;
        -f|--force-reformat)
            FORCE_REFORMAT=true
            shift
            ;;
        -e|--crypto)
            USE_ENCRYPTION=true
            info "启用 LUKS2 磁盘加密"
            shift
            ;;
        -r|--repo-url)
            [ -n "${2:-}" ] || error "选项 $1 缺少参数"
            REPO_URL="$2"
            shift 2
            ;;
        -T|--host-type)
            [ -n "${2:-}" ] || error "选项 $1 缺少参数"
            HOST_TYPE="$2"
            shift 2
            ;;
        -W|--wm)
            [ -n "${2:-}" ] || error "选项 $1 缺少参数"
            WINDOW_MANAGER="$2"
            shift 2
            ;;
        -S|--shell)
            [ -n "${2:-}" ] || error "选项 $1 缺少参数"
            DESKTOP_SHELL="$2"
            shift 2
            ;;
        -R|--cache-region)
            [ -n "${2:-}" ] || error "选项 $1 缺少档位参数（cn/global）"
            CACHE_REGION="$2"
            shift 2
            ;;
        -L|--locale)
            [ -n "${2:-}" ] || error "选项 $1 缺少语言参数（en_US/zh_CN）"
            LOCALE="$2"
            shift 2
            ;;
        -Z|--timezone)
            [ -n "${2:-}" ] || error "选项 $1 缺少时区参数（如 Asia/Shanghai）"
            TIMEZONE="$2"
            shift 2
            ;;
        *)
            # 位置参数
            break
            ;;
    esac
done

# 检查位置参数
if [ $# -ne 3 ]; then
    echo "错误: 缺少必需参数" >&2
    echo >&2
    usage
fi

DISK="$1"
TARGET_HOSTNAME="$2"
TARGET_USERNAME="$3"

# 前置校验：root 权限、设备存在且为块设备
if [ "$(id -u)" != "0" ]; then
    error "必须以 root 用户运行此脚本"
fi

[ -e "$DISK" ] || error "磁盘设备不存在: $DISK"
[ -b "$DISK" ] || error "指定的路径不是块设备: $DISK"

# 校验显式传入的取值，避免把非法值静默传给 install_cn.sh
if [ -n "$HOST_TYPE" ]; then
    validate_choice "主机类型" "$HOST_TYPE" desktop laptop server
fi
if [ -n "$WINDOW_MANAGER" ]; then
    validate_choice "窗口管理器" "$WINDOW_MANAGER" hyprland niri
fi
if [ -n "$DESKTOP_SHELL" ]; then
    validate_choice "桌面 Shell" "$DESKTOP_SHELL" dms noctalia
fi
if [ -n "$CACHE_REGION" ]; then
    validate_choice "缓存源档位" "$CACHE_REGION" cn global
fi
if [ -n "$LOCALE" ]; then
    validate_choice "系统语言" "$LOCALE" en_US zh_CN
fi
# 时区名来自 tz 数据库，完整校验在克隆后用 host_config_valid_timezone 做；
# 这里先排掉明显非法的形状（含空格），避免拼错的值进到生成的 configuration.nix
if [ -n "$TIMEZONE" ]; then
    case "$TIMEZONE" in
        ''|*' '*) error "无效的时区: $TIMEZONE（不能包含空格）" ;;
    esac
fi

# HOST_TYPE/WINDOW_MANAGER/DESKTOP_SHELL 的交互提示延后到仓库克隆之后：
# 克隆完成后才能判断目标主机是否为仓库预置（如 demo），预置主机跳过交互。

# 显示配置摘要
info "=========================================="
info "      HL4W NixOS Disk Setup Utility"
info "=========================================="
echo
info "配置参数:"
info "  磁盘设备:      $DISK"
info "  主机名:        $TARGET_HOSTNAME"
info "  用户名:        $TARGET_USERNAME"
info "  加密:          $(if [ "$USE_ENCRYPTION" = true ]; then echo "启用"; else echo "禁用"; fi)"
info "  仓库 URL:      $REPO_URL"
if [ -n "$HOST_TYPE" ]; then
    info "  主机类型:      $HOST_TYPE"
fi
if [ -n "$WINDOW_MANAGER" ]; then
    info "  窗口管理器:    $WINDOW_MANAGER"
fi
if [ -n "$DESKTOP_SHELL" ]; then
    info "  桌面 Shell:    $DESKTOP_SHELL"
fi
if [ -n "$LOCALE" ]; then
    info "  目标语言:      $LOCALE"
fi
if [ -n "$TIMEZONE" ]; then
    info "  时区:          $TIMEZONE"
fi
echo

# 清盘确认
# -f/--force-reformat 表示「已知盘上有数据，直接清空」，跳过本步确认。
# 跳过确认不影响下面的「清理结果复检」：复检照常执行，异常时照样报错退出。
if [ "$FORCE_REFORMAT" = true ]; then
    warn "已指定 --force-reformat：跳过清盘确认，直接清空 $DISK"
elif ! confirm "此操作将清除 $DISK 上的所有数据！继续?"; then
    info "操作已取消"
    exit 0
fi

# 卸载已挂载的分区，并清理所有 LVM / LUKS 残留
# 真实环境可能存在非默认名称的 VG / cryptsetup mapping，清理范围不能限于脚本自建的
# 所有操作都加 timeout：stale mount / 断开的设备会让 umount 卡住 2 分钟
info "清理已有挂载、LVM 和 LUKS 设备..."
# 打印设备/挂载点的占用者，供失败时给出可执行线索
report_busy() {
    local what="$1" child child_path mp
    echo >&2
    echo "占用者诊断: $what" >&2
    echo "  findmnt -R $what:" >&2
    timeout 5 findmnt -R "$what" 2>&1 | sed 's/^/    /' >&2 || true
    # $what 本身不是挂载点时（如 /dev/vg 这类 LVM 卷组路径），
    # findmnt -R 没有输出，需再扫它名下所有子设备的挂载点
    if [ -b "$what" ] || [ -d "$what" ]; then
        local any_child=false
        for child in $(timeout 5 lsblk -sno NAME "$what" 2>/dev/null); do
            child_path="/dev/$child"
            [ -b "$child_path" ] || continue
            mp="$(timeout 5 findmnt -no TARGET -S "$child_path" 2>/dev/null)"
            if [ -n "$mp" ]; then
                any_child=true
                echo "    $child_path 挂载于: $mp" >&2
            fi
        done
        if [ "$any_child" = true ]; then
            echo "  （$what 下有子设备仍挂载，见上方）" >&2
        fi
    fi
    echo "  fuser -vm $what:" >&2
    timeout 5 fuser -vm "$what" 2>&1 | sed 's/^/    /' >&2 || true
    if command -v lsof >/dev/null 2>&1; then
        echo "  lsof $what:" >&2
        timeout 5 lsof "$what" 2>&1 | sed 's/^/    /' >&2 || true
    else
        echo "  lsof: 未安装（NixOS ISO 可能没有）" >&2
    fi
    echo >&2
}

# 沿底层设备链判断 $1（设备路径，如 /dev/vg/root 或 /dev/mapper/cryptroot）
# 是否包含 $2（目标盘，如 /dev/sda）。
# dm/LVM/LUKS/BTRFS 子设备的挂载点不会出现在简单的 `lsblk $DISK` 输出中，
# 但向上追溯它们的设备链，最终必然包含目标盘。
# 用法: is_under_disk /dev/vg/root /dev/sda → 返回 0（是）或 1（否）
is_under_disk() {
    local dev="$1" disk="$2" disk_base
    disk_base="$(basename "$disk")"
    timeout 5 lsblk -sno NAME "$dev" 2>/dev/null | grep -Fq "$disk_base"
}

# 卸载 $1 并验证结果；仍被占用则打印占用者并退出（此时尚未做任何擦除）
umount_or_die() {
    local target="$1" i rc
    # stale mount / 内核状态异常时 findmnt -R 会无限期 hang，因此必须加 timeout。
    # 正常情况 findmnt 瞬间返回非 0（没有挂载），timeout 不会介入；
    # timeout 超时则保守地按"有挂载"处理，让后续 umount 重试循环跑起来。
    timeout 5 findmnt -R "$target" >/dev/null 2>&1 || {
        rc=$?
        if [ "$rc" -eq 124 ]; then
            warn "findmnt -R $target 超时（内核状态可能异常），仍尝试卸载"
        else
            return 0   # 正常的"本来就没挂载"，退出码 ≠ 124
        fi
    }
    for i in 1 2 3; do
        timeout 10 umount -R "$target" 2>/dev/null && break
        timeout 5 umount -R -l "$target" 2>/dev/null && break
        sleep 1
    done
    # 复验同样加 timeout
    if timeout 5 findmnt -R "$target" >/dev/null 2>&1; then
        report_busy "$target"
        echo "  处理办法：" >&2
        echo "    1) 退出占用进程 —— 注意 shell 的 cwd 在 $target 下也会导致 busy" >&2
        echo "    2) 确认无写入后强制结束：sudo fuser -kvm $target" >&2
        echo "    3) 手工卸载后重跑本脚本：sudo umount -R $target" >&2
        error "无法卸载 $target：仍被占用（尚未删除分区表、尚未擦除任何签名）"
    fi
}

# 停用卷组：先尝试温和的 vgchange -an，失败则打印诊断并改用 vgchange -an -ff 强制停用
# "LV 未挂载但被进程直接打开"的场景适合用 -ff：上层闸门已确认所有关联挂载点
# 全部卸载，不会产生双重错误。
deactivate_vg_or_die() {
    local vg="$1" lv
    if timeout 15 vgchange -an "$vg"; then
        return 0
    fi
    # 温和停用失败，先打印诊断确认现场
    echo >&2
    echo "vgchange -an $vg 失败，尝试强制停用 (-ff) 之前的诊断：" >&2
    echo "  当前 VG 状态：" >&2
    timeout 5 vgs -o vg_name,vg_attr,lv_name,lv_attr 2>&1 | sed 's/^/    /' >&2 || true
    echo "  每个 LV 的挂载点 / open 状态：" >&2
    for lv in /dev/"$vg"/* /dev/mapper/"$vg"-*; do
        [ -b "$lv" ] || continue
        if timeout 5 findmnt -S "$lv" >/dev/null 2>&1; then
            echo "    $lv 仍挂载于: $(timeout 5 findmnt -no TARGET -S "$lv" 2>/dev/null)" >&2
        else
            echo "    $lv 无挂载点，但 LV 属性里有 'o' 标志 = 被进程直接打开" >&2
        fi
    done
    # 强制停用：vgchange -an -ff 对"未挂载但被打开"的 LV 有效。
    # 闸门已确认所有关联挂载点全部卸载，此处不会误伤活动文件系统。
    warn "温和停用失败，尝试 vgchange -an -ff 强制停用"
    if timeout 15 vgchange -an -ff "$vg"; then
        info "强制停用 $vg 成功"
        return 0
    fi
    # 强制停用同样失败，已无可降级的手段
    report_busy "/dev/$vg"
    echo >&2
    echo "  手工处理（在其他终端或 Live ISO shell 执行）：" >&2
    echo "    sudo umount -R /dev/$vg/*              # 先卸所有挂载的逻辑卷" >&2
    echo "    sudo vgchange -an $vg                  # 再试温和停用" >&2
    echo "    sudo vgchange -an -ff $vg              # 不行再强制" >&2
    if ! command -v fuser >/dev/null 2>&1; then
        echo "    Live ISO 没装 psmisc(fuser)，可以：sudo nix-env -iA nixos.psmisc" >&2
    fi
    error "vgchange -an/-an -ff $vg 都失败"
}

# ── 第一步：精确关闭属于目标盘的 swap ─────────────────────────────
# swapoff -a 会关掉系统上所有 swap（包括其他盘上的），所以先按设备链精确处理
if command -v swapon >/dev/null 2>&1; then
    local_swaps_to_close=""
    for swdev in $(timeout 5 swapon --show=NAME --noheadings 2>/dev/null); do
        if is_under_disk "$swdev" "$DISK"; then
            local_swaps_to_close="$local_swaps_to_close $swdev"
        fi
    done
    for swdev in $local_swaps_to_close; do
        info "关闭关联 swap: $swdev"
        timeout 10 swapoff "$swdev" 2>/dev/null || warn "swapoff $swdev 失败（可能已被卸载）"
    done
fi
# 兜底：best-effort 关闭全部 swap（可能含不属于目标盘的条目）
timeout 10 swapoff -a 2>/dev/null || true

# ── 第二步：卸载所有与目标盘关联的挂载点 ───────────────────────────
# 只扫 `lsblk $DISK` 的直接挂载并不够：dm 子设备（LVM LV、LUKS 容器）的挂载点
# 不会出现在 `lsblk /dev/sda` 的输出里。因此改为遍历全部挂载点，
# 再用 is_under_disk 按底层设备链过滤。
# 覆盖 LVM LV 挂 /mnt、LUKS 容器挂 /mnt、直接分区挂 /mnt 等所有场景。
# 先显式兜底 /mnt（上次安装中断后遗留的默认挂载点）。
umount_or_die /mnt

if command -v findmnt >/dev/null 2>&1; then
    # findmnt -lno TARGET：-l 强制列表模式（不输出树形 ├─└─ 前缀），
    # -n 省略表头。缺少 -l 时 NixOS ISO 会返回 "├─/dev" 这类脏字符串。
    for mp in $(timeout 5 findmnt -lno TARGET 2>/dev/null | sort -u); do
        [ -z "$mp" ] && continue
        # 跳过虚拟挂载点（cgroup、tmpfs 等）——findmnt 对它们的 source 不是 /dev/xxx
        src_dev="$(timeout 5 findmnt -no SOURCE "$mp" 2>/dev/null)"
        [ -z "$src_dev" ] && continue
        [[ "$src_dev" != /dev/* ]] && continue
        if is_under_disk "$src_dev" "$DISK"; then
            info "卸载关联挂载点: $mp (source: $src_dev)"
            umount_or_die "$mp"
        fi
    done
fi

# ── 第三步：闸门——验证已无关联挂载/swap，才允许继续 ─────────────────
# 旧检查只用 `lsblk -nlo MOUNTPOINT "$DISK"`，只能看到直接挂在 $DISK 分区上的
# 挂载，dm 子设备（LVM/LUKS）的挂载全部漏掉。
# 现改为同样遍历所有挂载点与所有 swap，按设备链过滤。
local_residual=false
if command -v findmnt >/dev/null 2>&1; then
    for mp in $(timeout 5 findmnt -lno TARGET 2>/dev/null | sort -u); do
        [ -z "$mp" ] && continue
        src_dev="$(timeout 5 findmnt -no SOURCE "$mp" 2>/dev/null)"
        [ -z "$src_dev" ] && continue
        [[ "$src_dev" != /dev/* ]] && continue
        if is_under_disk "$src_dev" "$DISK"; then
            local_residual=true
            echo >&2
            echo "闸门检测到关联挂载仍存在: $mp (source: $src_dev)" >&2
            report_busy "$mp"
        fi
    done
fi
if command -v swapon >/dev/null 2>&1; then
    for swdev in $(timeout 5 swapon --show=NAME --noheadings 2>/dev/null); do
        if is_under_disk "$swdev" "$DISK"; then
            local_residual=true
            echo >&2
            echo "闸门检测到关联 swap 仍活动: $swdev" >&2
            timeout 5 swapon --show=NAME,UUID 2>&1 | sed 's/^/    /' >&2
        fi
    done
fi
if [ "$local_residual" = true ]; then
    error "磁盘 $DISK 上仍有挂载点或活动 swap（尚未删除分区表、尚未擦除任何签名）"
fi

# ── 第四步：停用所有 LVM 卷组；失败立即停，不降级 ────────────────────
if command -v vgchange >/dev/null 2>&1; then
    for stale_vg in $(timeout 10 vgs --noheadings -o vg_name 2>/dev/null | awk '{print $1}'); do
        deactivate_vg_or_die "$stale_vg"
    done
fi
# ── 第五步：关闭所有 LUKS 映射 ─────────────────────────────────────
if command -v cryptsetup >/dev/null 2>&1; then
    for mapping in $(ls /dev/mapper 2>/dev/null | grep -v '^control$'); do
        timeout 3 cryptsetup luksClose "$mapping" 2>/dev/null || true
    done
fi

# 擦除旧分区表与文件系统签名
# 顺序要求：dd 擦除前 1MiB 必须排在 wipefs 之前——wipefs 会触发 udev 读取分区表，
# 此时若 GPT 头仍在，内核可能重新识别出旧分区
info "擦除旧分区表与文件系统签名..."
# 1. dd 先擦 GPT 头（前 1MiB = protective MBR + GPT header + GPT partition array 开头）
timeout 5 dd if=/dev/zero of="$DISK" bs=1M count=1 status=none conv=notrunc 2>/dev/null || true
# 2. 强制内核丢弃这块盘上所有旧分区节点（partx 比 blockdev 更彻底）
timeout 3 partx -d "$DISK" 2>/dev/null || true
timeout 3 blockdev --rereadpt "$DISK" 2>/dev/null || true
# 3. 再 wipefs 清所有文件系统签名（ext4/vfat/LVM2_member/LUKS...）
timeout 10 wipefs -af "$DISK" 2>/dev/null || true
# 4. 逐分区擦除，并摘除残留的 LVM / LUKS 元数据
#    wipefs -a "$DISK" 只处理整盘（即分区表自身），不会递归进入分区。
#    上次安装中断后 /dev/sda2 上仍留着 LVM2_member（卷组 vg），
#    pvcreate 会因"该盘属于已存在的卷组"而拒绝：Can't initialize ... without -ff。
#    因此此处按分区逐个清理；失败时明确报错，不用 || true 吞掉。
#    本段与 -f/--force-reformat 无关：残留 PV 属于必须清理的中间状态，不是用户数据。
if command -v pvs >/dev/null 2>&1; then
    for pv in $(timeout 10 pvs --noheadings -o pv_name 2>/dev/null | awk -v d="$DISK" 'index($1, d) == 1 {print $1}'); do
        stale_vg="$(timeout 10 pvs --noheadings -o vg_name "$pv" 2>/dev/null | awk '{print $1}')"
        if [ -n "$stale_vg" ] && timeout 10 vgs --noheadings -o vg_name 2>/dev/null | awk '{print $1}' | grep -Fxq "$stale_vg"; then
            warn "分区 $pv 仍属于卷组 $stale_vg，先停用并删除"
            timeout 10 vgchange -an "$stale_vg" || error "无法停用残留的卷组 $stale_vg（先手工 umount 其逻辑卷后重跑）"
            timeout 10 vgremove -f "$stale_vg" || error "无法删除残留卷组 $stale_vg：可能有进程占用其逻辑卷（见 lsof /dev/$stale_vg/*）"
        fi
        timeout 10 pvremove -ff -y "$pv" || error "无法摘除 $pv 上的 LVM 元数据（用 pvs 查看残留状态）"
        info "已摘除 $pv 上的 LVM 元数据"
    done
fi

# 逐分区 wipefs（覆盖残留 LUKS 容器头 / 旧文件系统）
for part in $(timeout 5 lsblk -nlo NAME,TYPE "$DISK" 2>/dev/null | awk '$2 == "part" {print $1}'); do
    if ! timeout 10 wipefs -a "/dev/$part" >/dev/null 2>&1; then
        warn "/dev/$part 上有签名但擦除失败，后续复检会拦截"
    fi
done
# 5. --force-reformat 时额外清除备份 GPT 头：上次安装中断遗留的 backup header
#    会让后续 mklabel/mkpart 报 "unable to inform the kernel" 或直接失败
if [ "$FORCE_REFORMAT" = true ] && command -v sgdisk >/dev/null 2>&1; then
    info "强制清除残留 GPT（含备份头）..."
    timeout 10 sgdisk --zap-all "$DISK" >/dev/null 2>&1 || true
fi
sync

# =============================================
# 清理结果复检（必须在分区之前执行）
# 上面的清理命令全部是 best-effort（|| true）：盘上若仍有挂载 / swap / 文件系统
# 签名，继续往下跑只会在 parted / mkfs 处报 "device or resource busy"，
# 而那时磁盘已擦了一半，用户很难判断处于什么状态。
# 因此在此显式复检，失败时打印占用者并退出。
# -f 不会跳过这一步：它只影响「清盘前确认」与「清除强度」。
# =============================================
verify_disk_clean() {
    local problems=() mps sw sig

    # 1. 该盘（含所有分区）不能有挂载点
    mps="$(timeout 5 lsblk -no MOUNTPOINT "$DISK" 2>/dev/null | grep -v '^[[:space:]]*$' || true)"
    if [ -n "$mps" ]; then
        problems+=("仍有分区处于挂载状态: $(echo "$mps" | tr '\n' ' ')")
    fi

    # 2. 该盘上不能有活动 swap
    sw="$(timeout 5 swapon --show=NAME --noheadings 2>/dev/null | grep -F "$DISK" || true)"
    if [ -n "$sw" ]; then
        problems+=("仍有活动 swap: $(echo "$sw" | tr '\n' ' ')")
    fi

    # 3. 不能残留文件系统 / 分区表签名（wipefs -n = 只探测不修改）
    #    必须连分区一起探测：整盘 wipefs 看不到分区内的 LVM2_member / LUKS
    sig="$( { timeout 10 wipefs -n "$DISK" 2>/dev/null
              for p in $(timeout 5 lsblk -nlo NAME,TYPE "$DISK" 2>/dev/null | awk '$2 == "part" {print $1}'); do
                  timeout 10 wipefs -n "/dev/$p" 2>/dev/null
              done; } | grep -E '^/dev/' || true)"
    if [ -n "$sig" ]; then
        problems+=("仍检测到文件系统/分区表签名:"$'\n'"$(echo "$sig" | sed 's/^/      /')")
    fi

    if [ ${#problems[@]} -gt 0 ]; then
        echo >&2
        echo -e "${RED}[ERROR]${NC} 磁盘清理不彻底，已停止（尚未做任何分区操作）：" >&2
        local p
        for p in "${problems[@]}"; do
            echo "  - $p" >&2
        done
        echo >&2
        echo "可能的占用者：" >&2
        timeout 5 fuser -vm "$DISK" 2>&1 | sed 's/^/  /' >&2 || true
        echo >&2
        echo "处理办法：" >&2
        echo "  1) 退出占用该盘的 shell / 文件管理器（cwd 在 /mnt 下也会导致 umount 失败）" >&2
        echo "  2) 手动清理后重跑：sudo umount -R /mnt; sudo swapoff -a; sudo vgchange -an; sudo wipefs -af $DISK" >&2
        echo "  3) 分区内仍有 LVM 残留时：sudo vgremove -f <vg名>; sudo pvremove -ff -y <分区>" >&2
        echo "  4) 确认盘上没有需要保留的数据时，加 -f 让脚本做更强的清理" >&2
        error "磁盘 $DISK 复检未通过"
    fi
    info "复检通过：$DISK 上无挂载、无 swap、无残留签名"
}

verify_disk_clean

# =============================================
# 创建 GPT 分区表：parted + 强制内核刷新
#
# parted 在 mklabel/mkpart 时会打印 "unable to inform the kernel of the
# change, probably because it/they are in use"，但这只是警告：
# parted 已成功把 GPT 写入磁盘，仅内核拒绝了 ioctl 请求。
# 真正的麻烦在于内核仍缓存旧分区表，后续步骤因此找不到 /dev/sda1。
#
# 处理方式：parted 执行完毕（带警告也不影响）后，按以下顺序强制内核丢弃
# 旧分区节点并重新读取：
#   1. partprobe  先正常尝试一次
#   2. partx -d   删除 /sys/block/xxx/xxxY（Y=所有分区号），并逐分区补删
#   3. partprobe + blockdev --rereadpt 让内核重新读取 GPT
#   4. udevadm settle 等待 udev 创建设备节点
#
# EFI 分区大小按磁盘容量分档：
#   ≥ 10GiB → 512MiB | 2-10GiB → 256MiB | 512MiB-2GiB → 128MiB | < 512MiB → 32MiB
# =============================================

# 获取磁盘大小并动态算 EFI 分区大小
DISK_SIZE_BYTES="$(blockdev --getsize64 "$DISK")"
DISK_SIZE_MIB=$(( DISK_SIZE_BYTES / 1024 / 1024 ))
if [ "$DISK_SIZE_MIB" -ge 10240 ]; then        # ≥ 10GiB
    EFI_SIZE_MIB=512
elif [ "$DISK_SIZE_MIB" -ge 2048 ]; then       # 2-10GiB
    EFI_SIZE_MIB=256
elif [ "$DISK_SIZE_MIB" -ge 512 ]; then        # 512MiB-2GiB
    EFI_SIZE_MIB=128
else                                           # < 512MiB (极小型 VM 测试盘)
    EFI_SIZE_MIB=32
fi
info "磁盘容量: ${DISK_SIZE_MIB}MiB → EFI 分区: ${EFI_SIZE_MIB}MiB"

# parted 分区创建 —— 加 "unit MiB" 避免 1MiB/512MiB 这种字符串在不同 locale 下解析出错
info "创建 GPT 分区表..."
parted -s "$DISK" -- unit MiB mklabel gpt

info "创建 EFI 分区 (${EFI_SIZE_MIB}MiB)..."
parted -s "$DISK" -- unit MiB mkpart ESP fat32 1MiB "${EFI_SIZE_MIB}MiB"
parted -s "$DISK" -- set 1 esp on

info "创建数据分区..."
parted -s "$DISK" -- unit MiB mkpart primary "${EFI_SIZE_MIB}MiB" 100%

# parted 可能报 "unable to inform the kernel of the change"，可以忽略：
# 磁盘上的 GPT 已经改好，接下来强制内核同步：
info "刷新内核分区表（强制）..."

# 先让 partprobe 处理一次（如果内核还能接受）
partprobe "$DISK" 2>/dev/null || true

# 强制删除内核缓存的全部旧分区
# partx -d "$DISK" = 删除整个磁盘的所有分区映射
# 再按分区号逐个删除，作为补充
SYSFS_BLOCK="/sys/block/$(basename "$DISK")"
partx -d "$DISK" 2>/dev/null || true
for p in "$SYSFS_BLOCK"/$(basename "$DISK")*; do
    [ -d "$p" ] || continue
    pnum="${p##*}"                      # sda1 → 1
    # 优先用 partx（兼容性最好）
    partx -d -p "$pnum" "$DISK" 2>/dev/null || true
    # 再写 sysfs 单分区节点（echo 0 → 内核忽略此分区）
    # 用 group command 包装：重定向自身报错也会被 2>/dev/null 吞掉，
    # 避免 QEMU live ISO / 新内核对 sysfs 显示可写却拒绝写入时冒出 Permission denied
    { [ -w "$p/partition" ] && echo 0 > "$p/partition"; } 2>/dev/null || true
done

# 告诉内核重新读磁盘上的 GPT
partprobe "$DISK" 2>/dev/null || true
blockdev --rereadpt "$DISK" 2>/dev/null || true
udevadm settle 2>/dev/null || true

# 再保险等 2 秒
sleep 2

# 分区设备节点解析
EFI_PART="$(part_name "$DISK" 1)"
DATA_PART="$(part_name "$DISK" 2)"
# fallback: 如果 part_name helper 没定义或失败，直接拼路径
if [ -z "$EFI_PART" ]; then
    EFI_PART="${DISK}1"
    DATA_PART="${DISK}2"
fi

# 额外等待设备节点出现（udev 有时慢半拍）
for i in 1 2 3 4 5; do
    if [ -b "$EFI_PART" ] && [ -b "$DATA_PART" ]; then
        break
    fi
    info "等待分区设备节点出现... ($i/5)"
    sleep 1
done

info "EFI 分区:  $EFI_PART"
info "数据分区: $DATA_PART"

[ -b "$EFI_PART" ] || error "EFI 分区设备未出现: $EFI_PART"
[ -b "$DATA_PART" ] || error "数据分区设备未出现: $DATA_PART"

# 格式化 EFI 分区
info "格式化 EFI 分区..."
mkfs.fat -F 32 -n BOOT "$EFI_PART"

# 交互询问是否加密（仅在非 -y 模式下；-e/--crypto 已显式设置则跳过）
if [ "$NON_INTERACTIVE" = false ] && [ "$USE_ENCRYPTION" = false ]; then
    echo
    warn "==========================================================="
    warn "  是否对数据分区启用 LUKS2 加密？"
    warn "  加密后开机需要输入密码才能解锁磁盘。"
    warn "  建议: 笔记本电脑 / 便携设备 → 加密；VM / 服务器 → 按需。"
    warn "==========================================================="
    echo
    if confirm "启用磁盘加密?"; then
        USE_ENCRYPTION=true
        info "已启用加密模式"
    else
        info "跳过加密（磁盘将以明文存储）"
    fi
    echo
fi

if [ "$USE_ENCRYPTION" = true ]; then
    # 读取并确认加密密码，避免输入错误导致系统无法启动
    read -rsp "输入加密密码: " CRYPT_PASSWORD
    echo
    read -rsp "再次确认密码: " CRYPT_PASSWORD_CONFIRM
    echo

    if [ "$CRYPT_PASSWORD" != "$CRYPT_PASSWORD_CONFIRM" ]; then
        error "两次输入的密码不一致"
    fi
    [ -n "$CRYPT_PASSWORD" ] || error "加密密码不能为空"

    info "创建加密分区..."
    # 幂等：上次中断可能在 $DATA_PART 上留下 LUKS2 头，先明确擦除再加密
    if cryptsetup isLuks "$DATA_PART" 2>/dev/null; then
        warn "$DATA_PART 上残留 LUKS 容器，先擦除后再重新加密"
    fi
    timeout 10 wipefs -a "$DATA_PART" || error "无法擦除 $DATA_PART 上的残留签名"
    printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksFormat -q --type=luks2 --key-file=- "$DATA_PART" \
        || error "luksFormat 失败: $DATA_PART"
    printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksOpen --key-file=- "$DATA_PART" cryptroot \
        || error "luksOpen 失败: $DATA_PART"
    unset CRYPT_PASSWORD CRYPT_PASSWORD_CONFIRM

    PV_DEV="/dev/mapper/cryptroot"
else
    info "非加密模式：直接在数据分区上创建 LVM 物理卷"
    PV_DEV="$DATA_PART"
fi

# 两种模式统一使用 LVM：/ 与 swap 均为逻辑卷，/home 位于 / 下，不再划分独立分区
info "创建 LVM 物理卷与卷组..."

# 幂等预清理：上次安装中断会在 $PV_DEV 上留下 PV 元数据 / 卷组 vg，
# 导致 pvcreate 拒绝覆盖（Can't initialize physical volume ... without -ff）。
# 与 -f/--force-reformat 无关：-f 只影响「清盘前确认」与「清除强度（sgdisk --zap-all）」。
if command -v pvs >/dev/null 2>&1; then
    # pvs --noheadings 输出带前导空格，必须 awk '{print $1}' trim 后再比
    if timeout 10 pvs --noheadings -o pv_name 2>/dev/null | awk '{print $1}' | grep -Fxq "$PV_DEV"; then
        warn "$PV_DEV 上仍有 LVM 物理卷元数据，先摘除"
        stale_vg="$(timeout 10 pvs --noheadings -o vg_name "$PV_DEV" 2>/dev/null | awk '{print $1}')"
        if [ -n "$stale_vg" ] && timeout 10 vgs --noheadings -o vg_name 2>/dev/null | awk '{print $1}' | grep -Fxq "$stale_vg"; then
            timeout 10 vgchange -an "$stale_vg" || error "无法停用卷组 $stale_vg（先手工 umount 其逻辑卷后重跑）"
            timeout 10 vgremove -f "$stale_vg" || error "无法删除残留卷组 $stale_vg：可能有进程占用其逻辑卷"
        fi
        timeout 10 pvremove -ff -y "$PV_DEV" || error "无法摘除 $PV_DEV 上的 LVM 元数据（用 pvs 查看残留状态）"
    fi
fi

pvcreate -y "$PV_DEV" || error "pvcreate 失败: $PV_DEV（若提示 without -ff，说明还有未摘除的卷组）"
vgcreate vg "$PV_DEV" || error "vgcreate 失败: $PV_DEV"

# swap 大小随磁盘容量调整：取磁盘容量的 10%，限制在 2GiB~16GiB
PV_SIZE_BYTES="$(blockdev --getsize64 "$PV_DEV")"
SWAP_MB=$(( PV_SIZE_BYTES / 1024 / 1024 / 10 ))
if [ "$SWAP_MB" -gt 16384 ]; then
    SWAP_MB=16384
fi
if [ "$SWAP_MB" -lt 2048 ]; then
    SWAP_MB=2048
fi

info "创建逻辑卷 (swap ${SWAP_MB}MiB / root 占满剩余空间)..."
lvcreate -y -L "${SWAP_MB}M" vg -n swap
lvcreate -y -l 100%FREE vg -n root

ROOT_DEV="/dev/vg/root"
SWAP_DEV="/dev/vg/swap"

for dev in "$ROOT_DEV" "$SWAP_DEV"; do
    [ -b "$dev" ] || error "逻辑卷未出现: $dev"
done

# 格式化文件系统（每个设备只格式化一次）
info "格式化文件系统..."
mkfs.ext4 -F -L nixos "$ROOT_DEV"
mkswap -L swap "$SWAP_DEV"

# 挂载分区
info "挂载分区..."
mount "$ROOT_DEV" /mnt
mkdir -p /mnt/boot
mount "$EFI_PART" /mnt/boot

# swap 使用 LVM 逻辑卷
swapon "$SWAP_DEV"

success "分区和挂载完成！"

# =============================================
# 写入 Live ISO 的 nix daemon 配置 —— 见下方「克隆配置仓库」之后
# ---------------------------------------------
# Live ISO 自带的 /etc/nix/nix.conf 通常只启用官方源 cache.nixos.org，
# 国内镜像并未启用。nixos-install 继承运行中 daemon 的配置，因此必须在
# 拉取软件包之前把 substituters / trusted-public-keys / experimental-features
# 写进 Live ISO 的 nix.conf。
#
# 这段逻辑现在放在 scripts/lib/nix-cache_cn.sh（清单唯一事实来源之一，另一处是
# lib/cache.nix），由本脚本在 clone 之后 source —— 所以它挪到了下面。
# 唯一因此受影响的是紧随其后的 `nix-env -iA nixos.git`（Live ISO 通常已自带
# git，走不到这步；真走到就用 ISO 默认源装一个包，可接受）。
# =============================================

# 安装 git（安装介质通常已自带）
if ! command -v git &> /dev/null; then
    info "安装 git..."
    nix-env -iA nixos.git -q
fi

# 克隆配置仓库
info "克隆配置仓库..."
mkdir -p /mnt/etc/nixos
cd /mnt/etc/nixos
if [ -d .git ]; then
    info "检测到已有仓库，执行 git pull..."
    git pull --ff-only
else
    # --depth 1：只取最新一次提交，安装阶段无需历史，可显著加快国内网络克隆
    git clone --depth 1 "$REPO_URL" .
fi

# =============================================
# 写入 Live ISO 的 Nix 缓存配置
# ---------------------------------------------
# 清单与写文件逻辑集中在 scripts/lib/nix-cache_cn.sh（shell 侧两份副本之一，
# 另一份是英文安装脚本用的 nix-cache.sh），
# 只能放在 clone 之后 —— 之前 /mnt/etc/nixos 里还没有仓库，那份 lib 不存在。
# 目标机 /mnt/etc/nixos 的配置由 modules/system/default.nix 的 nix.settings
# 接管（首次 nixos-rebuild 后自动生效），这里不写 /mnt 下的 nix.conf。
#
# 守卫：仓库版本比脚本旧（远端缺 scripts/lib/nix-cache_cn.sh）时，裸 `source`
# 在 set -e 下会直接终止——而那已经是分区之后。这里改为写入下面这份内置
# 静态清单并告警：慢一点，但装得下去。它是全仓库唯一的降级副本，公钥与
# substitutersCN 必须与 lib/cache.nix 逐字一致，否则签名校验会失败。
# =============================================
# shellcheck source=scripts/lib/nix-cache_cn.sh
if [ -f scripts/lib/nix-cache_cn.sh ]; then
    source scripts/lib/nix-cache_cn.sh
    nix_cache_write_live_conf
else
    warn "未找到 scripts/lib/nix-cache_cn.sh —— 仓库版本可能过旧，改用脚本内置的静态镜像清单"
    warn "  正常路径见 lib/cache.nix / scripts/lib/nix-cache_cn.sh；可用 -r 指向含该文件的版本"
    mkdir -p /etc/nix 2>/dev/null || true
    rm -f /etc/nix/nix.conf 2>/dev/null || true
    if ! cat > /etc/nix/nix.conf << 'NIXEOF'
# --- nixfiles 内置兜底缓存配置（未找到 scripts/lib/nix-cache_cn.sh）---
substituters = https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
experimental-features = nix-command flakes
NIXEOF
    then
        warn "写入 /etc/nix/nix.conf 失败，安装继续（本次退回 ISO 默认源）"
    fi
    if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet nix-daemon 2>/dev/null; then
        systemctl restart nix-daemon 2>/dev/null || true
    fi
fi

# =============================================
# 目标系统语言 / 时区的共享选择器
#
# 时区选择器放在 scripts/lib/host-config*_cn.sh 里（install_cn.sh 也用同一份），
# 每种语言只留一份实现，而不是四个脚本各写一遍。必须在克隆之后 source。
#
# 守卫：仓库版本比脚本旧时没有该文件，退化为「直接输时区名」的简单提示，
# 而不是在 set -e 下直接中断（与上面 nix-cache 的兜底同一理由）。
# =============================================
HOST_CONFIG_LIB="scripts/lib/host-config_cn.sh"
if [ -f "$HOST_CONFIG_LIB" ]; then
    # shellcheck source=scripts/lib/host-config_cn.sh
    source "$HOST_CONFIG_LIB"
else
    warn "未找到 scripts/lib/host-config_cn.sh —— 仓库版本可能过旧"
    warn "  时区改用简单输入（无关键字搜索、无 tz 数据库校验）"
    host_config_detect_env_timezone() {
        local tz="${TZ:-}"
        [ -n "$tz" ] || tz="UTC"
        printf '%s\n' "$tz"
    }
    host_config_valid_timezone() {
        # 不用 `grep -q`：在 `set -o pipefail` 下提前退出会让 printf 收到 SIGPIPE
        printf '%s\n' "$1" | grep -E '^[A-Za-z][A-Za-z0-9_+-]*(/[A-Za-z0-9_+-]+)+$' >/dev/null
    }
    host_config_prompt_timezone() {
        local default tz
        default="$(host_config_detect_env_timezone)"
        if [ ! -t 0 ]; then
            printf '%s\n' "$default"
            return 0
        fi
        printf "时区，如 Asia/Shanghai（留空 = %s）: " "$default" >&2
        read -r tz || tz=""
        [ -n "$tz" ] || tz="$default"
        printf '%s\n' "$tz"
    }
fi

# =============================================
# 仓库预置主机检测：命中则跳过 HOST_TYPE/WM/SHELL 交互
# 克隆完成后才能检查 hosts/$TARGET_HOSTNAME 是否存在
# 预置主机（如 demo）已在仓库中写好 desktop.windowManager/shell，无需 setup-disk_cn.sh 传参
# 用户显式传入 -T/-W/-S 时，仍按用户指定的值传递
# 上次安装中途失败留下的 .install-incomplete 表示配置可能是半成品，此时照常提问
# =============================================
SKIP_PRESET_HOST_PROMPTS="false"
if [ -f "hosts/${TARGET_HOSTNAME}/configuration.nix" ] \
    && [ ! -f "hosts/${TARGET_HOSTNAME}/.install-incomplete" ]; then
    if [ -z "$HOST_TYPE" ] && [ -z "$WINDOW_MANAGER" ] && [ -z "$DESKTOP_SHELL" ]; then
        SKIP_PRESET_HOST_PROMPTS="true"
        info "检测到仓库预置主机 hosts/${TARGET_HOSTNAME} —— 跳过主机类型 / 窗口管理器 / Shell 提示"
    fi
fi

if [ "$SKIP_PRESET_HOST_PROMPTS" != "true" ]; then
    # 非预置主机：需要交互（或 -y 模式下回落到推荐默认值）
    if [ -z "$HOST_TYPE" ]; then
        HOST_TYPE="$(prompt_choice "选择主机类型" desktop desktop laptop server)"
    fi
    if [ "$HOST_TYPE" != "server" ]; then
        if [ -z "$WINDOW_MANAGER" ]; then
            WINDOW_MANAGER="$(prompt_choice "选择窗口管理器" niri niri hyprland)"
        fi
        if [ -z "$DESKTOP_SHELL" ]; then
            DESKTOP_SHELL="$(prompt_choice "选择桌面 Shell" noctalia noctalia dms)"
        fi
    fi
fi

# =============================================
# 目标系统语言 / 时区
#
# 在这里问而不是交给 install_cn.sh：本流程始终以 -y 调用它（-y 即非交互），
# 它没有机会提问，否则每台新装机器都会静默变成 en_US/UTC。
#
# 预置主机（配置已存在且不会被重写）跳过提问：时区留空，由 install_cn.sh 打出
# 「该手加哪一行」的 warn；语言则从该主机自带的配置里读回来。
# =============================================
if [ "$SKIP_PRESET_HOST_PROMPTS" != "true" ]; then
    if [ -z "$LOCALE" ]; then
        LOCALE="$(prompt_choice "选择目标系统语言（不改变本脚本自身的提示语言）" en_US en_US zh_CN)"
    fi
    if [ "$LOCALE" = "zh_CN" ]; then
        info "zh_CN：装出来的系统使用中文、Fcitx5(WowType)中文输入法。"
    else
        info "en_US：装出来的系统使用英文，无输入法。"
    fi
    if [ -z "$TIMEZONE" ]; then
        # -y 必须保持非交互，即使 stdin 恰好是终端：选择器只判断 -t 0，
        # 所以在这里先分流
        if [ "$NON_INTERACTIVE" = "true" ]; then
            TIMEZONE="$(host_config_detect_env_timezone)"
            info "未指定时区，使用当前环境时区: $TIMEZONE"
        else
            TIMEZONE="$(host_config_prompt_timezone)"
        fi
    fi
else
    # 预置主机：不提问，从它自带的配置回填目标语言（显式 -L 仍优先，与交互路径一致）。
    # 否则 LOCALE 一直为空，后面那条只在 zh_CN 下打印的 wowtype 弱网提示对预置的
    # zh_CN 主机会被误跳过。无文件 / 无该行 / 值不认识都返回 1 -> LOCALE 保持为空，
    # 与改动前一致（只有 install_cn.sh 从同一个文件得知语言）。
    if [ -z "$LOCALE" ] && command -v host_config_detect_locale >/dev/null 2>&1; then
        LOCALE="$(host_config_detect_locale "hosts/${TARGET_HOSTNAME}/configuration.nix" || true)"
        # 上面的参数回显在 clone 之前执行，那时仓库（以及其中的配置）还不存在，
        # 所以没有打印「目标语言」那行。这里用同样的格式补打一行。
        if [ -n "$LOCALE" ]; then
            info "  目标语言:      $LOCALE"
        fi
    fi
fi

if [ -n "$LOCALE" ]; then
    validate_choice "系统语言" "$LOCALE" en_US zh_CN
fi
if [ -n "$TIMEZONE" ] && ! host_config_valid_timezone "$TIMEZONE"; then
    error "无效的时区: $TIMEZONE（可用 timedatectl list-timezones 查看合法取值）"
fi

# =============================================
# 用户登录密码：与磁盘加密密码相互独立
# 取值优先级：环境变量 INITIAL_PASSWORD > 预置密码（hosts/$HOSTNAME/configuration.nix）> 交互提示
# Demo 等预置主机的仓库配置已写好 password = "demo"，无需交互输入
# =============================================

# 检测目标主机 configuration.nix 是否带预置密码（非 null、非空）
# 契约：找到 → 输出密码并返回 0；未找到（文件不存在 / 无 password 行 / password=null）
#       → 不输出并返回 1。调用方只能依赖返回码：新建主机的配置文件此时尚不存在，
#       一旦误判为「有预置密码」，密码交互会被跳过，最终写出 password = null。
detect_preset_password() {
    local cfg="hosts/${TARGET_HOSTNAME}/configuration.nix"
    [ -f "$cfg" ] || return 1
    local line
    line=$(grep -E '^[[:space:]]*password[[:space:]]*=' "$cfg" | head -1) || true
    [ -n "$line" ] || return 1
    local pwd
    pwd=$(printf '%s\n' "$line" | sed -n 's/.*password[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p')
    [ -n "$pwd" ] || return 1
    printf '%s\n' "$pwd"
}

PRESET_PASSWORD=""
if [ -n "${INITIAL_PASSWORD:-}" ]; then
    info "使用环境变量 INITIAL_PASSWORD"
elif PRESET_PASSWORD=$(detect_preset_password); then
    info "检测到 hosts/${TARGET_HOSTNAME}/configuration.nix 有预置密码，跳过交互输入"
    INITIAL_PASSWORD="$PRESET_PASSWORD"
elif [ -t 0 ]; then
    echo
    info "设置用户登录密码（用于 SDDM/tty 登录，必填）"
    while true; do
        read -rsp "初始登录密码：" INITIAL_PASSWORD
        echo
        if [ -n "$INITIAL_PASSWORD" ]; then
            read -rsp "再次确认密码：" INITIAL_PASSWORD_CONFIRM
            echo
            if [ "$INITIAL_PASSWORD" = "$INITIAL_PASSWORD_CONFIRM" ]; then
                break
            fi
            warn "两次输入的密码不一致，请重试"
            INITIAL_PASSWORD=""
        else
            warn "密码不能为空"
        fi
    done
else
    error "非交互模式下必须设置 INITIAL_PASSWORD 环境变量（全新装机不允许空密码）"
fi

# 运行安装脚本（使用数组传参，避免 eval 注入）
info "运行安装脚本..."
if [ -n "${WOWTYPE_SRC:-}" ]; then
    info "WOWTYPE_SRC 已启用：用本地源码覆盖 wowtype 输入（$WOWTYPE_SRC）"
elif [ "$LOCALE" = "zh_CN" ]; then
    # WowType 只在 zh_CN 路径（fcitx5 输入法）下有意义，en_US 下这条提示是噪音，不打印。
    info "wowtype 输入将从 github 拉取；弱网/内网可用 WOWTYPE_SRC=/path 覆盖"
fi
chmod +x scripts/install_cn.sh

INSTALL_ARGS=(-y -H "$TARGET_HOSTNAME" -U "$TARGET_USERNAME")
if [ -n "$HOST_TYPE" ]; then
    INSTALL_ARGS+=(-T "$HOST_TYPE")
fi
if [ -n "$WINDOW_MANAGER" ]; then
    INSTALL_ARGS+=(-W "$WINDOW_MANAGER")
fi
if [ -n "$DESKTOP_SHELL" ]; then
    INSTALL_ARGS+=(-S "$DESKTOP_SHELL")
fi
# 缓存源档位 —— 只在显式指定时透传，空则让 install_cn.sh 用默认值 cn
if [ -n "$CACHE_REGION" ]; then
    INSTALL_ARGS+=(-R "$CACHE_REGION")
fi
# 目标系统语言 / 时区 —— 上面已问过（或由 -L/-Z 指定）。
# 只有预置主机才会为空，此时由 install_cn.sh 打出该手加的那一行。
if [ -n "$LOCALE" ]; then
    INSTALL_ARGS+=(-L "$LOCALE")
fi
if [ -n "$TIMEZONE" ]; then
    INSTALL_ARGS+=(-Z "$TIMEZONE")
fi
# 用户登录密码 —— 交互提示 / 环境变量统一通过 -Q 传给 install_cn.sh
if [ -n "$INITIAL_PASSWORD" ]; then
    INSTALL_ARGS+=(-Q "$INITIAL_PASSWORD")
fi

NIXFILES_QUIET_HINTS=true ./scripts/install_cn.sh "${INSTALL_ARGS[@]}"

# install_cn.sh 自己收尾时会删这个标记；这里再删一次兜底——磁盘流程里
# nixos-install 是在两个脚本之后单独执行的，残留标记会让下次运行无故重生成。
rm -f "hosts/$TARGET_HOSTNAME/.install-incomplete"

success "安装配置完成！"
info "=========================================="
info "配置仓库位置: /mnt/etc/nixos（已由脚本自动克隆并生成主机配置）"
info "=========================================="
info "下一步操作（在 /mnt/etc/nixos 下执行）:"
info "  1. 检查 hosts/$TARGET_HOSTNAME/hardware-configuration.nix"
info "     - 确认磁盘 UUID 和挂载点正确"
info "     - 如果使用加密，确保 luks 配置正确"
# 若本次用 WOWTYPE_SRC 覆盖了 flake 输入，后续 nixos-install 必须带同样的覆盖，
# 否则它会重新去 github 拉 tarball（弱网/内网场景会再次卡住）。
INSTALL_NEXT_ARGS=""
if [ -n "${WOWTYPE_SRC:-}" ]; then
    INSTALL_NEXT_ARGS=" --override-input wowtype path:$WOWTYPE_SRC"
fi
info "  2. 安装系统:"
info "       cd /mnt/etc/nixos"
info "       sudo nixos-install --flake .#$TARGET_HOSTNAME$INSTALL_NEXT_ARGS"
info "  3. 重启系统: reboot"
info "=========================================="
