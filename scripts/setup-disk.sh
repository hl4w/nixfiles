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

# ---------------------------------------------------------------------------
# Live ISO /etc/nix/nix.conf 预配置 —— 让首次 rebuild 就能用 LAN 缓存
# ---------------------------------------------------------------------------
# 问题背景:
#   trusted-public-keys 是 Nix restricted setting，flake.nix 的 nixConfig 无法下发
#   （Nix 8.x+ 会打印 "ignoring untrusted flake configuration setting"）。
#   Live ISO 上的 /etc/nix/nix.conf 默认没有 LAN 缓存的签名 key，
#   导致首次 rebuild 时 daemon 不信任 LAN 缓存 → 回退到从 GitHub fetch tarball
#   （慢、且 WowType 等非官方包可能下载失败）。
#
# 解决: 在首次 rebuild 之前，直接写 /etc/nix/nix.conf（daemon 级）。
#   正式系统部署后会被 modules/system/default.nix 的 nix.settings 完全覆盖
#   （声明式，两份 key 列表必须保持一致）。
# ---------------------------------------------------------------------------
ensure_nix_conf_cache() {
    local cfg="/etc/nix/nix.conf"

    # 已经有 lan-cache key 就跳过（幂等）
    if [ -f "$cfg" ] && grep -q 'lan-cache:' "$cfg" 2>/dev/null; then
        info "/etc/nix/nix.conf 已包含 LAN 缓存信任 key，跳过"
        return 0
    fi

    # /etc/nix 目录不可写 → 跳过（正式 NixOS declarative 管理，只读）
    if ! [ -w /etc/nix ]; then
        warn "/etc/nix 不可写 —— 跳过 LAN 缓存预配置（正式系统 declarative 管理）"
        return 0
    fi

    # 文件已存在且本身不可写 → 跳过（Live ISO /etc/nix/nix.conf 可能是只读文件或 bind mount）
    if [ -f "$cfg" ] && ! [ -w "$cfg" ]; then
        warn "$cfg 存在但不可写 —— 跳过 LAN 缓存预配置（可能是只读挂载）"
        return 0
    fi

    warn "写入 $cfg —— 让首次 rebuild 信任 LAN 缓存，避免从 GitHub 下载"

    # 和 flake.nix outputs 的 substituters / trusted-public-keys 完全一致
    mkdir -p /etc/nix
    # 双重保险: { ... } 2>/dev/null 吞掉任何写入错误（bash 重定向在打开文件时就可能失败）
    { cat > "$cfg" << 'NIXCONF_EOF'
# HL4W 仓库自动写入 —— 首次 rebuild 专用，正式系统部署后会被
# modules/system/default.nix 的 nix.settings 覆盖（声明式）
substituters = http://10.3.2.91:5000 https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://mirrors.bfsu.edu.cn/nix-channels/store https://cache.nixos.org
trusted-public-keys = lan-cache:KdwH4pFcxPsRij2QWyt6Vc4I3cjAjk0ZWg59dVdK8rA= cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
trusted-substituters = http://10.3.2.91:5000
experimental-features = nix-command flakes
NIXCONF_EOF
    } 2>/dev/null || true

    # 再确认一下写入是否真的成功
    if ! [ -f "$cfg" ] || ! grep -q 'lan-cache:' "$cfg" 2>/dev/null; then
        warn "写入 $cfg 失败（Read-only file system？）— 跳过 LAN 缓存预配置"
        return 0
    fi

    # Live ISO 上 nix daemon 已在跑就重载让它读新配置
    if [ -S /nix/var/nix/daemon-socket/socket ] 2>/dev/null; then
        nix daemon 2>/dev/null || true
    fi

    info "已写入 $cfg —— LAN 缓存 (http://10.3.2.91:5000) 优先级最高"
}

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
    echo "  -e, --crypto        使用 LUKS2 加密（默认不加密）"
    echo "  -r, --repo-url      指定配置仓库 URL"
    echo "  -T, --host-type     指定主机类型: desktop/laptop/server"
    echo "  -W, --wm            指定窗口管理器: hyprland/niri"
    echo "  -S, --shell         指定桌面 Shell: dms/noctalia"
    echo
    echo "说明:"
    echo "  未指定 -T/-W/-S 时，在交互终端中会提示选择（直接回车使用默认值）；"
    echo "  使用 -y 或 stdin 非终端时按默认值 desktop/niri/noctalia 处理。"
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
USE_ENCRYPTION=false
REPO_URL="https://gitee.com/hl4w/nixfiles.git"
HOST_TYPE=""
WINDOW_MANAGER=""
DESKTOP_SHELL=""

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

