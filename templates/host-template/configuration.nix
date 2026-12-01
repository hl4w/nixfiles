# ========================================================================
# 主机 configuration.nix —— 纯参考模板
# ========================================================================
#
# 【重要】install.sh 不使用本文件 —— 它内联拼接生成主机配置。
# 本文件仅作为"手动新建主机"时的起点（路径 B，见 README "两种新建路径"）。
#
# 两种新建主机路径：
#   路径 A（推荐）: bash scripts/install.sh -U 用户名 -H 主机名 -T laptop ...
#                    → install.sh 自动处理全部类型差异 + GPU 检测
#   路径 B（手写） : 参考本文件结构，手动创建 hosts/<host>/configuration.nix
#                    + home/hosts/<host>.nix，flake.nix 会自动发现
#
# 三种主机类型的完整差异（install.sh 已自动实现，列出来供手动参考）：
#
#   | 差异点                | desktop          | laptop                        | server               |
#   |-----------------------|------------------|-------------------------------|----------------------|
#   | imports 额外          | desktop.nix      | desktop.nix + bluetooth.nix   | （无）               |
#   | powerManagement       | —                | enable + cpuFreqGovernor=ps   | —                    |
#   | services.openssh      | —                | —                             | enable = true        |
#   | home/hosts 额外 import| apps + GTK + WM  | apps + GTK + WM               | （仅 common/default）|
#   | desktop.* config      | windowManager + shell + polkit | 同 desktop         | —                    |
# ========================================================================

{ config, lib, pkgs, ... }:

let
  # 主机名（flake.nix mkHost 会从目录名推断，这里显式写也可）
  hostName = "your-hostname";

  # ====== 用户声明（改为你的真实用户名，与 home-manager.users 保持一致）======
  # install.sh 用脚本输入的 -U 用户名替换
  username = "youruser";
in
{
  # ====== 必须的导入 ======
  imports = [
    # 通用系统配置（default + hardware-common 通用驱动 + desktop-common）
    ../common/default.nix

    # =============== 按主机类型添加 ===============

    # 【desktop / laptop 桌面环境】
    ../../modules/desktops/desktop.nix

    # 【laptop 笔记本额外】WiFi 省电 + 蓝牙服务
    # ../../modules/hardware/bluetooth.nix

    # 【NVIDIA 显卡】RTX 30/40 推荐 open-kernel-module，40+ 自动用它
    # ../../modules/hardware/nvidia.nix

    # 【server 服务器】不需要 desktop.nix / bluetooth.nix / nvidia.nix

    # ====== 可选: 私有硬件配置 ======
    # sudo nixos-generate-config --show-hardware-config > hosts/<host>/hardware-configuration.nix
    # 然后取消下一行注释（install.sh 生成的主机也不强制包含）
    # ./hardware-configuration.nix
  ];

  networking.hostName = hostName;

  # ====== 用户声明下沉到每台主机 ======
  users.users.${username} = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # ====== Home Manager 绑定 ======
  # 每台主机自己声明，mkHost 不再硬编码 USERNAME
  home-manager.users.${username} = import ../../home/hosts/${hostName}.nix;

  # ====== desktop / laptop 桌面配置块（server 不写）======
  desktop = {
    windowManager = "hyprland";  # 或 "niri"（Niri 对笔记本触摸板更友好）
    shell = "dms";                # 或 "noctalia"
    polkitAgent = "kde";          # 或 "hyprland"
  };

  # ====== laptop 电源管理块 ======
  # powerManagement = {
  #   enable = true;
  #   cpuFreqGovernor = "powersave";
  # };

  # ====== server SSH ======
  # services.openssh.enable = true;

  # ====== 硬件内核参数（GPU 自动检测示例）======
  # NVIDIA legacy proprietary: RTX < 30
  # boot.kernelParams = [ "nvidia_drm.modeset=1" "fbdev=1" ];
  # AMD gcn2/gcn3 + gcn4+
  # boot.kernelParams = [ "amdgpu.si_support=1" "amdgpu.cik_support=1" ];
}
