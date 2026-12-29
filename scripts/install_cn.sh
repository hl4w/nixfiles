#!/usr/bin/env bash
# Author: Silas Zhang (2026)
# shellcheck shell=bash
# NixOS 兼容性：安装环境中可能没有 /usr/bin/env，不能只依赖 shebang 定位 bash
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
# install_cn.sh 设计契约（修改本脚本前请先读）
# =============================================
#
# 1. 本脚本是仓库"新主机生成"的**唯一实现**。
#    - 通过内联拼接生成 hosts/<hostname>/configuration.nix 与
#      home/hosts/<hostname>.nix
#    - GPU 自动检测与类型差异（desktop/laptop/server 的 import /
#      powerManagement / desktop 块）全部硬编码在本脚本中。仓库里的
#      templates/host-template/configuration.nix 只是**纯参考文档**
#      （供手动新建主机的用户阅读），本脚本既不读取也不依赖它。
#    - 一旦改动类型差异逻辑，必须**同时手动同步** templates/host-template/
#      configuration.nix 的注释块，否则模板会过时并误导手动新建主机的用户。
#
# 2. 本脚本**绝不修改已跟踪文件**。
#    - 只写 hosts/$HOSTNAME/configuration.nix（新建目录）
#    - 只写 home/hosts/$HOSTNAME.nix（新建文件）
#    - 不对已跟踪文件（flake.nix / hosts/common / home/common / modules 等）
#      执行 sed / flock / git checkout
#    - flake.nix 通过 builtins.readDir ./hosts 自动发现新主机，无需任何改动
#
# 3. git_track 只 add 新生成的两个路径（外加可选的
#    hardware-configuration.nix），不调用 `git add .`，也不 add flake.nix。
# =============================================

# 显式启用 flakes / nix-command
# 安装介质（ISO）或尚未启用 flakes 的系统，nix.conf 里通常不含这两个实验性
# 特性，直接执行 nix flake / nixos-install --flake 会报:
#   experimental Nix feature 'nix-command' is disabled
# 脚本内所有 nix 调用统一经由该数组，不依赖目标环境的 nix.conf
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

# ── 弱网加固 + 可选输入覆盖 ─────────────────────────────────────────
# 1) 放宽下载超时：flake 输入（如 wowtype 的 github tarball）在弱网下
#    用默认 15s 连接超时几乎必然失败，表现为 eval 阶段重试 5 次后报错。
NIX+=(--option connect-timeout 60 --option download-attempts 5)

# 2) WOWTYPE_SRC=/path：用本地源码替代 flake input `wowtype`。
#    flake 输入以 narHash 为缓存键 —— 用 curl 把 tar.gz 拉到本地，nix 并不认；
#    只有 --override-input path: 能让"预下载"真正生效（内网/离线装机常用）。
#    该目录必须是 wowtype 仓库根（含 flake.nix）。
if [ -n "${WOWTYPE_SRC:-}" ]; then
    if [ ! -f "$WOWTYPE_SRC/flake.nix" ]; then
        error "WOWTYPE_SRC=$WOWTYPE_SRC 不是 wowtype 源码根目录（缺少 flake.nix）"
    fi
    info "使用本地 wowtype 源码覆盖 flake 输入: $WOWTYPE_SRC"
    NIX+=(--override-input wowtype "path:$WOWTYPE_SRC")
fi

# 3) NIXFILES_QUIET_HINTS=true：不再打印本脚本末尾的完成提示（命令速查表）。
#    setup-disk_cn.sh 会设置它 —— 那个入口自己打印适用于 Live ISO 的收尾步骤
#    （nixos-install + 重启），两份清单会互相矛盾。
#    用带默认值的写法，变量未设置时保持安静。