# 校验显式传入的取值，避免把非法值静默传给 install.sh
if [ -n "$HOST_TYPE" ]; then
    validate_choice "主机类型" "$HOST_TYPE" desktop laptop server
fi
if [ -n "$WINDOW_MANAGER" ]; then
    validate_choice "窗口管理器" "$WINDOW_MANAGER" hyprland niri
fi
if [ -n "$DESKTOP_SHELL" ]; then
    validate_choice "桌面 Shell" "$DESKTOP_SHELL" dms noctalia
fi

# 注意：HOST_TYPE/WINDOW_MANAGER/DESKTOP_SHELL 的交互提示延后到仓库克隆后
# —— 克隆后才能判断目标主机是否为仓库预置（如 demo），预置主机跳过交互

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
echo

# 确认操作
if ! confirm "此操作将清除 $DISK 上的所有数据！继续?"; then
    info "操作已取消"
    exit 0
fi

# 卸载可能已挂载的分区 + 清理所有 LVM / LUKS 残留
# 真实环境可能有非默认名的 VG / cryptsetup mapping，不能只清理我们自己的
# 所有操作都加 timeout —— stale mount / 断开的设备会让 umount 卡 2 分钟
info "清理已有挂载、LVM 和 LUKS 设备..."
timeout 5 swapoff -a 2>/dev/null || true
timeout 5 umount -R /mnt 2>/dev/null || true
# 卸载磁盘上所有分区（NixOS ISO 可能自动挂载了 EFI 等）
for mp in $(timeout 5 lsblk -no MOUNTPOINT "$DISK" 2>/dev/null | grep -v '^$'); do
    timeout 5 umount -R "$mp" 2>/dev/null || true
done
# 停用所有 LVM 卷组（不管叫什么名字）
if command -v vgchange >/dev/null 2>&1; then
    timeout 5 vgchange -an 2>/dev/null || true
fi
# 关闭所有 LUKS 映射（不管叫什么名字）
if command -v cryptsetup >/dev/null 2>&1; then
    for mapping in $(ls /dev/mapper 2>/dev/null | grep -v '^control$'); do
        timeout 3 cryptsetup luksClose "$mapping" 2>/dev/null || true
    done
fi

# 擦除旧分区表和文件系统签名
# 注意：dd 擦前 1MiB 必须在 wipefs 之前 —— wipefs 触发 udev 读分区表，
# 如果此时 GPT 头还在，内核可能重新识别旧分区
info "擦除旧分区表与文件系统签名..."
# 1. dd 先擦 GPT 头（前 1MiB = protective MBR + GPT header + GPT partition array 开头）
timeout 5 dd if=/dev/zero of="$DISK" bs=1M count=1 status=none conv=notrunc 2>/dev/null || true
# 2. 强制内核丢弃这块盘上所有旧分区节点（partx 比 blockdev 更彻底）
timeout 3 partx -d "$DISK" 2>/dev/null || true
timeout 3 blockdev --rereadpt "$DISK" 2>/dev/null || true
# 3. 再 wipefs 清所有文件系统签名（ext4/vfat/LVM2_member/LUKS...）
timeout 10 wipefs -af "$DISK" 2>/dev/null || true
sync

# =============================================
# 创建 GPT 分区表 —— parted + 暴力内核刷新
#
# parted 在 mklabel/mkpart 时会打印 "unable to inform the kernel of the
# change, probably because it/they are in use" —— 但这只是警告！
# parted 实际上已经成功写入了磁盘上的 GPT，只是内核拒绝了 ioctl 请求。
# 真正的问题是：警告后内核仍缓存着旧分区表，后续脚本找不到 /dev/sda1。
#
# 解法：parted 跑完（带警告也没关系）后，用三重暴力手段强制内核丢弃
# 旧分区节点并重新读取：
#   1. partx -d   删除 /sys/block/xxx/xxxY（Y=所有分区号）
#   2. partprobe  让内核读新 GPT
#   3. blockdev --rereadpt 再保险一次
#   4. udevadm settle 等 udev 创建设备节点
#
# EFI 分区大小根据磁盘容量动态调整：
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
parted -s "$DISK" -- unit MiB mkpart primary "${EFI_SIZE_MIB}MiB}" 100%

# parted 可能报 "unable to inform the kernel of the change" —— 不要紧，
# 磁盘上的 GPT 已经改了。现在强制让内核跟上：
info "刷新内核分区表（强制）..."

# 先让 partprobe 处理一次（如果内核还能接受）
partprobe "$DISK" 2>/dev/null || true

