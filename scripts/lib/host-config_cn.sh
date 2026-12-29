#!/usr/bin/env bash
# 共享库：主机配置生成（configuration.nix + home/hosts/<host>.nix + hardware-configuration.nix）
#
# 为什么抽出来：
#   install_cn.sh 里「写宿主机配置」与「生成 hardware-configuration.nix」是两段
#   纯模板 / 纯命令逻辑，与参数解析、GPU 检测、密码交互无关；抽成函数后
#   模板只有一份，中英两个脚本的改动不必再各改一遍。
#   host_config_generate_hardware 支持显式指定目标根（--root），便于在已挂载
#   的目标根（scripts/setup-disk_cn.sh 的流程）上生成硬件配置。
#
# 约定（本文件只定义函数，不执行任何动作）：
#   调用方必须先定义 info / warn / confirm / git_track，
#   并预先设置与 install_cn.sh 同名的变量：
#     HOSTNAME USERNAME_ESC INITIAL_PASSWORD INITIAL_PASSWORD_ESC
#     HOST_TYPE_NAME WINDOW_MANAGER DESKTOP_SHELL POLKIT_AGENT
#     POWER_MANAGEMENT GPU_TYPE GPU_IMPORTS GPU_KERNEL_PARAMS
#     GIT_USERNAME_ESC GIT_EMAIL_ESC CACHE_REGION LOCALE TIMEZONE
#   变量名保持与 install_cn.sh 一致，避免出现第二套命名。
#   CACHE_REGION 只在 "global" 时产生动作（写入 nixfiles.cache.region 一行），
#   取值 "cn" 或未设置都等同于默认档，不写任何内容。
#   LOCALE / TIMEZONE 无条件写入（nixfiles.locale / time.timeZone），
#   LOCALE 还决定生成配置里 desktop.enableInputMethod 的取值。
#   未设置时的默认值：en_US / UTC。