# 未完成标记：生成主机配置前写入 hosts/<host>/，本脚本正常收尾时删除。
# 带着它的主机说明上一次运行在生成中途被打断，下次运行会重新逐项询问并
# 重新生成，而不是把残留文件当成已装好的配置（见下面的 HOST_EXISTS /
# PREBUILT_HOST 判定）。
INSTALL_MARKER_NAME=".install-incomplete"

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
    # hosts/<host>/.install-incomplete 是本脚本的本地记账文件，不属于 flake：
    # `git add hosts/<host>` 会把它连配置一起加入索引，从而混进每台新主机的提交。
    git rm --cached --ignore-unmatch -q -- "hosts/$HOSTNAME/$INSTALL_MARKER_NAME" 2>/dev/null || true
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
    echo "  --reconfigure       无视已存在的 hosts/<主机名>/ 配置：重新逐项询问并重新生成"
    echo "                        （旧目录先备份，不会直接丢掉）"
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
    echo "  -R, --cache-region  指定二进制缓存源档位: cn/global（默认 cn）"
    echo "                        global = 海外/公司外网只留官方源 cache.nixos.org"
    echo "  -L, --locale        指定目标系统语言: en_US/zh_CN（默认 en_US）"
    echo "                        zh_CN = 中文 locale + 中文字体 + fcitx5 输入法"
    echo "                        只影响装出来的系统，不改变本脚本自身的提示语言"
    echo "  -Z, --timezone      指定目标系统时区，如 Asia/Shanghai（默认取当前环境时区）"
    echo "                        可用 timedatectl list-timezones 查看合法取值"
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
# --reconfigure：无视已存在的主机配置，重新逐项询问并重新生成。旧目录与 -f
# 一样先备份；与 -f 的区别是它还会重新打开「预置主机」跳过的那几个提示。
RECONFIGURE="false"
GIT_USERNAME=""
GIT_EMAIL=""
HOST_TYPE_NAME=""
WINDOW_MANAGER=""
DESKTOP_SHELL=""
POLKIT_AGENT=""
NON_INTERACTIVE="false"
# 二进制缓存源档位: cn（默认，中科大 + 清华 + 官方）/ global（只留官方）
# 只影响新生成的主机配置，见 host-config_cn.sh 的注入逻辑与
# modules/system/default.nix 的 nixfiles.cache.region option
CACHE_REGION="cn"
# 目标系统语言 / 时区。空 = 尚未决定：交互路径会问，-y 走下面的默认值
# （en_US；时区取当前环境，Live ISO 上通常是 UTC）。
# 只影响生成的主机配置，见 modules/system/default.nix 的
# nixfiles.locale / time.timeZone。
LOCALE=""
TIMEZONE=""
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
        --reconfigure)
            RECONFIGURE="true"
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
        -R|--cache-region)
            [ -n "${2:-}" ] || error "选项 $1 缺少档位参数（cn/global）"
            case "$2" in
                cn|global) CACHE_REGION="$2" ;;
                *) error "无效的缓存源档位: $2（可选 cn / global）" ;;
            esac
            shift 2
            ;;
        -L|--locale)
            [ -n "${2:-}" ] || error "选项 $1 缺少语言参数（en_US/zh_CN）"
            case "$2" in
                en_US|zh_CN) LOCALE="$2" ;;
                *) error "无效的系统语言: $2（可选 en_US / zh_CN）" ;;
            esac
            shift 2
            ;;
        -Z|--timezone)
            [ -n "${2:-}" ] || error "选项 $1 缺少时区参数（如 Asia/Shanghai）"
            TIMEZONE="$2"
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
# 脚本内所有路径（flake.nix、hosts/、home/、modules/）都以仓库根目录为基准；
# 若在其他目录执行（例如 sudo /path/to/scripts/install_cn.sh），
# 会把主机配置写到错误位置，并在插入主机条目时失败，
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

# 共享的主机配置生成实现 —— 模板集中在 scripts/lib/host-config_cn.sh，
# 由中英两个入口共用同一份，避免各自维护 configuration.nix 模板造成漂移。
HOST_CONFIG_LIB="$SCRIPT_DIR/lib/host-config_cn.sh"
[ -f "$HOST_CONFIG_LIB" ] || error "缺少共享库: $HOST_CONFIG_LIB"
# shellcheck source=lib/host-config_cn.sh
source "$HOST_CONFIG_LIB"

# 非交互模式：缺失的必需参数直接报错，绝不进入阻塞式输入
if [ "$NON_INTERACTIVE" = "true" ]; then
    [ -n "$USERNAME" ] || error "非交互模式必须通过 -U/--username 指定用户名"
    [ -n "$HOSTNAME" ] || error "非交互模式必须通过 -H/--hostname 指定主机名"
    [ -n "$FLAKE_NAME" ] || FLAKE_NAME="$HOSTNAME"
    [ -n "$GIT_USERNAME" ] || GIT_USERNAME="$USERNAME"
    [ -n "$GIT_EMAIL" ] || GIT_EMAIL="$USERNAME@example.com"
    # 预置主机（如 demo）的 desktop.windowManager/shell 已在仓库里写好；
    # -y 模式下 SKIP_CONFIG_GEN=true，HOST_TYPE_NAME/WM/SHELL/POLKIT 不会被用到，
    # 因此无需强制通过 CLI 传入；用户显式传了 -T/-W/-S 时，这些值仍会被采用
    # （-f 覆盖场景）。
    # --reconfigure 与「上次未装完」都会重新生成配置，因此和全新主机一样
    # 需要完整的桌面参数。
    if [ -d "hosts/$HOSTNAME" ] && [ "$FORCE_OVERWRITE" != "true" ] \
        && [ "$RECONFIGURE" != "true" ] \
        && [ ! -f "hosts/$HOSTNAME/$INSTALL_MARKER_NAME" ]; then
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

# Linux 用户名规则（已放宽，允许大写）: 字母/数字/下划线/连字符，首字符必须是字母或下划线
# NixOS 26.05 用 Perl 脚本 update-users-groups.pl 直接写 /etc/passwd，
# 不走 useradd / adduser 二进制里的 USER_REGEX 限制，因此大写用户名同样可用
if ! [[ "$USERNAME" =~ ^[A-Za-z_][A-Za-z0-9_-]*$ ]]; then
    error "用户名 '$USERNAME' 只能包含字母、数字、下划线和连字符，且首字符必须是字母或下划线"
