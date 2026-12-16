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
set -e

# =============================================
# install.sh 设计契约（重要，修改脚本前请读）
# =============================================
#
# 1. 本脚本是仓库"新主机生成"的**唯一实现**。
#    - 内联拼接生成 hosts/<hostname>/configuration.nix + home/hosts/<hostname>.nix
#    - GPU 自动检测、类型差异（desktop/laptop/server 的 import / powerManagement / desktop 块）
#      全部硬编码在本脚本里。仓库 templates/host-template/configuration.nix
#      只是**纯参考文档**（给手动新建主机的用户看），本脚本不读它、不依赖它。
#    - 如果某天你改了类型差异的逻辑，必须**同时手动同步** templates/host-template/
#      configuration.nix 的注释块——否则模板会过时误导手动用户。
#
# 2. 本脚本**绝不修改已跟踪文件**。
#    - 只写 hosts/$HOSTNAME/configuration.nix（新建目录）
#    - 只写 home/hosts/$HOSTNAME.nix（新建文件）
#    - 绝不 sed/flock/git checkout 已跟踪文件（flake.nix / hosts/common / home/common / modules 等）
#    - flake.nix 通过 builtins.readDir ./hosts 自动发现新主机——零改动
#
# 3. git_track 只 add 新生成的两个路径（再加可选的 hardware-configuration.nix）。
#    不 `git add .`，不 add flake.nix。
# =============================================

# 显式启用 flakes / nix-command
# 安装介质（ISO）或尚未启用 flakes 的系统，nix.conf 里通常没有这两个实验性特性，
# 直接执行 nix flake / nixos-install --flake 会报:
#   experimental Nix feature 'nix-command' is disabled
# 脚本内所有 nix 调用统一走该数组，不依赖目标环境的 nix.conf
NIX=(nix --extra-experimental-features "nix-command flakes")

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1"
    exit 1
}

# 把生成/修改的文件加入 Git 索引
# 本仓库是 Git 仓库，Nix 对 git 类型的 flake 只读取「已跟踪」的文件，
# 未经 git add 的新文件会直接报: Path '...' in the repository is not tracked by Git
git_track() {
    git rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
    local path
    for path in "$@"; do
        if [ -e "$path" ]; then
            git add -- "$path" 2>/dev/null || true
        fi
    done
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
    echo "用法: $0 [选项]"
    echo
    echo "选项:"
    echo "  -h, --help          显示此帮助信息"
    echo "  -y, --yes           非交互式模式，自动确认所有提示"
    echo "  -f, --force         强制覆盖已存在的主机配置（默认保留现有）"
    echo "  -U, --username      指定用户名"
    echo "  -H, --hostname      指定主机名"
    echo "  -Q, --password      指定初始登录密码（仅 nixos-install 写入 shadow，之后 passwd 可改）"
    echo "  -G, --git-user      指定 Git 用户名"
    echo "  -E, --git-email     指定 Git 邮箱"
    echo "  -T, --host-type     指定主机类型: desktop/laptop/server"
    echo "  -W, --wm            指定窗口管理器: hyprland/niri (仅桌面/笔记本)"
    echo "  -S, --shell         指定桌面 Shell: dms/noctalia (仅桌面/笔记本)"
    echo "  -P, --polkit-agent  指定 polkit 代理: kde/hyprland (仅桌面/笔记本，默认 kde)"
    echo "  -N, --name          指定 flake 配置名称（默认使用主机名）"
    echo
    echo "示例:"
    echo "  $0 -y -U john -H my-desktop -Q secret -T desktop -W niri -S noctalia"
    exit 0
}

# 默认值
USERNAME=""
HOSTNAME=""
INITIAL_PASSWORD=""
FLAKE_NAME=""
FORCE_OVERWRITE="false"
GIT_USERNAME=""
GIT_EMAIL=""
HOST_TYPE_NAME=""
WINDOW_MANAGER=""
DESKTOP_SHELL=""
POLKIT_AGENT=""
NON_INTERACTIVE="false"
# 笔记本电源管理开关，默认关闭，由主机类型分支置为 true（避免未初始化变量）
POWER_MANAGEMENT="false"

# 解析命令行参数
while [[ $# -gt 0 ]]; do
    case $1 in
        -h|--help)
            usage
            ;;
        -y|--yes)
            NON_INTERACTIVE="true"
            shift
            ;;
        -f|--force)
            FORCE_OVERWRITE="true"
            shift
            ;;
        -U|--username)
            [ -n "${2:-}" ] || error "选项 $1 缺少用户名参数"
            USERNAME="$2"
            shift 2
            ;;
        -H|--hostname)
            [ -n "${2:-}" ] || error "选项 $1 缺少主机名参数"
            HOSTNAME="$2"
            shift 2
            ;;
        -Q|--password)
            [ -n "${2:-}" ] || error "选项 $1 缺少密码参数"
            INITIAL_PASSWORD="$2"
            shift 2
            ;;
        -G|--git-user)
            [ -n "${2:-}" ] || error "选项 $1 缺少 Git 用户名参数"
            GIT_USERNAME="$2"
            shift 2
            ;;
        -E|--git-email)
            [ -n "${2:-}" ] || error "选项 $1 缺少 Git 邮箱参数"
            GIT_EMAIL="$2"
            shift 2
            ;;
        -T|--host-type)
            [ -n "${2:-}" ] || error "选项 $1 缺少主机类型参数"
            HOST_TYPE_NAME="$2"
            shift 2
            ;;
        -W|--wm)
            [ -n "${2:-}" ] || error "选项 $1 缺少窗口管理器参数"
            WINDOW_MANAGER="$2"
            shift 2
            ;;
        -S|--shell)
            [ -n "${2:-}" ] || error "选项 $1 缺少桌面 Shell 参数"
            DESKTOP_SHELL="$2"
            shift 2
            ;;
        -P|--polkit-agent)
            [ -n "${2:-}" ] || error "选项 $1 缺少 polkit 代理参数"
            POLKIT_AGENT="$2"
            shift 2
            ;;
        -N|--name)
            [ -n "${2:-}" ] || error "选项 $1 缺少 flake 配置名称参数"
            FLAKE_NAME="$2"
            shift 2
            ;;
        *)
            error "未知选项: $1"
            ;;
    esac