# ------------------------------------------------------------
# 写入 hosts/<host>/configuration.nix 与 home/hosts/<host>.nix
# 仅在调用方判定需要生成新配置时调用（SKIP_CONFIG_GEN != true）
# ------------------------------------------------------------
host_config_write_files() {
info "生成主机 configuration.nix..."
cat > "hosts/$HOSTNAME/configuration.nix" << EOF
{ pkgs, ... }:

{
  imports = [
    ../common/default.nix
    # hardware-configuration.nix 由 nixos-generate-config 生成（install_cn.sh 自动尝试），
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

  # 用户声明（install_cn.sh 直接写入目标配置，不再 sed flake.nix）
  users.users.$USERNAME_ESC = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "video" "audio" ];
    # Docker 用户组按需加（启用 Docker daemon 时需要）:
    #   extraGroups = [ ... "docker" ];
    shell = pkgs.zsh;
EOF

# 密码行：仅在密码非空时写入
# 新建主机一定带密码（前面已强制校验）；更新主机可能跳过（沿用 shadow 中已有密码）
if [ -n "$INITIAL_PASSWORD" ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF
    # 初始密码 —— 仅 nixos-install 时写入 shadow；nixos-rebuild 不会覆盖已改密码
    # 首次登录后请运行 passwd 修改
    password = "$INITIAL_PASSWORD_ESC";
EOF
else
    # 更新主机跳过密码字段 —— 显式写 null 表示"不管理此选项"，
    # NixOS rebuild 不会清掉 shadow 中已有的密码字段
    echo '    # 密码字段跳过（更新模式） —— 使用 shadow 中已有密码' >> "hosts/$HOSTNAME/configuration.nix"
    echo '    password = null;' >> "hosts/$HOSTNAME/configuration.nix"
fi

cat >> "hosts/$HOSTNAME/configuration.nix" << EOF
  };

  # Home Manager 用户绑定（install_cn.sh 直接写入目标配置，不再依赖 flake.nix 占位符）
  home-manager.users.$USERNAME_ESC = import ../../home/hosts/$HOSTNAME.nix;
EOF

# 添加 GPU 内核参数
if [ -n "$GPU_KERNEL_PARAMS" ]; then
    echo "$GPU_KERNEL_PARAMS" >> "hosts/$HOSTNAME/configuration.nix"
fi

# 添加桌面配置选项（仅桌面/笔记本）
if [ "$HOST_TYPE_NAME" != "server" ]; then
    # 输入法跟随目标系统语言：zh_CN → true，en_US → false。
    # 显式写出（而不是留给 option 默认值），这样生成的配置自解释，
    # 也不会因为将来模块默认值变动而静默改行为。
    if [ "${LOCALE:-en_US}" = "zh_CN" ]; then ENABLE_INPUT_METHOD=true; else ENABLE_INPUT_METHOD=false; fi
    cat >> "hosts/$HOSTNAME/configuration.nix" << EOF

  # 桌面配置
  desktop = {
    windowManager = "$WINDOW_MANAGER";
    shell = "$DESKTOP_SHELL";
    enableInputMethod = $ENABLE_INPUT_METHOD;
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

# 二进制缓存源分档（--cache-region=global 时注入）
#
# 只在 global 档写这一行：cn 是 option 默认值，写出来只是噪音，且会让国内
# 主机的生成结果与历史配置产生无意义 diff。
#
# 注入的是 option 而不是 nix.settings.substituters 本身 —— 后者在
# modules/system/default.nix 里已有唯一的 mkForce 定义，主机侧再写一份会
# 同优先级拼接（listOf 的 merge 是 concatLists，不报错）产生重复源。
if [ "${CACHE_REGION:-cn}" = "global" ]; then
    cat >> "hosts/$HOSTNAME/configuration.nix" << 'EOF'

  # 二进制缓存源分档：海外 / 公司外网只留官方源，避免每个缺失路径都先向
  # 国内镜像付一次跨境往返（NAR 来自第一个返回 narinfo 的源）。
  # 装机时按实测延迟选定；回国或网络环境变化后改成 "cn"（或删掉本行）即可，
  # 取值只有 cn / global，见 modules/system/default.nix 的 option 说明。
  nixfiles.cache.region = "global";
EOF
fi

# ------------------------------------------------------------
# 目标系统语言与时区（--locale / --timezone 写入）
#
# 与上面 cache.region 不同：这两行无条件写，不判断"是否等于默认值"。
# 差别是有意的 —— "cn" 是仓库级的网络档位、有合理默认；而语言与时区是
# 这台机器自己的事实，模块只能猜。写出来配置才自解释（"这台机器为什么是
# 英文" 在缺行时无从回答）。
#
# 取值由安装脚本校验为枚举 / 合法时区名（字符集 [A-Za-z0-9_/+:-]），
# 因此放进 Nix 字符串字面量是安全的。
# ------------------------------------------------------------
cat >> "hosts/$HOSTNAME/configuration.nix" << EOF

  # 目标系统语言（install_cn.sh --locale 写入；选项默认值 en_US）。
  # 一个开关同时决定：i18n locale、是否装 CJK 字体、desktop.enableInputMethod
  # 的默认值、SDDM 登录页日期格式。
  nixfiles.locale = "${LOCALE:-en_US}";

  # 时区（install_cn.sh --timezone 写入；未提供时回落 UTC ——
  # 模块不再写死 Asia/Shanghai）。
  time.timeZone = "${TIMEZONE:-UTC}";
EOF

echo "}" >> "hosts/$HOSTNAME/configuration.nix"

# =============================================
# 创建用户 Home Manager 配置
# =============================================
info "创建用户 Home Manager 配置..."
mkdir -p "home/hosts"

# 主机用户配置已存在 → 提示将更新（随后覆盖写入）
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
    # 无条件导入用户级主题基础块（GTK/XDG 图标）
    echo "    ../common/theme-gtk.nix" >> "home/hosts/$HOSTNAME.nix"
    # WM 的 HM 配置不再按 $WINDOW_MANAGER 分支写出：
    # home/common/wm.nix 从 osConfig.desktop.windowManager 派生
    # niri+theme-niri 或 hyprland+theme-hyprland 的 import。
    # 因此「用哪个 WM」只剩一个事实来源 —— configuration.nix 里的 desktop option，
    # 不会出现「option 说 niri、HM 却 import 了 hyprland.nix」这类静默不一致。
    echo "    ../common/wm.nix" >> "home/hosts/$HOSTNAME.nix"
fi

echo "  ];" >> "home/hosts/$HOSTNAME.nix"

# Git 覆盖默认值（home/common/git.nix 使用 mkDefault）
# 不对 home/common/git.nix 做 sed 修改，改为在主机级文件里覆盖
cat >> "home/hosts/$HOSTNAME.nix" << GITEOF

  # Git 覆盖默认值
  programs.git.settings.user.name = "${GIT_USERNAME_ESC}";
  programs.git.settings.user.email = "${GIT_EMAIL_ESC}";
GITEOF

echo "}" >> "home/hosts/$HOSTNAME.nix"
}

# ------------------------------------------------------------
# 把新生成的主机文件加入 Git 索引
# flake 只读取已跟踪文件；文件未跟踪时，后续 nix eval 会直接报
# "Path ... is not tracked by Git"
# ------------------------------------------------------------
host_config_git_track() {
    git_track "hosts/$HOSTNAME" "home/hosts/$HOSTNAME.nix"
    if [ -f "hosts/$HOSTNAME/hardware-configuration.nix" ]; then
        git_track "hosts/$HOSTNAME/hardware-configuration.nix"
    fi
}

# ------------------------------------------------------------
# 生成 hosts/<host>/hardware-configuration.nix
#
# 参数:
#   $1  目标根目录（如 /mnt）。非空 → 用 --root 探测该根；
#       为空 → 自动判断 /mnt 是否已挂载，已挂载则用 --root /mnt，
#              否则探测当前运行的系统（Live ISO）——与旧行为一致。
#   $2  "true" 表示跳过所有交互确认（非交互入口用）
#
# 返回: 恒为 0（与原逻辑一致：生成失败只 warn，不中断安装）
# ------------------------------------------------------------
host_config_generate_hardware() {
    local root="${1:-}" assume_yes="${2:-false}"
    local -a GEN_ARGS
    local -a SUDO=()
    # 以 root 运行时（Live ISO / setup-disk 流程）无需 sudo
    [ "$(id -u)" = 0 ] || SUDO=(sudo)

    echo
    if [ "$assume_yes" != "true" ] && ! confirm "是否立即生成硬件配置？(需要 sudo 权限)"; then
        info "跳过自动生成硬件配置"
        warn "⚠️  硬件配置文件尚未创建!"
        info "请在 NixOS 安装介质中手动生成:"
        info "  sudo nixos-generate-config --show-hardware-config > hosts/$HOSTNAME/hardware-configuration.nix"
        info "  git add hosts/$HOSTNAME/hardware-configuration.nix   # Nix 只读取已跟踪文件"
        return 0
    fi

    info "生成硬件配置..."
    if command -v nixos-generate-config &> /dev/null; then
        # 安装介质场景下目标系统的根目录挂载在 /mnt，
        # 只有传入 --root /mnt 才能探测到正确的挂载点与 UUID
        GEN_ARGS=(--show-hardware-config)
        if [ -n "$root" ]; then
            GEN_ARGS=(--root "$root" --show-hardware-config)
        elif [ -d /mnt/etc ] && mountpoint -q /mnt 2>/dev/null; then
            GEN_ARGS=(--root /mnt --show-hardware-config)
        fi

        if "${SUDO[@]}" nixos-generate-config "${GEN_ARGS[@]}" > "hosts/$HOSTNAME/hardware-configuration.nix"; then
            info "硬件配置已生成: hosts/$HOSTNAME/hardware-configuration.nix"
            info "建议检查并编辑硬件配置文件，确保磁盘 UUID 和挂载点正确"
            # 硬件配置含每台机器私有的硬件信息，由用户自行决定是否入库
            if [ "$assume_yes" = "true" ] \
                || confirm "是否将硬件配置加入 Git 索引？（硬件配置包含每台机器私有信息，通常需要手动编辑后再提交）"; then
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
    return 0
}

# ------------------------------------------------------------
# 读取已有主机配置里的目标系统语言
#
# 调用方在回落 en_US **之前**先用它：-f 会重写 configuration.nix，重跑时
# 不带 -L 绝不能把中文机器悄悄变成英文。文件不存在 / 没有该行 / 取值不认识
# 都表示"没有可继承的值"（返回 1，不打印任何内容）—— 新建主机本来就没有
# 文件，所以这是正常情况，不是错误。
#
# 约定：只把结果打到 stdout，提示与消息一律不输出，调用方捕获它：
#   LOCALE_EXISTING="$(host_config_detect_locale "hosts/$HOSTNAME/configuration.nix" || true)"
# ------------------------------------------------------------
host_config_detect_locale() {
    local file="${1:-}" value
    [ -n "$file" ] && [ -f "$file" ] || return 1
    # 匹配形状与 SKIP_CONFIG_GEN 分支 warn 前的 grep 一致，
    # 因此本仓库脚本写入的行与手写的行都能被认出来。
    value="$(awk -F'"' '/^[[:space:]]*nixfiles\.locale[[:space:]]*=/ { print $2; exit }' "$file" 2>/dev/null || true)"
    case "$value" in
        en_US|zh_CN) printf '%s\n' "$value" ;;
        *) return 1 ;;
    esac
}