fi

if [ -z "$HOSTNAME" ]; then
    read -p "主机名：" -e HOSTNAME
    if [ -z "$HOSTNAME" ]; then
        error "主机名不能为空"
    fi
fi

# 主机名校验（放宽 RFC 952，允许大写字母: 内核与 hostnamectl 都接受大写 hostname）
if ! [[ "$HOSTNAME" =~ ^[A-Za-z0-9-]+$ ]]; then
    error "主机名 '$HOSTNAME' 只能包含字母、数字和连字符"
fi

# 判断是新建主机还是更新现有主机
# - 新建: hosts/$HOSTNAME/configuration.nix 不存在 → 密码必须设置（空密码 = 无法登录）
# - 更新: 文件已存在（用户在已有系统上执行 install_cn.sh 做配置升级）→ 密码可选；
#         nixos-rebuild 不会覆盖 /etc/shadow 中已存在的密码字段
# - 预置: 文件已存在且含非空的 password = "..." → 沿用预置密码，跳过交互
# - 未完成: 文件已存在但 hosts/$HOSTNAME/.install-incomplete 还在 —— 上一次
#   运行在生成中途被打断。这种配置可能缺 password 行 / 缺 desktop 块 /
#   缺结尾大括号 / 缺 home/hosts/<host>.nix，绝不能当成「已装好」。
HOST_EXISTS=0
INSTALL_INCOMPLETE="false"
if [ -f "hosts/$HOSTNAME/configuration.nix" ]; then
    HOST_EXISTS=1
    if [ -f "hosts/$HOSTNAME/$INSTALL_MARKER_NAME" ]; then
        INSTALL_INCOMPLETE="true"
        warn "主机 $HOSTNAME 的配置是上次未装完留下的 —— 将重新生成（旧文件先备份）"
    elif [ "$RECONFIGURE" = "true" ]; then
        info "重新配置主机 $HOSTNAME（--reconfigure）：旧配置先备份，所有选项重新询问"
    else
        info "检测到已有主机配置 —— 更新模式，用户密码字段可跳过"
    fi
else
    info "新建主机配置"
fi

# --reconfigure 与「上次未装完」都意味着「重新生成这台主机的配置」。从这里
# 往下一律按新主机处理：密码必须设置，预置主机的跳过逻辑不适用 —— 否则
# 重新生成出来的配置会是 password = null，随后被硬校验拦下。
if [ "$RECONFIGURE" = "true" ] || [ "$INSTALL_INCOMPLETE" = "true" ]; then
    HOST_EXISTS=0
fi

# 预置主机标记：仓库已有 hosts/$HOSTNAME 且未指定 -f 强制覆盖
# 这类主机（如 demo）仓库里已写好 desktop.windowManager/shell/password，
# 跳过 HOST_TYPE/WINDOW_MANAGER/DESKTOP_SHELL/POLKIT 的交互提示
PREBUILT_HOST="false"
if [ "$HOST_EXISTS" -eq 1 ] && [ "$FORCE_OVERWRITE" != "true" ]; then
    PREBUILT_HOST="true"
fi

# 检测目标主机 configuration.nix 是否带预置密码（非 null、非空）
# 契约：找到 → 输出密码并返回 0；未找到（文件不存在 / 无 password 行 /
#       password = null）→ 不输出并返回 1。调用方只能依赖返回码，绝不能把
#       「空输出」当成「有预置密码」：否则新建主机会被误判为预置主机，
#       跳过必填密码，最终写出 password = null。
detect_preset_password() {
    local cfg="hosts/$HOSTNAME/configuration.nix"
    [ -f "$cfg" ] || return 1
    local line
    line=$(grep -E '^[[:space:]]*password[[:space:]]*=' "$cfg" | head -1) || true
    [ -n "$line" ] || return 1
    local pwd
    pwd=$(printf '%s\n' "$line" | sed -n 's/.*password[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p')
    [ -n "$pwd" ] || return 1
    printf '%s\n' "$pwd"
}

# 初始登录密码
# 优先级：命令行 -Q > 预置密码（hosts/$HOSTNAME/configuration.nix）> 交互提示
# - 新建主机: 密码为空 → error（install_cn.sh 负责生成配置并交给 nixos-install
#   写入 shadow，空密码会导致 SDDM/tty 全部无法登录）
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

# Flake 配置名校验: 作为 nixosConfigurations 的子键，首字符只能是字母或数字，
# 后续字符只能是字母/数字/下划线/连字符（允许大写，nix 属性名完全支持大写）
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

# 记录调用方显式传入的值（在预置分支填默认值之前）。只有在这里留下痕迹的
# 值才允许进入 patch_desktop_options：拿回退默认值去改已有文件，会让「没传
# 任何桌面参数的重跑」把预置主机静默改成 niri/noctalia/kde。
WINDOW_MANAGER_REQUESTED="$WINDOW_MANAGER"
DESKTOP_SHELL_REQUESTED="$DESKTOP_SHELL"
POLKIT_AGENT_REQUESTED="$POLKIT_AGENT"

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

