# Demo 主机配置 - Niri + Noctalia（QEMU / VMware 通用）
# 社区版预置: 全新 clone 后 `nix flake check` + `nix build .#nixosConfigurations.demo` 都能过
# 硬件支持: vmwgfx (VMware) + virtio (QEMU) + modesetting (fallback)
#
# ============== Demo 精简模式 ==============
# Demo 的目标是让体验者最快看到 Niri + Noctalia 桌面，并且开箱即可输入中文。
# 砍掉的都是「非桌面必需」的重包:
#   - desktop.inputMethodEngine = "pinyin"
#       → 只装 fcitx5-chinese-addons 自带拼音引擎；跳过 WowType 整句模型与
#         Catppuccin 输入法主题（fcitx5 内核/IM 模块/configtool 由 nixpkgs
#         的 fcitx5-with-addons 包装统一带上，两档相同）
#   - devTools.enable = false
#       → 跳过系统级 nil / nixpkgs-fmt / highlight，HM 侧跳过
#         yazi / tokei / hyperfine / procs / home-manager CLI
#   - desktop.wallpaperColor.enable = false
#       → 跳过 pywal + imagemagick + python3 取色链路（Noctalia 自带取色）
#   - apps.nix / dev-lsp.nix / editor.nix 未 import
#       → 无 GUI 应用全集 / 编译器 / LSP
#   - virtualisation.docker.enable = false → 不启 Docker daemon
#   - desktop.noctalia.{enableBluetooth,enablePowerManagement} = false
#       → VM 没有蓝牙适配器和电池，避免 blueman / upower / power-profiles-daemon 空转
#   - hardware.enableRedistributableFirmware = false
#       → 不装 linux-firmware（VM 用 virtio/vmwgfx，不需要真实硬件固件）
#   - fonts.minimal = true
#       → 只装 Noto CJK 无衬线 + Emoji + Nerd Font，跳过衬线 / 思源 / 文泉驿 / 多款编程字体
#   - documentation.enable = false
#       → 不装 man 页与 NixOS 手册，关闭 command-not-found 数据库
#   - boot.plymouth.enable = false → 不装启动动画（VM 启动本来就快）
#   - 不装图形文件管理器（nemo），niri 的 Mod+E 不生成绑定
#   - home.packages 精简为 rofi + firefox + neovim
#
# 体验者升级到正式主机时：install.sh 生成的配置默认 inputMethodEngine = "wowtype"，
# devTools / wallpaperColor 全开，Docker 按需显式 true
# ==============================================
#
# 磁盘布局（fileSystems / swapDevices）:
#   默认由 disk-auto.nix 自动探测 —— 求值期读取 /sys DMI 与 /dev 设备路径，
#   在 disk-qemu.nix / disk-sata.nix / disk-vmware-nvme.nix 中挑一个。
#
#   如需手动锁定: 注释掉 disk-auto.nix，取消注释对应模块即可:
#     QEMU / KVM / Proxmox virtio   →  disk-qemu.nix         (/dev/vda*)
#     VMware SATA (vmw_pvscsi)      →  disk-sata.nix  (/dev/sda*)
#     VMware NVMe (vmware-nvme)     →  disk-vmware-nvme.nix  (/dev/nvme0n1p*)
#
#   真实部署: 用 `sudo nixos-generate-config --show-hardware-config` 生成
#   那台机器的 hardware-configuration.nix，它会包含 boot + fileSystems，
#   自动覆盖本模块的取值（后声明的模块覆盖前面的）。
{ pkgs, lib, ... }:

{
  imports = [
    ../common/default.nix          # 基础模块 (内核、音频、鼠标、引导、系统服务)
    ./hardware-configuration.nix   # VM 通用 boot + kernel modules（fileSystems 由 disk 模块提供）

    # ===== 磁盘布局选择 =====
    ../../modules/hardware/disk-layout.nix  # 磁盘参数（引导模式 / swap 派生）
    # 自动探测（默认，推荐）
    ../../modules/hardware/disk-auto.nix

    # 手动锁定（需要时把 disk-auto.nix 注释掉，改用下面其中一行）:
    # ../../modules/hardware/disk-qemu.nix           # QEMU / KVM / Proxmox virtio (/dev/vda*)
    # ../../modules/hardware/disk-sata.nix    # VMware SATA (vmw_pvscsi, /dev/sda*)
    # ../../modules/hardware/disk-vmware-nvme.nix    # VMware NVMe (vmware-nvme, /dev/nvme0n1p*)

    ../../modules/desktops/desktop.nix  # 桌面选项（SDDM + 输入法 + 主题；WM/shell 见下方 desktop.*）
    ../../modules/hardware/qemu-guest-agent.nix  # QEMU/KVM 时间同步与通信（mkDefault，自动探测）
    ../../modules/services/virtualisation.nix    # Docker + VMware guest（mkDefault，自动探测）
  ];

  networking.hostName = "demo";

  # Demo 用户（仓库预置，install.sh 生成的新主机会覆盖此块）
  #
  # 密码说明：
  #   - 手动部署路径（clone 后直接 nixos-install）→ 用这里写的 "demo"
  #   - setup-disk.sh 路径                       → 被 install.sh 覆盖，用交互输入的密码
  #   - install.sh 更新模式（配置已存在）          → 留空密码则生成 password=null，保留 shadow 中已有密码
  #   - nixos-rebuild                            → 不覆盖已写入 shadow 的密码
  users.users.demo = {
    isNormalUser = true;
    # Demo 精简：去掉 docker 组（Docker daemon + 依赖较重，Demo 不需要）
    extraGroups = [ "wheel" "networkmanager" "video" "audio" ];
    shell = pkgs.zsh;
    # 初始密码 —— 仅 nixos-install 时写入 shadow；nixos-rebuild 不会覆盖已改密码
    # 首次登录后请立即: passwd
    password = "demo";
  };

  # 目标系统语言：显式写中文。
  # nixfiles.locale 的默认值是 "en_US"（全新安装不选语言即英文），demo 的目标是
  # 「开箱即可输中文」，所以这里必须显式声明 —— 否则会跟随默认值变成英文界面、
  # 英文 SDDM 日期格式，且默认关闭输入法（见 modules/system/default.nix）。
  # 这一行同时决定：locale、是否装 CJK 字体、输入法默认开关、SDDM 日期格式。
  nixfiles.locale = "zh_CN";

  # 中文输入法：demo 用最小档 —— fcitx5 + fcitx5-chinese-addons 拼音引擎，
  # 不构建 WowType 整句模型、不装输入法主题。
  # Wayland 原生应用（foot / GTK3 / Qt6）走 text-input-v3，由 fcitx5 自带的
  # waylandim 前端接管；fcitx5 进程由 home/common/niri-config.nix 生成的
  # spawn-at-startup 拉起（niri 不跑 XDG autostart）。
  desktop.enableInputMethod = true;
  desktop.inputMethodEngine = "pinyin";

  # Demo 精简开关（见文件头说明）
  devTools.enable = false;                  # 系统级 nil / nixpkgs-fmt / highlight
  desktop.wallpaperColor.enable = false;    # pywal + imagemagick + python3 取色链路

  # Demo 第 1 档精简（VM 适配，几乎不损桌面体验）
  hardware.enableRedistributableFirmware = lib.mkForce false;  # VM 不加载真实硬件固件，去掉 linux-firmware
  fonts.minimal = true;                                        # 只装 Noto CJK 无衬线 + Emoji + Nerd Font
  documentation.enable = false;                                # 不装 man 页与 NixOS 手册
  documentation.nixos.enable = false;
  programs.command-not-found.enable = false;                   # 不建 command-not-found 数据库

  # Demo 第 2 档精简（去掉可选组件）
  boot.plymouth.enable = lib.mkForce false;                    # VM 启动本就快，不装启动动画

  # Demo 组合: Niri + Noctalia Shell
  desktop.windowManager = "niri";
  desktop.shell = "noctalia";

  # 磁盘参数（只影响引导方式与 swap 派生，不参与运行时 fileSystems ——
  # 那部分仍由 disk-auto.nix / disk-qemu.nix 提供；分区由 scripts/setup-disk.sh 完成）。
  # demo 是 virtio VM（无序列号 → 没有 by-id 链接）；真实主机请改成：
  #   disk.device = "/dev/disk/by-id/ata-<型号>_<序列号>";
  # 固定端口的 VM 也可以写 by-path（更稳）：/dev/disk/by-path/pci-0000:00:05.0
  disk = {
    device = "/dev/vda";
    bootMode = "efi";
    swapMode = "none";   # VM 演示不建 swap 分区
  };

  # 每次开机从 /home/demo/Pictures/Wallpapers 随机选一张作为登录背景。
  # 源目录由 unprivileged 用户随意增删图片（无需 rebuild）；家目录仍保持 0700，
  # 由 sddm-wallpaper-sync 在开机时同步一份到 /var/lib/sddm-wallpapers（0755）。
  desktop.sddm.rotateBackground = true;

  # Demo 是 VM：没有蓝牙适配器、也没有电池，Noctalia 的 blueman / upower /
  # power-profiles-daemon 只会空转（还会刷 adapter 不存在的错误）
  desktop.noctalia = {
    enableBluetooth = false;
    enablePowerManagement = false;
  };

  # Demo 精简：不启 Docker（container 场景才需要；virtualisation.nix 默认已是 false）
  virtualisation.docker.enable = false;

  # Home Manager 用户绑定（下沉到主机配置）
  home-manager.users.demo = import ../../home/hosts/demo.nix;

  # libvirtd 默认 false，Demo 也不需要
  virtualisation.libvirtd.enable = false;
}