# ------------------------------------------------------------
# 读取已有主机配置里的 desktop 选项（windowManager / shell / polkitAgent）
#
# 参数: $1 文件，$2 选项名（windowManager | shell | polkitAgent）
# 返回: 找到合法取值 → 打到 stdout 并返回 0；
#       文件不存在 / 没有这一行 / 取值不在枚举内 → 不输出、返回 1。
#
# 两种写法都要认（两种都真实存在）：
#   格式 A（demo 用）: desktop.windowManager = "niri";
#   格式 B（本脚本生成）: desktop = { windowManager = "..."; ... };
#
# 两条规则都必须锚定行首，格式 B 还必须限定在 desktop 块内:
#   - 生成的主机配置里有 users.users.<u>.shell = pkgs.zsh; 这一行，
#     裸的 `^[[:space:]]*shell[[:space:]]*=` 会把 zsh 读成桌面 shell。
#   - 锚定行首同时排除注释里的示例行（demo 里就有
#     "#   nixfiles.locale = \"zh_CN\";" 这类注释）。
#
# 读规则必须与 install_cn.sh 的 patch_host_options 的写规则一致，
# 否则会出现「探测说 niri、patch 改的是别的行」这种读写字面不一致。
# ------------------------------------------------------------
host_config_detect_desktop_option() {
    local file="${1:-}" key="${2:-}" value=""
    [ -n "$file" ] && [ -f "$file" ] || return 1
    case "$key" in
        windowManager|shell|polkitAgent) ;;
        *) return 1 ;;
    esac

    # 格式 A: desktop.<key> = "...";
    value="$(sed -n "s|^[[:space:]]*desktop\.$key[[:space:]]*=[[:space:]]*\"\([^\"]*\)\".*|\1|p" \
        "$file" 2>/dev/null | head -1)"

    # 格式 B: desktop = { ... <key> = "..."; ... };
    if [ -z "$value" ]; then
        value="$(awk -v key="$key" '
            /^[[:space:]]*desktop[[:space:]]*=[[:space:]]*\{/ { inblock = 1; next }
            inblock && /^[[:space:]]*\}[[:space:]]*;/ { inblock = 0; next }
            inblock && $0 ~ "^[[:space:]]*" key "[[:space:]]*=" {
                n = split($0, parts, "\"")
                if (n >= 2 && parts[2] != "") { print parts[2]; exit }
            }' "$file" 2>/dev/null || true)"
    fi

    case "$key:$value" in
        windowManager:hyprland|windowManager:niri) ;;
        shell:dms|shell:noctalia) ;;
        polkitAgent:kde|polkitAgent:hyprland) ;;
        *) return 1 ;;
    esac
    printf '%s\n' "$value"
}