# 暴力：partx 删除内核缓存的所有旧分区
# partx -d "$DISK" = 删除整个磁盘的所有分区映射
# 然后循环删每个分区号以防万一
SYSFS_BLOCK="/sys/block/$(basename "$DISK")"
partx -d "$DISK" 2>/dev/null || true
for p in "$SYSFS_BLOCK"/$(basename "$DISK")*; do
    [ -d "$p" ] || continue
    pnum="${p##*}"                      # sda1 → 1
    # 先尝试 partx（最兼容）
    partx -d -p "$pnum" "$DISK" 2>/dev/null || true
    # 再尝试 sysfs 单分区节点（echo 0 → 内核忽略此分区）
    # 用 group command 包装：重定向本身也会被 2>/dev/null 吞掉，
    # 避免 QEMU live ISO / 新内核里 sysfs 节点虽显示可写但内核拒绝写入的 Permission denied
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
    printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksFormat -q --type=luks2 --key-file=- "$DATA_PART"
    printf '%s' "$CRYPT_PASSWORD" | cryptsetup luksOpen --key-file=- "$DATA_PART" cryptroot
    unset CRYPT_PASSWORD CRYPT_PASSWORD_CONFIRM

    PV_DEV="/dev/mapper/cryptroot"
else
    info "非加密模式：直接在数据分区上创建 LVM 物理卷"
    PV_DEV="$DATA_PART"
fi

# 两种模式统一使用 LVM：/ 与 swap 均为逻辑卷，/home 位于 / 下，不再划分独立分区
info "创建 LVM 物理卷与卷组..."
pvcreate -y "$PV_DEV"
vgcreate vg "$PV_DEV"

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
# 仓库预置主机检测 —— 跳过 HOST_TYPE/WM/SHELL 交互
# 克隆后才能检查 hosts/$TARGET_HOSTNAME 是否存在
# 预置主机（如 demo）仓库已写好 desktop.windowManager/shell，无需 setup-disk.sh 传参
# 若用户显式通过 -T/-W/-S 传入，则按用户指定值传递
# =============================================
SKIP_PRESET_HOST_PROMPTS="false"
if [ -f "hosts/${TARGET_HOSTNAME}/configuration.nix" ]; then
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
# 用户登录密码 —— 与磁盘加密密码独立
# 优先级：环境变量 INITIAL_PASSWORD > 预置密码（hosts/$HOSTNAME/configuration.nix）> 交互提示
# Demo 等预置主机仓库里已写好 password = "demo"，无需交互输入
# =============================================

# 检测目标主机 configuration.nix 是否有预置密码（非 null、非空）
# 输出预置密码值；无预置密码或 password=null 则静默返回
detect_preset_password() {
    local cfg="hosts/${TARGET_HOSTNAME}/configuration.nix"
    [ ! -f "$cfg" ] && return
    local line
    line=$(grep -E '^\s*password\s*=' "$cfg" | head -1)
    [ -z "$line" ] && return
    local pwd
    pwd=$(echo "$line" | sed -n 's/.*password\s*=\s*"\([^"]*\)".*/\1/p')
    [ -n "$pwd" ] && echo "$pwd"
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
chmod +x scripts/install.sh

# 预配置 Live ISO 的 /etc/nix/nix.conf —— 让首次 rebuild 能用 LAN 缓存
# （trusted-public-keys 是 restricted setting，flake nixConfig 发不了）
ensure_nix_conf_cache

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
# 用户登录密码 —— 交互提示 / 环境变量统一通过 -Q 传给 install.sh
if [ -n "$INITIAL_PASSWORD" ]; then
    INSTALL_ARGS+=(-Q "$INITIAL_PASSWORD")
fi

./scripts/install.sh "${INSTALL_ARGS[@]}"

success "安装配置完成！"
info "=========================================="
info "配置仓库位置: /mnt/etc/nixos（已由脚本自动克隆并生成主机配置）"
info "=========================================="
info "下一步操作（在 /mnt/etc/nixos 下执行）:"
info "  1. 检查 hosts/$TARGET_HOSTNAME/hardware-configuration.nix"
info "     - 确认磁盘 UUID 和挂载点正确"
info "     - 如果使用加密，确保 luks 配置正确"
info "  2. 安装系统:"
info "       cd /mnt/etc/nixos"
info "       sudo nixos-install --flake .#$TARGET_HOSTNAME"
info "     如提示 experimental Nix feature 'nix-command' is disabled，改用:"
info "       sudo NIX_CONFIG='experimental-features = nix-command flakes' nixos-install --flake .#$TARGET_HOSTNAME"
info "  3. 重启系统: reboot"
info "=========================================="
