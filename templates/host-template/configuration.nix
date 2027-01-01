# ========================================================================
# 主机 configuration.nix —— 手写新建主机的参考模板
# ========================================================================
#
# install.sh 不使用本文件（主机配置由脚本内联拼接生成），但本文件的结构与字段必须
# 与脚本的实际输出保持一致，否则会误导手写新建的用户遗漏关键字段。
# 脚本生成的流程见 docs/getting-started_cn.md。两种做法：
#   推荐（脚本）: sudo bash scripts/install.sh -U 用户名 -H 主机名 -T laptop ...
#   手写        : 照本文件结构创建 hosts/<host>/configuration.nix
#                + home/hosts/<host>.nix，flake.nix 会自动发现
#
# 主机类型差异（install.sh 已自动实现，这里供手动参考）:
#   desktop: desktop.nix；laptop 再加 bluetooth.nix + powerManagement（powersave）；
#   server : 不加任何桌面模块，开 services.openssh，home 侧只 import common/default.nix。
#   三种类型都写 nixfiles.locale 与 time.timeZone；desktop/laptop 还要写 desktop.*
#   （windowManager / shell / polkitAgent / enableInputMethod）与 home 侧的
#   apps + GTK + wm.nix。
#
# GPU 自动检测分支（install.sh 实现）:
#   nvidia  → imports 加 nvidia.nix + kernelParams = [ nvidia_drm.modeset=1 nvidia_drm.fbdev=1 ]
#   amd     → kernelParams = [ amdgpu.si_support=1 amdgpu.cik_support=1 ]
#   intel / unknown → 无 GPU 相关 imports / params
#
# WM 的 Home Manager 配置统一走 ../common/wm.nix（按 desktop.windowManager 派生
# niri / hyprland 及其主题模块）。不要直接 import ../common/niri.nix 或
# hyprland.nix —— 两者同时 import 会触发 option 重复声明。
# ========================================================================

{ pkgs, ... }:

{
  # ====== 必须的导入（install.sh 第一行固定）======
  imports = [
    ../common/default.nix
    # 由 nixos-generate-config 生成，含 fileSystems、swap、网卡、显卡、固件等
    # 每台机器独有的硬件信息:
    #   sudo nixos-generate-config --show-hardware-config > hosts/<host>/hardware-configuration.nix
    ./hardware-configuration.nix

    # 【desktop / laptop 桌面环境】
    ../../modules/desktops/desktop.nix

    # 【laptop 笔记本额外】WiFi 省电 + 蓝牙服务
    # ../../modules/hardware/bluetooth.nix

    # 【NVIDIA 显卡】install.sh 自动检测后加；手动请自行判断
    # ../../modules/hardware/nvidia.nix

    # 【server 服务器】以上 desktop.nix / bluetooth.nix / nvidia.nix 都不加
  ];

  networking.hostName = "your-hostname";

  # ====== 用户声明（install.sh 直接写 users.users.$USERNAME_ESC）======
  # 这里的 key 必须和下面 home-manager.users.<key> 一致。
  users.users.youruser = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "video" "audio" ];
    # Docker 用户组按需加（启用 Docker daemon 时需要）:
    #   extraGroups = [ ... "docker" ];
    shell = pkgs.zsh;

    # 初始登录密码 —— install.sh 每次都会写这一项，手写时不要漏：
    #   给了密码 → password = "明文";（明文进 hosts/<host>/configuration.nix，并被 git add 进索引）
    #   没给密码 → password = null;（沿用 shadow 里已有密码，只适用于已存在的账号）
    # 新建账号既不写也不给值 → nixos-install 会把账号锁成 "!"，装完谁都登不进。
    # 首次登录后先 passwd 改掉，再把这里改成 null。
    password = "改成你的初始密码";
  };

  # ====== Home Manager 绑定 ======
  # 下面路径里的 <your-hostname> 必须和 networking.hostName 一致
  home-manager.users.youruser = import ../../home/hosts/your-hostname.nix;

  # ====== 硬件内核参数（GPU 自动检测示例，install.sh 自动加）======
  # NVIDIA (legacy proprietary: RTX < 30) —— fbdev=1 不能漏
  # boot.kernelParams = [ "nvidia_drm.modeset=1" "nvidia_drm.fbdev=1" ];
  # AMD (gcn2/gcn3 + gcn4+)
  # boot.kernelParams = [ "amdgpu.si_support=1" "amdgpu.cik_support=1" ];

  # ====== 目标系统语言与时区（三种主机类型都写）======
  # nixfiles.locale 是联动开关：同时决定 i18n locale、是否装 CJK 字体、
  # desktop.enableInputMethod 的默认值、SDDM 登录页日期格式。默认 "en_US"，
  # 装英文机的人不要照抄下面这行（会连带得到中文界面 + 中文字体 + 输入法）。
  # nixfiles.locale = "zh_CN";   # 中文示例（配合下面 enableInputMethod = true）
  # 时区：模块里只是 lib.mkDefault "UTC"，普通定义即可生效（不需要 mkForce）；
  # 合法取值见 timedatectl list-timezones。必须换成这台机器的实际时区 ——
  # 漏改不会报错，只会留下指向不存在文件的 /etc/localtime（时间静默退回 UTC）。
  time.timeZone = "<Area/City>";

  # ====== desktop / laptop 桌面配置块（server 不写）======
  # install.sh 从命令行读取 WINDOW_MANAGER / DESKTOP_SHELL / POLKIT_AGENT 填充；
  # enableInputMethod 由 --locale 决定（zh_CN → true），字体侧会自动补 CJK 字体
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