# ------------------------------------------------------------
# 这份主机配置里到底有没有桌面配置
#
# 判据: import 了 modules/desktops/desktop.nix，或者已经写着任一 desktop.* 选项。
# 用途: 更新模式决定「桌面三项要不要问」—— 用**文件事实**而不是主机类型推断，
#       因为 server 主机根本不 import desktop.nix，这些 option 不存在，
#       写进去会让 eval 报 "option desktop.windowManager does not exist"。
#
# 行首第一个非空白字符不能是 # —— 模板里就有被注释掉的
# "../../modules/desktops/desktop.nix"，不排除会把 server 误判成桌面主机。
# ------------------------------------------------------------
host_config_has_desktop_options() {
    local file="${1:-}"
    [ -n "$file" ] && [ -f "$file" ] || return 1
    grep -qE '^[[:space:]]*[^#[:space:]].*modules/desktops/desktop\.nix' "$file" && return 0
    host_config_detect_desktop_option "$file" windowManager >/dev/null && return 0
    host_config_detect_desktop_option "$file" shell >/dev/null && return 0
    host_config_detect_desktop_option "$file" polkitAgent >/dev/null && return 0
    return 1
}

# ------------------------------------------------------------
# 推导主机类型（desktop / laptop / server）—— 仅供参考展示
#
# 主机类型是**生成期**概念: 配置文件里没有对应 option，只能从 imports 反推。
# 因此这里给的是推测值，只用于「交互提示里的当前值」与摘要展示；
# 不允许据此决定写不写文件，也不允许据此决定要不要问桌面三项
# （那两个判定分别看 *_REQUESTED 与 host_config_has_desktop_options）。
#
# 判据（与 host_config_write_files 的类型分支一一对应）:
#   没有桌面配置          → server（生成器对 server 只多写 services.openssh.enable）
#   桌面配置 + 蓝牙 import 或 powerManagement 块 → laptop
#   其余                  → desktop
# 已知会误判: 手删过 bluetooth.nix 的笔记本会被读成 desktop（两者 config 层面
# 只差这一个 import 与 powerManagement 块），所以它只做展示。
# ------------------------------------------------------------
host_config_detect_host_type() {
    local file="${1:-}"
    [ -n "$file" ] && [ -f "$file" ] || return 1
    if ! host_config_has_desktop_options "$file"; then
        printf 'server\n'
        return 0
    fi
    if grep -qE '^[[:space:]]*[^#[:space:]].*modules/hardware/bluetooth\.nix' "$file" \
        || grep -qE '^[[:space:]]*powerManagement[[:space:]]*=[[:space:]]*\{' "$file"; then
        printf 'laptop\n'
        return 0
    fi
    printf 'desktop\n'
}

