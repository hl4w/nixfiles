# ========================================================================
# 主机 configuration.nix —— 纯参考模板
# ========================================================================
#
# 【重要】install.sh 不使用本文件 —— 它内联拼接生成主机配置。
# 本文件仅作为"手动新建主机"时的起点（路径 B，见 README "两种新建路径"）。
# 本文件的结构和字段**必须与 install.sh 实际输出保持一致**，
# 否则会误导手动新建的用户遗漏关键字段。
#
# 两种新建主机路径：
#   路径 A（推荐）: bash scripts/install.sh -U 用户名 -H 主机名 -T laptop ...
#                    → install.sh 自动处理全部类型差异 + GPU 检测
#   路径 B（手写） : 参考本文件结构，手动创建 hosts/<host>/configuration.nix
#                    + home/hosts/<host>.nix，flake.nix 会自动发现
#
# 三种主机类型的完整差异（install.sh 已自动实现，列出来供手动参考）：
#
#   | 差异点                  | desktop                       | laptop                                   | server              |
#   |-------------------------|-------------------------------|------------------------------------------|---------------------|
#   | imports 额外            | desktop.nix                   | desktop.nix + bluetooth.nix              | （无）              |
#   | powerManagement         | —                             | enable + cpuFreqGovernor=powersave       | —                   |
#   | services.openssh        | —                             | —                                        | enable = true       |
#   | desktop.* config        | windowManager + shell + polkit + enableInputMethod=true | 同 desktop  | —   |
#   | home/hosts 额外 import  | apps + GTK + wm.nix           | apps + GTK + wm.nix                      | （仅 common/default）|
#
# GPU 自动检测分支（install.sh 实现）：
#   nvidia  → imports 加 nvidia.nix + boot.kernelParams = [ nvidia_drm.modeset=1 nvidia_drm.fbdev=1 ]
#   amd     → boot.kernelParams = [ amdgpu.si_support=1 amdgpu.cik_support=1 ]
#   intel   → 无 GPU 相关 imports / params
#   unknown → 同上
#
# 注意 WM 的 Home Manager 配置：
#   不要在 home/hosts/<host>.nix 里写 ../common/niri.nix 或 ../common/hyprland.nix，
#   统一 import ../common/wm.nix —— 它按 desktop.windowManager 派生
#   （niri → niri.nix + theme-niri.nix；hyprland → hyprland.nix + theme-hyprland.nix）。
#   两者同时 import 会触发 option 重复声明。
# ========================================================================

{ pkgs, ... }:

{
  # ====== 必须的导入（install.sh 第一行固定）======
  imports = [
    ../common/default.nix
    # hardware-configuration.nix 由 nixos-generate-config 生成
    # 包含 fileSystems、swap、网卡、显卡、固件等每台机器独有的硬件信息
    # 生成命令: sudo nixos-generate-config --show-hardware-config > hosts/<host>/hardware-configuration.nix
    ./hardware-configuration.nix

    # =============== 按主机类型添加 ===============

    # 【desktop / laptop 桌面环境】
    ../../modules/desktops/desktop.nix

    # 【laptop 笔记本额外】WiFi 省电 + 蓝牙服务
    # ../../modules/hardware/bluetooth.nix

    # 【NVIDIA 显卡】install.sh 自动检测后加；手动请自行判断
    # ../../modules/hardware/nvidia.nix

    # 【server 服务器】以上 desktop.nix / bluetooth.nix / nvidia.nix 都不加
  ];

  networking.hostName = "your-hostname";

  # ====== 用户声明下沉到每台主机（install.sh 直接写 users.users.$USERNAME_ESC）======
  # 改为你的真实用户名。这里的 key 必须和下面 home-manager.users.<key> 一致。
  users.users.youruser = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "video" "audio" ];
    # Docker 用户组按需加（启用 Docker daemon 时需要）:
    #   extraGroups = [ ... "docker" ];
    shell = pkgs.zsh;
  };

  # ====== Home Manager 绑定 ======
  # mkHost 不再硬编码 USERNAME —— 每台主机自己声明
  # 第二个 <your-hostname> 目录名必须和 networking.hostName 一致
  home-manager.users.youruser = import ../../home/hosts/your-hostname.nix;

  # ====== 硬件内核参数（GPU 自动检测示例，install.sh 自动加）======
  # NVIDIA (legacy proprietary: RTX < 30) —— 注意 fbdev=1 不能漏
  # boot.kernelParams = [ "nvidia_drm.modeset=1" "nvidia_drm.fbdev=1" ];
  # AMD (gcn2/gcn3 + gcn4+)
  # boot.kernelParams = [ "amdgpu.si_support=1" "amdgpu.cik_support=1" ];

  # ====== desktop / laptop 桌面配置块（server 不写）======
  # install.sh 从命令行读取 WINDOW_MANAGER / DESKTOP_SHELL / POLKIT_AGENT 填充
  # 关键：enableInputMethod = true 必须有（否则 Fcitx5 不会自动启动）
  desktop = {
    windowManager = "niri";          # 必填: niri / hyprland（无默认值）
    shell = "noctalia";              # 必填: noctalia / dms（无默认值）
    enableInputMethod = true;
    polkitAgent = "kde";             # kde / hyprland（install.sh 默认 kde）
  };

  # ====== laptop 电源管理块（install.sh 仅 HOST_TYPE=laptop 时加）======
  # powerManagement = {
  #   enable = true;
  #   cpuFreqGovernor = "powersave";
  # };

  # ====== server SSH（install.sh 仅 HOST_TYPE=server 时加）======
  # services.openssh.enable = true;
}
