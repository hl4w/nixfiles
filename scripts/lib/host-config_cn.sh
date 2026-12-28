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
#     GIT_USERNAME_ESC GIT_EMAIL_ESC CACHE_REGION
#   变量名保持与 install_cn.sh 一致，避免出现第二套命名。
#   CACHE_REGION 只在 "global" 时产生动作（写入 nixfiles.cache.region 一行），
#   取值 "cn" 或未设置都等同于默认档，不写任何内容。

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