# ------------------------------------------------------------
# 时区辅助函数（install_cn.sh 与 setup-disk_cn.sh 共用）
#
# 两个入口都需要同一个选择器：install_cn.sh 在自己的交互路径里问，
# setup-disk_cn.sh 则在调用 `install_cn.sh -y` **之前**问 —— -y 本身就是
# 非交互，磁盘装机流程里 install_cn.sh 没有机会发问。
# 与模板一样，每种语言各留一份。
#
# 约定：这些函数只把结果打到 stdout，提示与消息全部走 stderr，
# 因为调用方是捕获 stdout 的：
#   TIMEZONE="$(host_config_prompt_timezone)"
# ------------------------------------------------------------

# 已有主机配置里写着的时区（若合法）。
# 与上面的 host_config_detect_locale 同一用途：-f 会重写 configuration.nix，
# 重跑时不带 -Z 不能把机器的时区重置成 Live ISO 的时区（UTC）。
# 文件不存在 / 没有该行 / 时区名非法，都表示"没有可继承的值"
# （返回 1，不打印任何内容）—— 新建主机本来就没有文件。
#
# 约定：只把结果打到 stdout，调用方捕获它：
#   TIMEZONE_EXISTING="$(host_config_detect_timezone "hosts/$HOSTNAME/configuration.nix" || true)"
host_config_detect_timezone() {
    local file="${1:-}" value
    [ -n "$file" ] && [ -f "$file" ] || return 1
    # 选项名与 SKIP_CONFIG_GEN 分支 warn 前的 grep 一致。
    value="$(awk -F'"' '/^[[:space:]]*time\.timeZone[[:space:]]*=/ { print $2; exit }' "$file" 2>/dev/null || true)"
    [ -n "$value" ] || return 1
    host_config_valid_timezone "$value" || return 1
    printf '%s\n' "$value"
}

