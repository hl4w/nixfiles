#!/usr/bin/env bash
# 共享库：主机配置生成（configuration.nix + home/hosts/<host>.nix + hardware-configuration.nix）
#
# 为什么抽出来：
#   install.sh（方式一/二：脚本优先）与 install-disk.sh（方式三：disko 声明优先）
#   都需要「写宿主机配置」和「生成 hardware-configuration.nix」。
#   抽之前 install-disk.sh 是 bash 子进程调 install.sh -y 借道生成配置，
#   结果 install.sh 在分区**之前**先按 Live ISO 自己探测了一次硬件（写出一份错的
#   hardware-configuration.nix），disko 挂载完又用 --root 覆盖了一遍。
#   现在两个入口共用同一份实现，并允许显式传 --root，硬件配置只生成一次。
#
# 约定（本文件只定义函数，不执行任何动作）：
#   调用方必须先定义 info / warn / confirm / git_track，
#   并预先设置与 install.sh 同名的变量：
#     HOSTNAME USERNAME_ESC INITIAL_PASSWORD INITIAL_PASSWORD_ESC
#     HOST_TYPE_NAME WINDOW_MANAGER DESKTOP_SHELL POLKIT_AGENT
#     POWER_MANAGEMENT GPU_TYPE GPU_IMPORTS GPU_KERNEL_PARAMS
#     GIT_USERNAME_ESC GIT_EMAIL_ESC
#   变量名保持与 install.sh 一致，避免出现第二套命名。

# ------------------------------------------------------------
# 写入 hosts/<host>/configuration.nix 与 home/hosts/<host>.nix
# 仅当调用方判定需要生成新配置时调用（SKIP_CONFIG_GEN != true）
# ------------------------------------------------------------
host_config_write_files() {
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
}

# ------------------------------------------------------------
# 把新生成的主机文件加入 Git 索引
# flake 只读取已跟踪文件，未跟踪会让后续 nix eval 直接报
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
# 返回: 0 无论成功/跳过（与原逻辑一致：生成失败只 warn，不中断安装）
# ------------------------------------------------------------
host_config_generate_hardware() {
    local root="${1:-}" assume_yes="${2:-false}"
    local -a GEN_ARGS
    local -a SUDO=()
    # install-disk.sh 本身以 root 运行，此时 sudo 可有可无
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
        # 安装介质场景下目标系统根目录挂载在 /mnt，
        # 必须传入 --root /mnt 才能探测到正确的挂载点与 UUID
        GEN_ARGS=(--show-hardware-config)
        if [ -n "$root" ]; then
            GEN_ARGS=(--root "$root" --show-hardware-config)
        elif [ -d /mnt/etc ] && mountpoint -q /mnt 2>/dev/null; then
            GEN_ARGS=(--root /mnt --show-hardware-config)
        fi

        if "${SUDO[@]}" nixos-generate-config "${GEN_ARGS[@]}" > "hosts/$HOSTNAME/hardware-configuration.nix"; then
            info "硬件配置已生成: hosts/$HOSTNAME/hardware-configuration.nix"
            info "建议检查并编辑硬件配置文件，确保磁盘 UUID 和挂载点正确"
            # 硬件配置包含私有硬件信息，由用户自行决定是否入库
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