# =============================================
# 目标系统语言 / 时区
#
# 作用域：只影响**装出来的系统**。本脚本自身始终用中文提示（install.sh 始终
# 英文），两者互不影响 —— 所以选项叫"目标系统语言"，脚本自身的提示语言不变。
#
# 优先级：命令行 -L/-Z > 交互提示 > 已有配置里的值 > 默认值
#   已有语言 = hosts/$HOSTNAME/configuration.nix 里已经写着的那一个，
#              因此重跑时不带 -L 也不会把中文机器翻回英文（-f 重写正是这个场景）
#   已有时区 = 同一条规则作用于 time.timeZone，重跑不带 -Z 不会把机器
#              挪回部署环境的时区
#   默认语言 = en_US（全新安装不选就是英文）
#   默认时区 = 当前环境的时区（Live ISO 上通常是 UTC）
#
# 预置主机（配置已存在且没加 -f）：文件不会被重写，问了也落不了地，
# 因此不提问、沿用文件里已有的值（没有则用默认值），稍后由 warn 打出该手加的那一行。
# =============================================
# 记录调用方真正要求的值（在填默认值之前）。下面的 warn 只对"显式要求过"的
# 值提示 —— 对没要求过的人唠叨「请加 nixfiles.locale = "en_US";」纯属噪音。
LOCALE_REQUESTED="$LOCALE"
TIMEZONE_REQUESTED="$TIMEZONE"

# 本机 configuration.nix 里已经写着的语言（如果有）。下面所有回落都用它，
# 而不是硬编码 en_US：-f 会重写该文件，重跑时不带 -L 不能把中文机器变成
# 英文。新建主机没有这个文件，探测为空是正常情况 —— 函数此时返回 1，
# `|| true` 让 `set -e` 不因此中断。
LOCALE_EXISTING="$(host_config_detect_locale "hosts/$HOSTNAME/configuration.nix" || true)"
# 时区同理：显式 -Z > 文件里已有的值 > 当前环境时区 > UTC。
# 否则 -f 重写会把原本 Asia/Shanghai 的机器重置成 Live ISO 的 UTC。
TIMEZONE_EXISTING="$(host_config_detect_timezone "hosts/$HOSTNAME/configuration.nix" || true)"

if [ "$PREBUILT_HOST" = "true" ] && [ -z "$LOCALE" ] && [ -z "$TIMEZONE" ]; then
    # 不写回文件，只用于下面的摘录展示：让它反映真实值。
    LOCALE="${LOCALE_EXISTING:-en_US}"
    TIMEZONE="${TIMEZONE_EXISTING:-$(host_config_detect_env_timezone)}"
    # 预置主机不重写配置，探测到的非法时区不能中断安装：回落 UTC。
    host_config_valid_timezone "$TIMEZONE" || TIMEZONE="UTC"
    info "检测到预置主机：配置文件不会被重写，因此不询问目标语言 / 时区"
else
    if [ -z "$LOCALE" ]; then
        if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
            LOCALE="${LOCALE_EXISTING:-en_US}"
            if [ -n "$LOCALE_EXISTING" ]; then
                info "未指定目标系统语言，沿用配置里已有的值: $LOCALE"
            else
                info "未指定目标系统语言，使用默认值: en_US"
            fi
        else
            echo
            info "选择目标系统语言（不改变本脚本自身的提示语言）:"
            if [ "$LOCALE_EXISTING" = "zh_CN" ]; then
                echo "  1) English (en_US)"
                echo "  2) 简体中文 (zh_CN：中文 locale + 中文字体 + fcitx5 输入法)（当前值）"
            else
                echo "  1) English (en_US，默认)"
                echo "  2) 简体中文 (zh_CN：中文 locale + 中文字体 + fcitx5 输入法)"
            fi
            read -p "请输入选择 (1/2，默认 ${LOCALE_EXISTING:-en_US}): " -e LOCALE_CHOICE
            case "$LOCALE_CHOICE" in
                2|zh_CN) LOCALE="zh_CN" ;;
                1|en_US) LOCALE="en_US" ;;
                # 空输入 / 无法识别的输入 → 保留配置里已有的值
                *) LOCALE="${LOCALE_EXISTING:-en_US}" ;;
            esac
        fi
    fi

    if [ -z "$TIMEZONE" ]; then
        if [ "$NON_INTERACTIVE" = "true" ] || [ ! -t 0 ]; then
            if [ -n "$TIMEZONE_EXISTING" ]; then
                TIMEZONE="$TIMEZONE_EXISTING"
                info "未指定时区，沿用配置里已有的值: $TIMEZONE"
            else
                TIMEZONE="$(host_config_detect_env_timezone)"
                info "未指定时区，使用当前环境时区: $TIMEZONE"
            fi
        else
            TIMEZONE="$(host_config_prompt_timezone "$TIMEZONE_EXISTING")"
        fi
    fi