# 主机配置里没有时区时的默认值 = 部署环境当前的时区。
# Live ISO 上通常是 UTC —— 对全新安装来说这是诚实的默认值，
# 比"静默假设部署者在上海"好。$TZ 优先于系统值，便于自动化固定。
host_config_detect_env_timezone() {
    local tz="${TZ:-}"
    if [ -z "$tz" ] && command -v timedatectl >/dev/null 2>&1; then
        tz="$(timedatectl show -p Timezone --value 2>/dev/null || true)"
    fi
    [ -n "$tz" ] || tz="UTC"
    printf '%s\n' "$tz"
}

# 校验时区名。有 tz 数据库（timedatectl）时按真实列表校验，
# 拼错 / 改名在这里就拦住，而不是等到 nixos-rebuild；
# 没有 timedatectl 时退化为形状校验（NixOS 对 time.timeZone 只要求"非空、无空格"）。
host_config_valid_timezone() {
    local tz="$1"
    case "$tz" in
        ''|*' '*) return 1 ;;
    esac
    if command -v timedatectl >/dev/null 2>&1 \
        && timedatectl list-timezones 2>/dev/null | grep -Fx -- "$tz" >/dev/null; then
        return 0
    fi
    # 注意：上面都不能用 `grep -q` —— 在 `set -o pipefail` 下 grep 提前退出会让
    # 上游被 SIGPIPE 打断，合法时区反而被判成 141（失败）。
    printf '%s\n' "$tz" | grep -E '^[A-Za-z][A-Za-z0-9_+-]*(/[A-Za-z0-9_+-]+)+$' >/dev/null
}