done

info "=========================================="
info "       HL4W NixOS Configuration Installer"
info "=========================================="
echo

# 前置定位：切换到仓库根目录
# 脚本内所有路径（flake.nix、hosts/、home/、modules/）均相对仓库根目录；
# 若在其他目录执行（例如 sudo /path/to/scripts/install.sh），
# 会把主机配置写到错误位置，并在插入条目时失败，
# 最终表现为 flake does not provide attribute 'nixosConfigurations.<host>'
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]:-$0}")" >/dev/null 2>&1 && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/.." >/dev/null 2>&1 && pwd)"
if [ -z "$REPO_ROOT" ] || [ ! -d "$REPO_ROOT" ]; then
    error "无法定位脚本所在目录: ${SCRIPT_DIR:-未知}"
fi
cd "$REPO_ROOT" || error "无法切换到仓库根目录: $REPO_ROOT"
info "工作目录: $REPO_ROOT"

# 仓库根目录结构校验，避免在残缺副本上继续执行
if [ ! -f flake.nix ] || [ ! -d hosts ] || [ ! -d home ]; then
    error "仓库结构不完整（缺少 flake.nix / hosts / home）: $REPO_ROOT"
fi

# 非交互模式：缺失的必需参数直接报错，绝不进入阻塞式输入
if [ "$NON_INTERACTIVE" = "true" ]; then
    [ -n "$USERNAME" ] || error "非交互模式必须通过 -U/--username 指定用户名"
    [ -n "$HOSTNAME" ] || error "非交互模式必须通过 -H/--hostname 指定主机名"
    [ -n "$FLAKE_NAME" ] || FLAKE_NAME="$HOSTNAME"
    [ -n "$GIT_USERNAME" ] || GIT_USERNAME="$USERNAME"
    [ -n "$GIT_EMAIL" ] || GIT_EMAIL="$USERNAME@example.com"
    # 预置主机（如 demo）仓库已写好 desktop.windowManager/shell，
    # -y 模式下 SKIP_CONFIG_GEN=true，HOST_TYPE_NAME/WM/SHELL/POLKIT 不会被用到，
    # 无需强制通过 CLI 传递；若用户显式传了 -T/-W/-S 则仍会被使用（-f 覆盖场景）
    if [ -d "hosts/$HOSTNAME" ] && [ "$FORCE_OVERWRITE" != "true" ]; then
        [ -n "$HOST_TYPE_NAME" ] || HOST_TYPE_NAME="desktop"
        [ -n "$POLKIT_AGENT" ] || POLKIT_AGENT="kde"
    else
        # 新建/强制覆盖主机：必须指定完整的桌面参数
        [ -n "$HOST_TYPE_NAME" ] || error "非交互模式必须通过 -T/--host-type 指定主机类型"
        if [ "$HOST_TYPE_NAME" != "server" ]; then
            [ -n "$WINDOW_MANAGER" ] || error "非交互模式必须通过 -W/--wm 指定窗口管理器"
            [ -n "$DESKTOP_SHELL" ] || error "非交互模式必须通过 -S/--shell 指定桌面 Shell"
        fi
        [ -n "$POLKIT_AGENT" ] || POLKIT_AGENT="kde"
    fi
else
    # 交互式输入（如果没有通过参数提供）
    info "请输入以下配置信息:"
    echo
fi

if [ -z "$USERNAME" ]; then
    read -p "用户名：" -e USERNAME
    if [ -z "$USERNAME" ]; then
        error "用户名不能为空"
    fi
fi

# Linux 用户名规则（放宽，允许大写）: 字母/数字/下划线/连字符，首字符必须是字母或下划线
# NixOS 26.05 用 Perl 脚本 update-users-groups.pl 直接写 /etc/passwd，
# 不走 useradd / adduser 二进制的 USER_REGEX 限制，所以大写用户名可以正常工作
if ! [[ "$USERNAME" =~ ^[A-Za-z_][A-Za-z0-9_-]*$ ]]; then
    error "用户名 '$USERNAME' 只能包含字母、数字、下划线和连字符，且首字符必须是字母或下划线"
fi

if [ -z "$HOSTNAME" ]; then
    read -p "主机名：" -e HOSTNAME
    if [ -z "$HOSTNAME" ]; then
        error "主机名不能为空"
    fi
fi

# 主机名校验（放宽 RFC 952，允许大写字母: 内核和 hostnamectl 实际接受大写 hostname）
if ! [[ "$HOSTNAME" =~ ^[A-Za-z0-9-]+$ ]]; then
    error "主机名 '$HOSTNAME' 只能包含字母、数字和连字符"
fi

# 判断是新建主机还是更新现有主机
# - 新建: hosts/$HOSTNAME/configuration.nix 不存在 → 密码必须设置（空密码 = 无法登录）
# - 更新: 文件已存在（用户在已有系统上跑 install.sh 做配置升级）→ 密码可选
#         NixOS nixos-rebuild 不会覆盖 /etc/shadow 中已存在的密码字段
# - 预置: 文件已存在且包含 password = "..." 非空 → 沿用预置密码，跳过交互
HOST_EXISTS=0
if [ -f "hosts/$HOSTNAME/configuration.nix" ]; then
    HOST_EXISTS=1
    info "检测到已有主机配置 —— 更新模式，用户密码字段可跳过"
else
    info "新建主机配置"
fi