fi

case "$LOCALE" in
    en_US|zh_CN) ;;
    *) error "无效的系统语言: $LOCALE（可选 en_US / zh_CN）" ;;
esac

# 在这里校验，而不是等 nixos-rebuild：拼错时区（如 Asia/Shangai）装完才会
# 表现为 /etc/localtime 指向不存在的文件。
if ! host_config_valid_timezone "$TIMEZONE"; then
    error "无效的时区: $TIMEZONE（可用 timedatectl list-timezones 查看合法取值）"
fi

echo
info "配置摘要:"
echo "------------------------------------------"
echo "用户名：        $USERNAME"
echo "主机名：        $HOSTNAME"
echo "初始密码：      $([ -n "$INITIAL_PASSWORD" ] && echo "已设置" || echo "未设置（空密码）")"
echo "重新配置：      $([ "$RECONFIGURE" = "true" ] && echo "是（--reconfigure：旧配置已备份，重新生成）" || echo "否")"
if [ "$INSTALL_INCOMPLETE" = "true" ]; then
    echo "未完成主机：    是（上次安装未完成，本次重新生成）"
fi
echo "Flake 名称:      $FLAKE_NAME"
echo "主机类型：      $HOST_TYPE_NAME"
echo "窗口管理器：    ${WINDOW_MANAGER:-无}"
echo "桌面 Shell:      ${DESKTOP_SHELL:-无}"
echo "polkit 代理:     ${POLKIT_AGENT:-无}"
echo "目标语言：      $LOCALE"
echo "目标时区：      $TIMEZONE"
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