# 交互选择：常用时区短表 + 关键字搜索。
# 刻意不做 `timedatectl list-timezones`（约 600 行）的分页 —— 在 bash 提示里
# 翻页没法用，长尾交给搜索路径覆盖。
#
# $1（可选）：主机配置里已经写着的时区。传了它就以它为准，提示里也说明
# 回车是"沿用配置里已有的值"，而不是"当前环境时区"。
host_config_prompt_timezone() {
    local existing="${1:-}" default tz choice keyword hits
    if [ -n "$existing" ]; then
        default="$existing"
    else
        default="$(host_config_detect_env_timezone)"
    fi

    if [ ! -t 0 ]; then
        printf '%s\n' "$default"
        return 0
    fi

    while true; do
        echo >&2
        echo "选择目标机器的时区：" >&2
        echo "   1) Asia/Shanghai            7) Europe/Berlin" >&2
        echo "   2) Asia/Tokyo               8) Europe/Paris" >&2
        echo "   3) Asia/Singapore           9) America/New_York" >&2
        echo "   4) Asia/Hong_Kong          10) America/Chicago" >&2
        echo "   5) Asia/Taipei             11) America/Los_Angeles" >&2
        echo "   6) Europe/London           12) Australia/Sydney" >&2
        echo "   s) 关键字搜索（如 Berlin、Tokyo、America）" >&2
        if [ -n "$existing" ]; then
            echo "   （回车 = 沿用配置里已有的值：$default）" >&2
        else
            echo "   （回车 = 当前环境时区：$default）" >&2
        fi
        printf "选择序号、完整时区名，或 s: " >&2
        read -r choice || choice=""

        case "$choice" in
            "")
                printf '%s\n' "$default"
                return 0
                ;;
            1) tz="Asia/Shanghai" ;;
            2) tz="Asia/Tokyo" ;;
            3) tz="Asia/Singapore" ;;
            4) tz="Asia/Hong_Kong" ;;
            5) tz="Asia/Taipei" ;;
            6) tz="Europe/London" ;;
            7) tz="Europe/Berlin" ;;
            8) tz="Europe/Paris" ;;
            9) tz="America/New_York" ;;
            10) tz="America/Chicago" ;;
            11) tz="America/Los_Angeles" ;;
            12) tz="Australia/Sydney" ;;
            s|S)
                printf "关键字（如 Berlin、Tokyo、America）: " >&2
                read -r keyword || keyword=""
                [ -n "$keyword" ] || continue
                # 上限 20 行：宽泛关键字（如 America）能匹配上百个时区，
                # 全打出来会把提示行挤出屏幕
                hits="$(timedatectl list-timezones 2>/dev/null | grep -i -- "$keyword" | head -n 20 || true)"
                if [ -z "$hits" ]; then
                    echo "没有匹配 '$keyword' 的时区" >&2
                    continue
                fi
                printf '%s\n' "$hits" >&2
                printf "输入完整时区名（留空 = 返回）: " >&2
                read -r tz || tz=""
                [ -n "$tz" ] || continue
                ;;
            *)
                tz="$choice"
                ;;
        esac

        if host_config_valid_timezone "$tz"; then
            printf '%s\n' "$tz"
            return 0
        fi
        echo "无效的时区: $tz（可用 timedatectl list-timezones 查看）" >&2
    done
}

# ------------------------------------------------------------
# 清理主机配置的历史备份：只保留最新一份
#
# 参数: $1 主机名，$2 要保留的备份路径（本次运行刚创建的那一份）
# 行为: 遍历 hosts/<host>_backup_* 目录，保留 $2，其余整目录删除。
#
# 为什么「保留哪份」由调用方传入，而不是按时间戳排序取最大:
#   同一秒内二次触发会让两份备份的时间戳完全相同，排序结果不确定；
#   而本次运行自己 mv 出来的那个路径是唯一确定的答案。
#
# 三条安全约束:
#   1) $2 为空 → 什么都不删。没有「本次备份」凭据时宁可留着，也不猜。
#   2) 未匹配到任何目录时，`hosts/x_backup_*` 会保持字面量（bash 默认
#      nullglob 关闭）—— 靠 `[ -d ]` 过滤掉，绝不把字面量交给 rm。
#   3) 任何失败都不中断安装（调用方在 set -e 下）：删除失败只 warn，
#      函数恒返回 0。
# ------------------------------------------------------------
host_config_prune_backups() {
    local host="${1:-}" keep="${2:-}" dir
    [ -n "$host" ] || return 0
    [ -n "$keep" ] || return 0
    [ -d hosts ] || return 0

    for dir in hosts/"${host}_backup_"*; do
        # 未匹配时 $dir 是字面量，这里会把所有「不是目录」的条目挡掉
        if [ ! -d "$dir" ]; then
            continue
        fi
        # 只认 hosts/<host>_backup_* 这一种形状（glob 已限定，这里再兜一层，
        # 防止别的主机的备份被顺手删掉）
        case "${dir#hosts/}" in
            "${host}_backup_"?*) ;;
            *) continue ;;
        esac
        if [ "$dir" = "$keep" ]; then
            continue
        fi
        if rm -rf -- "$dir" 2>/dev/null; then
            info "已清理旧备份: $dir"
        else
            warn "清理旧备份失败（已忽略，不影响安装）: $dir"
        fi
    done
    return 0
}