# 预置主机标记：仓库已有 hosts/$HOSTNAME 且未指定 -f 强制覆盖
# 这类主机（如 demo）仓库里已写好 desktop.windowManager/shell/password，
# 跳过 HOST_TYPE/WINDOW_MANAGER/DESKTOP_SHELL/POLKIT 的交互提示
PREBUILT_HOST="false"
if [ "$HOST_EXISTS" -eq 1 ] && [ "$FORCE_OVERWRITE" != "true" ]; then
    PREBUILT_HOST="true"
fi

# 检测目标主机 configuration.nix 是否有预置密码（非 null、非空）
# 输出预置密码值；无预置密码或 password=null 则静默返回
detect_preset_password() {
    local cfg="hosts/$HOSTNAME/configuration.nix"
    [ ! -f "$cfg" ] && return
    local line
    line=$(grep -E '^\s*password\s*=' "$cfg" | head -1)
    [ -z "$line" ] && return
    local pwd
    pwd=$(echo "$line" | sed -n 's/.*password\s*=\s*"\([^"]*\)".*/\1/p')
    [ -n "$pwd" ] && echo "$pwd"
}

# 初始登录密码
# 优先级：命令行 -Q > 预置密码（hosts/$HOSTNAME/configuration.nix）> 交互提示
# - 新建主机: 密码为空 → error（install.sh 负责生成配置 + nixos-install 写入 shadow，
#   空密码会导致 SDDM/tty 全部无法登录）
# - 更新主机: 密码为空 → 配置里写 password = null（NixOS rebuild 不碰 shadow）
# - 预置主机: 检测到 password = "xxx"（非 null 非空）→ 自动沿用，跳过交互
if [ -z "$INITIAL_PASSWORD" ]; then
    if PRESET_PASSWORD=$(detect_preset_password); then
        info "检测到 hosts/$HOSTNAME/configuration.nix 有预置密码，跳过交互输入"
        INITIAL_PASSWORD="$PRESET_PASSWORD"
    elif [ "$NON_INTERACTIVE" = "true" ]; then
        # 非交互模式：-Q 缺失
        if [ "$HOST_EXISTS" -eq 0 ]; then
            error "非交互模式下必须通过 -Q/--password 指定初始密码（新建主机不允许空密码）"
        fi
        # 更新模式允许跳过，留空即可
    else
        # 交互模式提示
        if [ "$HOST_EXISTS" -eq 0 ]; then
            # 新建主机：必须设置密码
            while true; do
                read -rsp "初始登录密码（必填，用于 SDDM/tty 登录）：" INITIAL_PASSWORD
                echo
                if [ -n "$INITIAL_PASSWORD" ]; then
                    read -rsp "再次确认密码：" INITIAL_PASSWORD_CONFIRM
                    echo
                    [ "$INITIAL_PASSWORD" = "$INITIAL_PASSWORD_CONFIRM" ] && break
                    warn "两次输入的密码不一致，请重试"
                    INITIAL_PASSWORD=""
                else
                    warn "密码不能为空"
                fi
            done
        else
            # 更新主机：可选
            read -rsp "初始登录密码（可留空保留原密码）：" INITIAL_PASSWORD
            echo
        fi
    fi
fi

if [ -z "$FLAKE_NAME" ]; then
    read -p "Flake 配置名称（默认使用主机名）：" -e FLAKE_NAME
    if [ -z "$FLAKE_NAME" ]; then
        FLAKE_NAME="$HOSTNAME"
        info "使用主机名作为 flake 配置名称: $FLAKE_NAME"
    fi
fi