# 密码需额外转义双引号与反斜杠：该值在 Nix 字符串字面量里由双引号包裹
_escape_nix_string() {
    local s=$1
    s=${s//\\/\\\\}   # \ → \\
    s=${s//\"/\\\"}   # " → \"
    printf '%s' "$s"
}
INITIAL_PASSWORD_ESC=$(_escape_nix_string "$INITIAL_PASSWORD")
unset -f _escape_nix _escape_nix_string

# =============================================
# Patch 预置主机的 desktop 配置
# 场景：仓库已有 hosts/$HOSTNAME/configuration.nix（如 demo），而用户显式通过
# CLI 传了 -W/-S/-P 想改桌面组合。
# 不能全量重写（会丢失 demo 的 devTools/wallpaperColor=false / docker=false
# 等精简配置），只 patch windowManager / shell / polkitAgent 这几个字段。
# 「显式传了」只认 *_REQUESTED 快照（在预置分支填默认值之前抓取）：直接用
# WINDOW_MANAGER/DESKTOP_SHELL/POLKIT_AGENT 判断，会让每次预置主机重跑都用
# niri/noctalia/kde 改写文件。
#
# 兼容两种 Nix 写法:
#   格式 A（demo 用）: desktop.windowManager = "niri";   ← 行级 . 访问
#   格式 B（install_cn.sh 生成）: desktop = { windowManager = "..."; shell = "..."; };  ← 块级
#
# 安全保障: windowManager 仅 hyprland/niri，shell 仅 dms/noctalia，
# polkitAgent 仅 kde/hyprland，这些值都不含 sed 特殊字符（/ & 换行）。
# =============================================
patch_desktop_options() {
    local cfg="hosts/$HOSTNAME/configuration.nix"
    [ ! -f "$cfg" ] && return 0

    local patched=""

    # --- windowManager ---
    if [ -n "$WINDOW_MANAGER_REQUESTED" ]; then
        # 格式 A: desktop.windowManager = "niri";  → 全局替换字面量
        sed -i "s/desktop\.windowManager = \"[^\"]*\"/desktop.windowManager = \"$WINDOW_MANAGER_REQUESTED\"/" "$cfg"
        # 格式 B: desktop = { ... windowManager = "niri"; ... };  → 块内替换
        sed -i "/desktop = {/,/};/s/windowManager = \"[^\"]*\"/windowManager = \"$WINDOW_MANAGER_REQUESTED\"/" "$cfg"
        patched="windowManager=$WINDOW_MANAGER_REQUESTED"
    fi

    # --- shell ---
    if [ -n "$DESKTOP_SHELL_REQUESTED" ]; then
        sed -i "s/desktop\.shell = \"[^\"]*\"/desktop.shell = \"$DESKTOP_SHELL_REQUESTED\"/" "$cfg"
        sed -i "/desktop = {/,/};/s/shell = \"[^\"]*\"/shell = \"$DESKTOP_SHELL_REQUESTED\"/" "$cfg"
        if [ -n "$patched" ]; then
            patched="$patched, shell=$DESKTOP_SHELL_REQUESTED"
        else
            patched="shell=$DESKTOP_SHELL_REQUESTED"
        fi
    fi

    # --- polkitAgent ---
    if [ -n "$POLKIT_AGENT_REQUESTED" ]; then
        sed -i "s/desktop\.polkitAgent = \"[^\"]*\"/desktop.polkitAgent = \"$POLKIT_AGENT_REQUESTED\"/" "$cfg"
        sed -i "/desktop = {/,/};/s/polkitAgent = \"[^\"]*\"/polkitAgent = \"$POLKIT_AGENT_REQUESTED\"/" "$cfg"
        if [ -n "$patched" ]; then
            patched="$patched, polkitAgent=$POLKIT_AGENT_REQUESTED"
        else
            patched="polkitAgent=$POLKIT_AGENT_REQUESTED"
        fi
    fi

    if [ -n "$patched" ]; then
        info "已 patch hosts/$HOSTNAME/configuration.nix 桌面配置: $patched"
    fi
}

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
# 创建主机配置目录
# 关键语义:
#   默认行为：主机目录已存在 → 保留现有配置（例如仓库预装的 demo 精简版）
#   只有显式传 -f/--force 才会覆盖重写
#   -y 非交互模式下也遵循这个默认（安全优先）
#   --reconfigure 一律备份后重写，并且重新开放所有提问
#   上次未装完（标记仍在）同样备份后重新生成：那份文件可能缺 password 行、
#   缺 desktop 块或缺结尾大括号，「保留现有」只会把坏配置留下
# =============================================
SKIP_CONFIG_GEN="false"
if [ -d "hosts/$HOSTNAME" ]; then
    if [ "$RECONFIGURE" = "true" ]; then
        warn "主机 $HOSTNAME 已存在（--reconfigure），将重新生成"
        info "备份现有配置..."
        mv "hosts/$HOSTNAME" "hosts/${HOSTNAME}_backup_$(date +%Y%m%d_%H%M%S)"
    elif [ "$FORCE_OVERWRITE" = "true" ]; then
        warn "主机 $HOSTNAME 已存在（--force），将覆盖重写"
        info "备份现有配置..."
        mv "hosts/$HOSTNAME" "hosts/${HOSTNAME}_backup_$(date +%Y%m%d_%H%M%S)"
    elif [ "$INSTALL_INCOMPLETE" = "true" ]; then
        # 半成品配置不能「保留」：备份后从头生成。
        warn "主机 $HOSTNAME：上次安装未完成，将重新生成"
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
    # 在写模板之前落盘：生成过程中被 Ctrl-C / 崩溃时会留下痕迹，下次运行
    # 才知道 hosts/$HOSTNAME 可能是半成品，从而重新询问并重新生成，而不是
    # 静默复用。本脚本收尾时删除（setup-disk_cn.sh 安装成功后再删一次兜底）。
    : > "hosts/$HOSTNAME/$INSTALL_MARKER_NAME"
else
    info "跳过配置生成（使用现有 hosts/$HOSTNAME/）"
fi

# 已有配置不会被重写（SKIP_CONFIG_GEN=true）→ 本次指定的密码没有落点，必须显式拒绝。
# 静默丢弃的后果是 shadow 里没有密码，装完账号被锁成 "!"（无法登录），
# 且安装阶段毫无提示。
# 唯一放行条件：配置中的预置密码与本次密码一致（demo 等预置主机）。
# 这里选择报错而不是替用户写进已有配置：本脚本的契约是「绝不修改已跟踪文件」，
# 且配置有行级/块级两种写法，sed 插入容易静默错位。
if [ "$SKIP_CONFIG_GEN" = "true" ]; then
    EXISTING_PASSWORD="$(detect_preset_password || true)"
    if [ -n "$INITIAL_PASSWORD" ] && [ "$INITIAL_PASSWORD" != "$EXISTING_PASSWORD" ]; then
        error "主机 $HOSTNAME 的配置已存在且未被重写，本次指定的密码无法写入 hosts/$HOSTNAME/configuration.nix；请用 -f/--force 重写配置，或直接编辑该文件，或安装完成后再执行 passwd"
    fi
fi

# 同理：--cache-region 只有一个落点（新生成的 configuration.nix）。
# 主机配置已存在且未加 -f 时不改文件（本脚本契约：绝不修改已跟踪文件），
# 但必须给出可照抄的一行，否则用户会以为档位已经生效。
if [ "$SKIP_CONFIG_GEN" = "true" ] && [ "$CACHE_REGION" = "global" ]; then
    warn "主机 $HOSTNAME 的配置已存在且未被重写，--cache-region=global 未写入"
    warn "  如需海外档，请手动在 hosts/$HOSTNAME/configuration.nix 里加一行："
    warn "    nixfiles.cache.region = \"global\";"
fi

# 同理：--locale / --timezone 的唯一落点也是新生成的 configuration.nix。
# 按选项名（而不是按值）判断——现有文件为准，只在整行缺失时才提示。
if [ "$SKIP_CONFIG_GEN" = "true" ]; then
    if [ -n "$LOCALE_REQUESTED" ] \
        && ! grep -qE '^[[:space:]]*nixfiles\.locale[[:space:]]*=' "hosts/$HOSTNAME/configuration.nix"; then
        warn "主机 $HOSTNAME 的配置已存在且未被重写，--locale=$LOCALE_REQUESTED 未写入"
        warn "  该主机现在跟随模块默认值（en_US）；如需 $LOCALE_REQUESTED，请手动加一行："
        warn "    nixfiles.locale = \"$LOCALE_REQUESTED\";"
    fi
    if [ -n "$TIMEZONE_REQUESTED" ] \
        && ! grep -qE '^[[:space:]]*time\.timeZone[[:space:]]*=' "hosts/$HOSTNAME/configuration.nix"; then
        warn "主机 $HOSTNAME 的配置已存在且未被重写，--timezone=$TIMEZONE_REQUESTED 未写入"
        warn "  不写这一行会回落 UTC；如需 $TIMEZONE_REQUESTED，请手动加一行："
        warn "    time.timeZone = \"$TIMEZONE_REQUESTED\";"
    fi
fi

# 预置主机 + 用户显式传了桌面参数 → patch 现有 configuration.nix 中的 desktop 字段
# 不能全量重写（会丢失 demo 的 devTools/wallpaperColor=false / docker=false 等精简配置）
# 只认 *_REQUESTED 快照（显式 -W/-S/-P）：预置分支总会把普通变量填满，用它们
# 判断会让每次没传桌面参数的重跑都去改写文件。
if [ "$SKIP_CONFIG_GEN" = "true" ] && [ "$PREBUILT_HOST" = "true" ]; then
    NEED_PATCH="false"
    [ -n "$WINDOW_MANAGER_REQUESTED" ] && NEED_PATCH="true"
    [ -n "$DESKTOP_SHELL_REQUESTED" ] && NEED_PATCH="true"
    [ -n "$POLKIT_AGENT_REQUESTED" ] && NEED_PATCH="true"
    if [ "$NEED_PATCH" = "true" ]; then
        patch_desktop_options
    fi
fi

# =============================================
# 生成主机 configuration.nix
# =============================================
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
host_config_write_files
# 硬校验：刚生成的配置必须带非空密码。缺了它 nixos-install 会把账号锁成 "!"，
# 表现为「装完登录不了」，而安装阶段完全无声 —— 必须在这里拦住。
grep -qE '^[[:space:]]*password[[:space:]]*=[[:space:]]*"[^"]+"' "hosts/$HOSTNAME/configuration.nix" \
    || error "生成的 hosts/$HOSTNAME/configuration.nix 没有有效密码，已中止（否则装完无法登录）"
fi  # SKIP_CONFIG_GEN — 跳过 configuration.nix + home 配置生成

# =============================================
# Git 索引 — 只 add 新生成的主机文件
# 硬件配置由用户自行生成后决定是否入库（每台机器私有）
# flake.nix 已自动发现主机（builtins.readDir），无需 install_cn.sh 修改
# =============================================
if [ "$SKIP_CONFIG_GEN" != "true" ]; then
    host_config_git_track
fi

# =============================================
# 生成硬件配置
# =============================================
echo
host_config_generate_hardware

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
#    setup-disk_cn.sh 在刚 clone 完仓库时就调用本脚本，此时 nix 从未拉取过这些输入；
#    国内访问 github 不通时会卡在 TCP 重试上，表现就是「一直不动」。
#    → timeout 给等待设上限，超时按「跳过」处理，绝不让装机死在这里。
# 2. flake.nix 里有 nixConfig（现只剩 experimental-features）。以非 trusted user
#    求值时，nix 会在 stdin 上问 “do you want to allow configuration setting
#    'experimental-features' …”。
#    若 stdin 是 setup-disk_cn.sh 继承下来的管道/TTY 且一直开着，就永远等不到回答。
#    → </dev/null 让任何交互拿到 EOF 直接走默认值；
#      --option accept-flake-config true 更进一步，直接不触发这个确认。
# 3. 原来把 stderr 也一起塞进 $( … ) 是致命的：nix 的下载进度、警告、那句确认
#    全走 stderr，被捕获后既看不见也无法回答，故障表现成「连输出都没有」。
#    → 现在只捕获 stdout（drvPath），stderr 直通终端，进度和错误实时可见。
EVAL_TIMEOUT="${EVAL_TIMEOUT:-120}"

validate_host_config() {
    if [ ! -f "$HOST_HW" ]; then
        info "跳过 eval 验证：$HOST_HW 不存在"
        info "  缺少文件系统 / 引导配置时 eval 必然失败，"
        info "  与本次生成的配置无关。"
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
        warn "   最常见原因：首次求值要从 github 拉 nixpkgs /"
        warn "   home-manager 的 flake 输入，网络不通时会一直卡住"
        warn "   （本仓库文档也记录过 github 在国内不可达）。"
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

# 主机级体检：只构建「属性名以 <主机名>- 开头」的 checks。
#
# 为什么不再用 nix flake check：
#   它会对所有 nixosConfigurations 求值，并把 checks.<system>.* 全部走一遍 ——
#   每台主机各付一次求值 + 一次校验。装机闸门只需要回答「我这台的配置还过不过」，
#   所以范围收窄到本机；全仓库检查保留为手动命令（见末尾提示）。
#
# 为什么先列属性名而不是直接拼 <host>-niri-config：
#   check 名由 lib/checks 按 desktop.windowManager 分派，server 类主机一个都不产出，
#   脚本不能把组合写死。属性名用纯求值的 attrNames 投影拿到，不触发构建。
#
# 失败策略：本函数不能让安装中断（set -e）—— 每个 nix 调用都用 `|| rc=$?` 捕获；
#   「没有任何匹配 check」给出明确提示，而不是静默当成通过。
#   体检是装机的辅助闸门，不是装机的必要条件：列名失败或某个 check 失败只 warn，
#   由调用点的 `|| true` 兜住，绝不让 nixos-install 因此停下。
#
# 代价：构建本机 check 会把该主机的 niri / Hyprland 闭包拉进 Live ISO（原先
#   --no-build 就是为避开这点），所以仍然放在可选分支里，由用户决定。
validate_host_checks() {
    local to=()
    if command -v timeout >/dev/null 2>&1; then
        to=(timeout -k 5 "$EVAL_TIMEOUT")
    else
        warn "未找到 timeout 命令，本次求值不设时间上限（可 Ctrl-C 中断）"
    fi

    info "列出 checks.x86_64-linux 的属性名（纯求值，不构建）..."
    local names rc=0
    names=$("${to[@]}" "${NIX[@]}" eval --json --no-write-lock-file \
        --option accept-flake-config true \
        ".#checks.x86_64-linux" --apply builtins.attrNames \
        </dev/null) || rc=$?
    if [ "$rc" -ne 0 ]; then
        warn "❌ 无法列出 checks（退出码 $rc）—— 已跳过，继续安装（不阻断）"
        warn "   手动重跑：nix eval --json .#checks.x86_64-linux --apply builtins.attrNames"
        return 1
    fi

    # 属性名形如 <主机名>-niri-config / <主机名>-hyprland-config / cache-sources-sync。
    # 只保留本机的那些 —— cache-sources-sync 与主机无关，不属于装机闸门。
    local matched=() name
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        case "$name" in
            "$FLAKE_NAME"-*) matched+=("$name") ;;
        esac
    done < <(printf '%s' "$names" | grep -oE '"[^"]*"' | tr -d '"')

    if [ "${#matched[@]}" -eq 0 ]; then
        warn "主机 $FLAKE_NAME 没有对应的 check，本次跳过主机级校验"
        warn "  这不是通过也不是失败：server 类主机本来就不产出桌面配置校验。"
        warn "  需要全仓库覆盖时手动跑：nix flake check --no-build"
        return 0
    fi

    info "只校验主机 $FLAKE_NAME 的 ${#matched[@]} 个 check：${matched[*]}"
    local failed=0 name
    for name in "${matched[@]}"; do
        if "${NIX[@]}" build --no-link \
            --option accept-flake-config true \
            ".#checks.x86_64-linux.$name" </dev/null; then
            info "✅ check 通过: $name"
        else
            warn "❌ check 失败: $name（错误原文见上方 nix 输出，不影响本次安装）"
            failed=$((failed + 1))
        fi
    done
    [ "$failed" -eq 0 ]
}

if confirm "是否额外做一次主机级体检（只校验 $FLAKE_NAME 这一台，较慢）？"; then
    validate_host_checks || true
fi

# 主机配置已完成（生成或有意保留）→ 删除未完成标记，下次运行按「更新模式」
# 对待。必须放在下面的提示块之外：setup-disk_cn.sh 会关掉那个提示块。
if [ -f "hosts/$HOSTNAME/$INSTALL_MARKER_NAME" ]; then
    rm -f "hosts/$HOSTNAME/$INSTALL_MARKER_NAME"
    info "已删除 $INSTALL_MARKER_NAME —— hosts/$HOSTNAME/ 已完整"
fi

# 由 setup-disk_cn.sh 调用时跳过（那个入口自己打印收尾步骤）；直接运行
# install_cn.sh 时整块照旧打印。
if [ "${NIXFILES_QUIET_HINTS:-false}" != "true" ]; then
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
echo "  ./scripts/update_cn.sh"
echo ""
echo "🔧 验证命令:"
echo "------------------------------------------"
echo "# 检查配置语法（只求值，不构建 checks）:"
echo "  nix flake check --no-build"
echo ""
echo "# ↑ 全仓库检查：会求值每一台主机。改过共享模块"
echo "#   （hosts/common/、modules/）或发版前手动跑一次；主机多时明显变慢，"
echo "#   装机流程里不做全量。"
echo ""
echo "# 只校验本机的 checks（装机时可选做的那一步，按 <主机名>- 前缀挑）:"
echo "  nix eval --json .#checks.x86_64-linux --apply builtins.attrNames"
echo "  nix build --no-link .#checks.x86_64-linux.<主机名>-niri-config"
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
fi  # NIXFILES_QUIET_HINTS