# Flake 配置名校验: 作为 nixosConfigurations 的子键，首字符必须是字母/数字/下划线/连字符，
# 后续只能是字母/数字/下划线/连字符（允许大写，nix 属性名完全支持大写）
if ! [[ "$FLAKE_NAME" =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
    error "Flake 配置名 '$FLAKE_NAME' 只能包含字母、数字、下划线和连字符，且首字符不能是连字符"
fi

if [ -z "$GIT_USERNAME" ]; then
    read -p "Git 用户名：" -e GIT_USERNAME
    if [ -z "$GIT_USERNAME" ]; then
        warn "Git 用户名为空，将使用默认值"
        GIT_USERNAME="$USERNAME"
    fi
fi

if [ -z "$GIT_EMAIL" ]; then
    read -p "Git 邮箱：" -e GIT_EMAIL
    if [ -z "$GIT_EMAIL" ]; then
        warn "Git 邮箱为空，将使用默认值"
        GIT_EMAIL="$USERNAME@example.com"
    fi
fi

# Git 邮箱格式校验: 简单正则（git 对邮箱格式要求宽松，不做 RFC 5322 严格校验）
if ! [[ "$GIT_EMAIL" =~ ^.+@.+\..+$ ]]; then
    error "Git 邮箱 '$GIT_EMAIL' 格式不正确"
fi

# =============================================
# 主机类型 / 窗口管理器 / 桌面 Shell / polkit 代理
# 预置主机（PREBUILT_HOST=true）: 跳过全部交互提示，仓库 configuration.nix 已写好
# 若用户显式通过 -T/-W/-S/-P 传入，仍按用户指定值使用
# =============================================

if [ "$PREBUILT_HOST" = "true" ]; then
    # 预置主机跳过 HOST_TYPE/WM/SHELL/POLKIT 交互 —— 仓库已写好 desktop.windowManager/shell
    # SKIP_CONFIG_GEN=true 时这些值不会被后续逻辑用到
    if [ -z "$HOST_TYPE_NAME" ]; then
        HOST_TYPE_NAME="desktop"
        info "预置主机，跳过主机类型提示（默认 desktop）"
    fi
    if [ "$HOST_TYPE_NAME" != "server" ]; then
        [ -n "$WINDOW_MANAGER" ] || WINDOW_MANAGER="niri"
        [ -n "$DESKTOP_SHELL" ] || DESKTOP_SHELL="noctalia"
        [ -n "$POLKIT_AGENT" ] || POLKIT_AGENT="kde"
        info "预置主机，跳过窗口管理器 / Shell / polkit 提示（沿用仓库配置）"
    fi
else
    # 非预置主机：完整交互提示
    if [ -z "$HOST_TYPE_NAME" ]; then
        echo
        info "选择主机类型:"
        echo "  1) Desktop (台式机 - 高性能硬件)"
        echo "  2) Laptop (笔记本 - 电池管理、触摸板)"
        echo "  3) Server (服务器 - 无桌面环境)"
        read -p "请输入选择 (1/2/3): " -e HOST_TYPE
        case $HOST_TYPE in
            1)
                HOST_TYPE_NAME="desktop"
                ;;
            2)
                HOST_TYPE_NAME="laptop"
                ;;
            3)
                HOST_TYPE_NAME="server"
                ;;
            *)
                error "无效选择"
                ;;
        esac
    fi

    if [ "$HOST_TYPE_NAME" != "server" ]; then
        if [ -z "$WINDOW_MANAGER" ]; then
            echo
            info "选择窗口管理器:"
            echo "  1) Niri (现代平铺，默认)"
            echo "  2) Hyprland (动态平铺)"
            read -p "请输入选择 (1/2): " -e WM_CHOICE
            case $WM_CHOICE in
                1|"")
                    WINDOW_MANAGER="niri"
                    ;;
                2)
                    WINDOW_MANAGER="hyprland"
                    ;;
                *)
                    error "无效选择"
                    ;;
            esac
        fi

        if [ -z "$DESKTOP_SHELL" ]; then
            echo
            info "选择桌面 Shell:"
            echo "  1) Noctalia-Shell (现代化桌面集成 Shell，默认)"
            echo "  2) DMS-Shell (轻量级)"
            read -p "请输入选择 (1/2): " -e SHELL_CHOICE
            case $SHELL_CHOICE in
                1|"")
                    DESKTOP_SHELL="noctalia"
                    ;;
                2)
                    DESKTOP_SHELL="dms"
                    ;;
                *)
                    error "无效选择"
                    ;;
            esac
        fi

        if [ -z "$POLKIT_AGENT" ]; then
            echo
            info "选择 polkit 代理:"
            echo "  1) KDE (polkit-kde-agent-1，功能完整，推荐)"
            echo "  2) Hyprland (hyprpolkitagent，更轻量)"
            read -p "请输入选择 (1/2，默认 1): " -e POLKIT_CHOICE
            case $POLKIT_CHOICE in
                2)
                    POLKIT_AGENT="hyprland"
                    ;;
                *)
                    POLKIT_AGENT="kde"
                    ;;
            esac
        fi
    fi
fi

# 统一校验取值合法性（交互输入与命令行参数都需校验）
case "$HOST_TYPE_NAME" in
    desktop|laptop|server) ;;
    *) error "无效的主机类型: $HOST_TYPE_NAME（可选: desktop/laptop/server）" ;;
esac

if [ "$HOST_TYPE_NAME" != "server" ]; then
    case "$WINDOW_MANAGER" in
        hyprland|niri) ;;
        *) error "无效的窗口管理器: $WINDOW_MANAGER（可选: hyprland/niri）" ;;
    esac
    case "$DESKTOP_SHELL" in
        dms|noctalia) ;;
        *) error "无效的桌面 Shell: $DESKTOP_SHELL（可选: dms/noctalia）" ;;
    esac
    case "$POLKIT_AGENT" in
        kde|hyprland) ;;
        *) error "无效的 polkit 代理: $POLKIT_AGENT（可选: kde/hyprland）" ;;
    esac
fi

echo
info "配置摘要:"
echo "------------------------------------------"
echo "用户名：        $USERNAME"
echo "主机名：        $HOSTNAME"
echo "初始密码：      $([ -n "$INITIAL_PASSWORD" ] && echo "已设置" || echo "未设置（空密码）")"
echo "Flake 名称:      $FLAKE_NAME"
echo "主机类型：      $HOST_TYPE_NAME"
echo "窗口管理器：    ${WINDOW_MANAGER:-无}"
echo "桌面 Shell:      ${DESKTOP_SHELL:-无}"
echo "polkit 代理:     ${POLKIT_AGENT:-无}"
echo "Git 用户名：    $GIT_USERNAME"
echo "Git 邮箱：      $GIT_EMAIL"
echo "------------------------------------------"

if ! confirm "确认以上配置是否正确？"; then
    error "用户取消安装"
fi

echo
info "开始配置项目..."

# 生成模板用的转义变量（heredoc 展开时需要防止特殊字符破坏 Nix 语法）
# bash 原生字符串替换实现，不依赖 sed
_escape_nix() {
    local s=$1
    s=${s//\\/\\\\}   # \ → \\
    s=${s//\//\\/}    # / → \/
    printf '%s' "$s"
}
USERNAME_ESC=$(_escape_nix "$USERNAME")
GIT_USERNAME_ESC=$(_escape_nix "$GIT_USERNAME")
GIT_EMAIL_ESC=$(_escape_nix "$GIT_EMAIL")

# 密码需要转义双引号和反斜杠，因为在 Nix 字符串字面量里用双引号包裹
_escape_nix_string() {
    local s=$1
    s=${s//\\/\\\\}   # \ → \\
    s=${s//\"/\\\"}   # " → \"
    printf '%s' "$s"
}
INITIAL_PASSWORD_ESC=$(_escape_nix_string "$INITIAL_PASSWORD")
unset -f _escape_nix _escape_nix_string

# =============================================
# GPU 硬件检测
# =============================================
info "检测 GPU 硬件..."

GPU_TYPE=""
GPU_KERNEL_PARAMS=""
GPU_IMPORTS=""

# 检测 NVIDIA 显卡
if lspci 2>/dev/null | grep -qi "nvidia"; then
    GPU_TYPE="nvidia"
    info "检测到 NVIDIA 显卡"
    GPU_IMPORTS="    ../../modules/hardware/nvidia.nix"
    GPU_KERNEL_PARAMS='
  # NVIDIA 显卡配置
  boot.kernelParams = [
    "nvidia_drm.modeset=1"
    "nvidia_drm.fbdev=1"
  ];'
# 检测 AMD 显卡
elif lspci 2>/dev/null | grep -qiE "(vga|3d).*amd|ati|radeon"; then
    GPU_TYPE="amd"
    info "检测到 AMD/ATI 显卡"
    GPU_KERNEL_PARAMS='
  boot.kernelParams = [
    "amdgpu.si_support=1"
    "amdgpu.cik_support=1"
  ];'
# 检测 Intel 集成显卡
elif lspci 2>/dev/null | grep -qiE "(vga|3d).*intel"; then
    GPU_TYPE="intel"
    info "检测到 Intel 集成显卡（使用内核默认驱动参数）"
else
    GPU_TYPE="unknown"
    info "未识别显卡类型，使用通用配置"
fi

echo "  GPU 类型：     ${GPU_TYPE}"
echo "------------------------------------------"

# =============================================
# Patch 预置主机的 desktop 配置
# 场景：仓库已有 hosts/$HOSTNAME/configuration.nix（如 demo），
# 但用户显式通过 CLI 传了 -W/-S/-P 想改桌面组合。
# 不能全量重写（会丢失 demo 的 devTools/wallpaperColor=false / docker=false 等精简配置），
# 只 patch windowManager / shell / polkitAgent 这几个字段。
#
# 兼容两种 Nix 写法:
#   格式 A（demo 用）: desktop.windowManager = "niri";   ← 行级 . 访问
#   格式 B（install.sh 生成）: desktop = { windowManager = "..."; shell = "..."; };  ← 块级
#
# 安全保障: windowManager 仅 hyprland/niri，shell 仅 dms/noctalia，polkitAgent 仅 kde/hyprland，
# 这些值不含 sed 特殊字符（/ & 换行）。
# =============================================
patch_desktop_options() {
    local cfg="hosts/$HOSTNAME/configuration.nix"
    [ ! -f "$cfg" ] && return 0

    local patched=""

    # --- windowManager ---
    if [ -n "$WINDOW_MANAGER" ]; then
        # 格式 A: desktop.windowManager = "niri";  → 全局替换字面量
        sed -i "s/desktop\.windowManager = \"[^\"]*\"/desktop.windowManager = \"$WINDOW_MANAGER\"/" "$cfg"
        # 格式 B: desktop = { ... windowManager = "niri"; ... };  → 块内替换
        sed -i "/desktop = {/,/};/s/windowManager = \"[^\"]*\"/windowManager = \"$WINDOW_MANAGER\"/" "$cfg"
        patched="windowManager=$WINDOW_MANAGER"
    fi

    # --- shell ---
    if [ -n "$DESKTOP_SHELL" ]; then
        sed -i "s/desktop\.shell = \"[^\"]*\"/desktop.shell = \"$DESKTOP_SHELL\"/" "$cfg"
        sed -i "/desktop = {/,/};/s/shell = \"[^\"]*\"/shell = \"$DESKTOP_SHELL\"/" "$cfg"
        if [ -n "$patched" ]; then
            patched="$patched, shell=$DESKTOP_SHELL"
        else
            patched="shell=$DESKTOP_SHELL"
        fi
    fi

    # --- polkitAgent ---
    if [ -n "$POLKIT_AGENT" ]; then
        sed -i "s/desktop\.polkitAgent = \"[^\"]*\"/desktop.polkitAgent = \"$POLKIT_AGENT\"/" "$cfg"
        sed -i "/desktop = {/,/};/s/polkitAgent = \"[^\"]*\"/polkitAgent = \"$POLKIT_AGENT\"/" "$cfg"
        if [ -n "$patched" ]; then
            patched="$patched, polkitAgent=$POLKIT_AGENT"
        else
            patched="polkitAgent=$POLKIT_AGENT"
        fi
    fi

    if [ -n "$patched" ]; then
        info "已 patch hosts/$HOSTNAME/configuration.nix 桌面配置: $patched"
    fi
}

# =============================================
# 创建主机配置目录
# 关键语义:
#   默认主机目录已存在 → 保留现有配置（比如仓库里预装的 demo 精简版）
#   只有显式传 -f/--force 才会覆盖重写
#   -y 非交互模式下也遵循这个默认（安全优先）
# =============================================
SKIP_CONFIG_GEN="false"
if [ -d "hosts/$HOSTNAME" ]; then
    if [ "$FORCE_OVERWRITE" = "true" ]; then
        warn "主机 $HOSTNAME 已存在（--force），将覆盖重写"
        info "备份现有配置..."
        mv "hosts/$HOSTNAME" "hosts/${HOSTNAME}_backup_$(date +%Y%m%d_%H%M%S)"
    elif [ "$NON_INTERACTIVE" = "true" ]; then
        # -y 模式下默认跳过（仓库预装主机: demo）
        info "主机 $HOSTNAME 已存在 —— 保留现有配置（-f 强制覆盖）"
        SKIP_CONFIG_GEN="true"
    else
        # 交互模式：给用户选择
        warn "主机 $HOSTNAME 已存在"
        if confirm "是否保留现有配置？（选 No 则覆盖重写）"; then
            info "保留现有配置"
            SKIP_CONFIG_GEN="true"
        else
            info "备份现有配置..."
            mv "hosts/$HOSTNAME" "hosts/${HOSTNAME}_backup_$(date +%Y%m%d_%H%M%S)"
        fi
    fi
fi

if [ "$SKIP_CONFIG_GEN" != "true" ]; then
    info "创建主机配置目录..."
    mkdir -p "hosts/$HOSTNAME"
else
    info "跳过配置生成（使用现有 hosts/$HOSTNAME/）"
fi

# 预置主机 + 用户显式传了桌面参数 → patch 现有 configuration.nix 中的 desktop 字段
# 不能全量重写（会丢失 demo 的 devTools/wallpaperColor=false / docker=false 等精简配置）
if [ "$SKIP_CONFIG_GEN" = "true" ] && [ "$PREBUILT_HOST" = "true" ]; then
    NEED_PATCH="false"
    [ -n "$WINDOW_MANAGER" ] && NEED_PATCH="true"
    [ -n "$DESKTOP_SHELL" ] && NEED_PATCH="true"
    [ -n "$POLKIT_AGENT" ] && NEED_PATCH="true"
    if [ "$NEED_PATCH" = "true" ]; then
        patch_desktop_options
    fi
fi

# =============================================
# 生成主机 configuration.nix
# =============================================
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
info "生成主机 configuration.nix..."
cat > "hosts/$HOSTNAME/configuration.nix" << EOF
{ pkgs, ... }:

{
  imports = [
    ../common/default.nix
    # hardware-configuration.nix 由 nixos-generate-config 生成（install.sh 自动尝试），
    # 包含每台机器独有的硬件信息: fileSystems、swap、网卡、显卡、固件加载等
    # 若未自动生成，请手动执行: sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix
    ./hardware-configuration.nix
EOF

case $HOST_TYPE_NAME in
    desktop)
        echo "    ../../modules/desktops/desktop.nix" >> "hosts/$HOSTNAME/configuration.nix"
        ;;
    laptop)
        echo "    ../../modules/desktops/desktop.nix" >> "hosts/$HOSTNAME/configuration.nix"
        echo "    ../../modules/hardware/bluetooth.nix" >> "hosts/$HOSTNAME/configuration.nix"
        POWER_MANAGEMENT=true
        ;;
    server)
        ;;
esac

# 添加 NVIDIA 模块导入
if [ "$GPU_TYPE" = "nvidia" ]; then
    echo "$GPU_IMPORTS" >> "hosts/$HOSTNAME/configuration.nix"
fi

cat >> "hosts/$HOSTNAME/configuration.nix" << EOF
  ];

  networking.hostName = "$HOSTNAME";

  # 用户声明（install.sh 直接写入目标配置，不再 sed flake.nix）
  users.users.$USERNAME_ESC = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "video" "audio" ];
    # Docker 用户组按需加（启用 Docker daemon 时需要）:
    #   extraGroups = [ ... "docker" ];
    shell = pkgs.zsh;
EOF

# 密码行：仅在非空时写入
# 新建主机一定有密码（上面已强制）；更新主机可能跳过（保留 shadow 中已有密码）
if [ -n "$INITIAL_PASSWORD" ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF
    # 初始密码 —— 仅 nixos-install 时写入 shadow；nixos-rebuild 不会覆盖已改密码
    # 首次登录后请运行 passwd 修改
    password = "$INITIAL_PASSWORD_ESC";
EOF
else
    # 更新主机跳过密码字段 —— 显式写 null 表示"不管理此选项"，
    # NixOS rebuild 不会去 shadow 里清除已存在的密码
    echo '    # 密码字段跳过（更新模式） —— 使用 shadow 中已有密码' >> "hosts/$HOSTNAME/configuration.nix"
    echo '    password = null;' >> "hosts/$HOSTNAME/configuration.nix"
fi

cat >> "hosts/$HOSTNAME/configuration.nix" << EOF
  };

  # Home Manager 用户绑定（install.sh 直接写入目标配置，不再依赖 flake.nix 占位符）
  home-manager.users.$USERNAME_ESC = import ../../home/hosts/$HOSTNAME.nix;
EOF

# 添加 GPU 内核参数
if [ -n "$GPU_KERNEL_PARAMS" ]; then
    echo "$GPU_KERNEL_PARAMS" >> "hosts/$HOSTNAME/configuration.nix"
fi

# 添加桌面配置选项（仅桌面/笔记本）
if [ "$HOST_TYPE_NAME" != "server" ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF

  # 桌面配置
  desktop = {
    windowManager = "$WINDOW_MANAGER";
    shell = "$DESKTOP_SHELL";
    enableInputMethod = true;
    polkitAgent = "${POLKIT_AGENT:-kde}";
  };
EOF
fi

if [ "$POWER_MANAGEMENT" = true ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF

  powerManagement = {
    enable = true;
    cpuFreqGovernor = "powersave";
  };
EOF
fi

if [ "$HOST_TYPE_NAME" = "server" ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF

  services.openssh.enable = true;
EOF
fi

echo "}" >> "hosts/$HOSTNAME/configuration.nix"

# =============================================
# 创建用户 Home Manager 配置
# =============================================
info "创建用户 Home Manager 配置..."
mkdir -p "home/hosts"

# 检查是否已存在主机用户配置
if [ -f "home/hosts/$HOSTNAME.nix" ]; then
    warn "用户配置 $HOSTNAME.nix 已存在，将更新"
fi

cat > "home/hosts/$HOSTNAME.nix" << EOF
{ pkgs, config, inputs, ... }:

{
  imports = [
    ../common/default.nix
EOF

if [ "$HOST_TYPE_NAME" != "server" ]; then
    echo "    ../common/apps.nix" >> "home/hosts/$HOSTNAME.nix"
    # 导入用户级主题基础块（GTK/XDG 图标，无条件）
    echo "    ../common/theme-gtk.nix" >> "home/hosts/$HOSTNAME.nix"
    # WM 的 HM 配置不再按 $WINDOW_MANAGER 分支写出：
    # home/common/wm.nix 从 osConfig.desktop.windowManager 派生
    # niri+theme-niri 或 hyprland+theme-hyprland 的 import。
    # 这样「用哪个 WM」只剩一个事实来源 —— 下面 configuration.nix 里的 option，
    # 不会出现「option 说 niri、HM 却 import 了 hyprland.nix」这种静默不一致。
    echo "    ../common/wm.nix" >> "home/hosts/$HOSTNAME.nix"
fi

echo "  ];" >> "home/hosts/$HOSTNAME.nix"

# Git 覆盖默认值（home/common/git.nix 用了 mkDefault）
# 不在 home/common/git.nix 上 sed 修改，改为在主机级文件里覆盖
cat >> "home/hosts/$HOSTNAME.nix" << GITEOF

  # Git 覆盖默认值
  programs.git.settings.user.name = "${GIT_USERNAME_ESC}";
  programs.git.settings.user.email = "${GIT_EMAIL_ESC}";
GITEOF

echo "}" >> "home/hosts/$HOSTNAME.nix"

fi  # SKIP_CONFIG_GEN — 跳过 configuration.nix + home 配置生成

# =============================================
# Git 索引 — 只 add 新生成的主机文件
# 硬件配置由用户自行生成后决定是否入库（每台机器私有）
# flake.nix 已自动发现主机（builtins.readDir），无需 install.sh 修改
# =============================================
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
    git_track "hosts/$HOSTNAME" "home/hosts/$HOSTNAME.nix"
    if [ -f "hosts/$HOSTNAME/hardware-configuration.nix" ]; then
        git_track "hosts/$HOSTNAME/hardware-configuration.nix"
    fi
fi

# =============================================
# 生成硬件配置
# =============================================
echo
if confirm "是否立即生成硬件配置？(需要 sudo 权限)"; then
    info "生成硬件配置..."
    if command -v nixos-generate-config &> /dev/null; then
        # 安装介质场景下目标系统根目录挂载在 /mnt，
        # 必须传入 --root /mnt 才能探测到正确的挂载点与 UUID
        GEN_ARGS=(--show-hardware-config)
        if [ -d /mnt/etc ] && mountpoint -q /mnt 2>/dev/null; then
            GEN_ARGS=(--root /mnt --show-hardware-config)
        fi

        if sudo nixos-generate-config "${GEN_ARGS[@]}" > "hosts/$HOSTNAME/hardware-configuration.nix"; then
            info "硬件配置已生成: hosts/$HOSTNAME/hardware-configuration.nix"
            info "建议检查并编辑硬件配置文件，确保磁盘 UUID 和挂载点正确"
            # 硬件配置包含私有硬件信息，由用户自行决定是否入库
            if confirm "是否将硬件配置加入 Git 索引？（硬件配置包含每台机器私有信息，通常需要手动编辑后再提交）"; then
                git_track "hosts/$HOSTNAME/hardware-configuration.nix"
            fi
        else
            warn "自动生成硬件配置失败，请手动运行: sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix"
        fi
    else
        warn "nixos-generate-config 命令不可用（可能不在 NixOS 安装介质中）"
        info "请在 NixOS 安装介质中运行以下命令生成硬件配置:"
        info "  sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix"
        warn "硬件配置未生成，后续需要手动处理"
    fi
else
    info "跳过自动生成硬件配置"
    warn "⚠️  硬件配置文件尚未创建!"
    info "请在 NixOS 安装介质中手动生成:"
    info "  sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix"
    info "  git add hosts/$HOSTNAME/hardware-configuration.nix   # Nix 只读取已跟踪文件"
fi

# =============================================
# 验证配置
# =============================================
echo

# 先把生成的文件加入 Git 索引：flake 只读取已跟踪文件，
# 未跟踪会让下面的 nix eval 直接报 "Path ... is not tracked by Git"。
git_track "hosts/$HOSTNAME/configuration.nix" "home/hosts/$HOSTNAME.nix"
HOST_HW="hosts/$HOSTNAME/hardware-configuration.nix"
if [ -f "$HOST_HW" ]; then
    git_track "$HOST_HW"
fi

# 单主机 eval 验证 —— 装上之前唯一能提前发现「这版代码把该组合弄坏了」的闸门。
#
# 为什么强制 config.system.build.toplevel.drvPath：
#   NixOS 的 option 求值是**按 option 惰性**的。强制一个便宜叶子（比如
#   config.networking.hostName）只会求值那一个 option 的定义，
#   environment.systemPackages / boot.* / Home Manager 子模块里的错误
#   全都不会触发。只有 toplevel 会把整棵模块树走一遍。
#
# 为什么用 .drvPath 而不是 nix build：
#   只 instantiate（求值 + 生成推导图），不做 realisation（下载/编译）。
#
# ── 为什么这里必须 timeout + </dev/null（实机踩过：会无限阻塞）───────────
# 1. 首次求值要先把 flake 输入（github:nixpkgs / github:home-manager）拉到本地。
#    setup-disk.sh 是「刚 clone 完仓库就调本脚本」，此时 nix 从未拉过这些输入；
#    国内访问 github 不通时会卡在 TCP 重试上，表现就是「一直不动」。
#    → timeout 给等待设上限，超时按「跳过」处理，绝不让装机死在这里。
# 2. flake.nix 里有 nixConfig.substituters。以非 trusted user 求值时，nix 会在
#    stdin 上问 “do you want to allow configuration setting 'substituters' …”。
#    若 stdin 是 setup-disk.sh 继承下来的管道/TTY 且一直开着，就永远等不到回答。
#    → </dev/null 让任何交互拿到 EOF 直接走默认值；
#      --option accept-flake-config true 更进一步，直接不触发这个确认。
# 3. 原来把 stderr 也一起塞进 $( … ) 是致命的：nix 的下载进度、警告、那句确认
#    全走 stderr，被捕获后既看不见也无法回答，故障表现成「连输出都没有」。
#    → 现在只捕获 stdout（drvPath），stderr 直通终端，进度和错误实时可见。
EVAL_TIMEOUT="${EVAL_TIMEOUT:-120}"

validate_host_config() {
    if [ ! -f "$HOST_HW" ]; then
        info "跳过 eval 验证：$HOST_HW 不存在"
        info "  缺少文件系统 / 引导配置时 eval 必然失败，与本次生成的配置无关。"
        info "  生成硬件配置后可单独重跑："
        info "    nix eval --raw .#nixosConfigurations.$FLAKE_NAME.config.system.build.toplevel.drvPath"
        return 0
    fi

    # timeout 在 NixOS 安装介质上由 coreutils 提供；万一没有就退化为不限时，
    # 仍然保留 </dev/null（那是防阻塞的关键），并明确提示用户可以 Ctrl-C。
    local to=()
    if command -v timeout >/dev/null 2>&1; then
        to=(timeout -k 5 "$EVAL_TIMEOUT")
    else
        warn "未找到 timeout 命令，本次 eval 不设时间上限（可 Ctrl-C 中断）"
    fi

    info "eval 验证 $FLAKE_NAME（只 instantiate；首次可能要先下载 flake 输入，最多等待 ${EVAL_TIMEOUT}s）..."

    # stdout 捕获（drvPath），stderr 直通终端；stdin 隔离到 /dev/null
    local out rc=0
    out=$("${to[@]}" "${NIX[@]}" eval --raw --no-write-lock-file \
        --option accept-flake-config true \
        ".#nixosConfigurations.$FLAKE_NAME.config.system.build.toplevel.drvPath" \
        </dev/null) || rc=$?

    if [ "$rc" -eq 0 ]; then
        info "✅ eval 通过: $out"
        return 0
    fi

    # 超时 ≠ 配置错误。必须分开提示，否则用户会去翻根本不存在的语法错误。
    if [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; then
        warn "⏱  eval 超时（${EVAL_TIMEOUT}s）—— 已跳过，继续安装（不阻断）"
        warn "   最常见原因：首次求值要从 github 拉 nixpkgs / home-manager 的 flake 输入，"
        warn "   网络不通时会一直卡住（本仓库文档也记录过 github 在国内不可达）。"
        warn "   这不是配置错误。可选后续动作："
        warn "     nix flake metadata                       # 先把 flake 输入预取到本地"
        warn "     nix eval --raw .#nixosConfigurations.$FLAKE_NAME.config.system.build.toplevel.drvPath"
        warn "   或放宽上限重跑：EVAL_TIMEOUT=600 再执行本步骤"
        return 1
    fi

    # 非超时失败：stderr 已经在终端上原样打印过了，这里不再重复贴一份。
    warn "❌ eval 失败（退出码 $rc，不阻断）—— 错误原文见上方 nix 输出"
    warn "   排查建议: 若刚执行过 nix flake update，先排除镜像 / metadata 问题；"
    warn "   否则按上面的报错定位到具体模块，修好后重跑："
    warn "     nix eval --raw .#nixosConfigurations.$FLAKE_NAME.config.system.build.toplevel.drvPath"
    return 1
}

validate_host_config || true

# 全仓库体检：评估所有主机 + 所有 checks，但不构建（--no-build）。
# 会为每台主机各付一次完整 eval，主机多了明显变慢，所以放在可选分支里，
# 并且加 --no-build —— 否则会去 build checks，把 niri / Hyprland 闭包
# 一起拉进 Live ISO 环境。
if confirm "是否额外做一次全仓库体检（nix flake check --no-build，较慢）？"; then
    if "${NIX[@]}" flake check --no-build; then
        info "✅ 全仓库体检通过"
    else
        warn "❌ 全仓库体检未通过，请检查上面的错误信息（不影响本次安装）"
    fi
fi

# =============================================
# 完成信息
# =============================================
echo
info "=========================================="
info "         配置完成!"
info "=========================================="
echo
info "项目已配置完成，可以使用以下命令更新系统:"
echo "------------------------------------------"
echo ""
echo "📦 系统更新命令:"
echo "------------------------------------------"
echo "# 修改 modules/ 目录后更新系统:"
echo "  sudo nixos-rebuild switch --flake .#$FLAKE_NAME"
echo ""
echo "# 修改 home/ 目录后更新用户配置（随系统重建一起激活，无需单独执行）:"
echo "  sudo nixos-rebuild switch --flake .#$FLAKE_NAME"
echo ""
echo "# 更新 flake 依赖（升级 nixpkgs 等）:"
echo "  nix flake update"
echo ""
echo "# 一键更新脚本（推荐）:"
echo "  ./scripts/update.sh"
echo ""
echo "🔧 验证命令:"
echo "------------------------------------------"
echo "# 检查配置语法:"
echo "  nix flake check"
echo ""
echo "# 测试构建（不部署）:"
echo "  nix build .#nixosConfigurations.\"$FLAKE_NAME\".config.system.build.toplevel"
echo ""
echo "# 回滚到上一代:"
echo "  sudo nixos-rebuild switch --rollback"
echo ""
echo "# 如提示 experimental Nix feature 'nix-command' is disabled，请将命令写成:"
echo "  nix --extra-experimental-features \"nix-command flakes\" flake lock"
echo ""
echo "📝 后续步骤:"
echo "------------------------------------------"
echo "1. 确保硬件配置已生成并已加入 Git 索引:"
echo "   hosts/$HOSTNAME/hardware-configuration.nix"
echo "   git add hosts/$HOSTNAME"
echo ""
echo "2. 编辑 hardware-configuration.nix，确认:"
echo "   - 根分区 device 指向正确的磁盘/分区"
echo "   - boot 分区挂载点正确"
echo "   - swap 配置正确"
echo ""
echo "3. 在 NixOS 安装介质中部署系统:"
echo "   sudo nixos-rebuild switch --flake .#$FLAKE_NAME"
echo ""
echo "4. 用户配置随系统重建一起激活，无单独的 home-manager switch 命令"
echo "------------------------------------------"
echo
info "提示: 安装完成后，您可以随时修改 modules/ 或 home/ 目录中的文件,"
info "然后运行 'sudo nixos-rebuild switch --flake .#$FLAKE_NAME' 来应用更改!"
