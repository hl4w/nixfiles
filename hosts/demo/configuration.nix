# Demo 主机配置 - Niri + Noctalia（QEMU / VMware 通用）
# 社区版预置: 全新 clone 后 `nix flake check` + `nix build .#nixosConfigurations.demo` 都能过
# 硬件支持: vmwgfx (VMware) + virtio (QEMU) + modesetting (fallback)
#
# ============== Demo 精简模式 ==============
# Demo 的目标是让体验者最快看到 Niri + Noctalia 桌面，并把闭包压到最小
# （英文系统、不装输入法、不装 CJK 字体，装机下载量最小）。
# 砍掉的都是「非桌面必需」的重包:
#   - demo 只做英文版：nixfiles.locale 保持模块默认 "en_US"，不启用输入法
#       → 英文界面与英文 SDDM 日期；desktop.enableInputMethod 默认随之为 false，
#         于是不装 fcitx5 全套（内核 / GTK+Qt IM 模块 / configtool / 中文引擎），
#         也不构建 WowType flake input；fonts 的 cjk 派生量为 false，不装 Noto CJK。
#         本机不提供中文输入（原因见下方「语言与输入法」）
#   - devTools.enable = false
#       → 跳过系统级 nil / nixpkgs-fmt / highlight，HM 侧跳过
#         yazi / tokei / hyperfine / procs / home-manager CLI
#   - desktop.wallpaperColor.enable = false
#       → 跳过 pywal + imagemagick + python3 取色链路（Noctalia 自带取色）
#   - apps.nix / dev-lsp.nix / editor.nix 未 import
#       → 无 GUI 应用全集 / 编译器 / LSP
#   - desktop.noctalia.{enableBluetooth,enablePowerManagement} = false
#       → VM 没有蓝牙适配器和电池，避免 blueman / upower / power-profiles-daemon 空转
#   - hardware.enableRedistributableFirmware = false
#       → 不装 linux-firmware（VM 用 virtio/vmwgfx，不需要真实硬件固件）
#   - fonts.minimal = true
#       → 最小字体集：英文只装 Emoji + Nerd Font + Noto Sans（拉丁正文）；
#         CJK 派生量为 false，故不含 Noto CJK / 思源 / 文泉驿 / 衬线 / 多款编程字体
#   - documentation.enable = false
#       → 不装 man 页与 NixOS 手册，关闭 command-not-found 数据库
#   - boot.plymouth.enable = false → 不装启动动画（VM 启动本来就快）
#   - 不装图形文件管理器（nemo），niri 的 Mod+E 不生成绑定
#   - home.packages 精简为 firefox + neovim（终端与启动器由 HM 模块自带）
#
# 体验者升级到正式主机时：install.sh 的 --locale 决定语言（只有 zh_CN 才装
# CJK 字体与 fcitx5 / WowType 输入法），devTools / wallpaperColor 全开，
# Docker 按需显式 true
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

  # 语言与输入法：demo 是英文系统，不启用输入法 —— 全部走模块默认值，不写任何
  # 相关选项。nixfiles.locale 默认 "en_US" → desktop.enableInputMethod 也默认
  # false，因此不装 fcitx5 全套与 CJK 字体，装机下载量最小。
  # demo 不提供中文输入：它的 HM 走 home/common/lite.nix（不 import
  # home/common/input-method.nix），不会生成 ~/.config/fcitx5/profile；系统层也
  # 不写 /etc/xdg/fcitx5/profile。只加一行 nixfiles.locale = "zh_CN" 会装好
  # fcitx5 + WowType，但默认引擎列表里没有 wowtype，仍需手动注册。
  # 要中文输入请装正式主机：install.sh --locale zh_CN 生成的主机 HM 走
  # home/common/default.nix，profile 齐全（弱网可用 WOWTYPE_SRC 覆盖 wowtype input）。

  # Demo 精简开关（见文件头说明）
  devTools.enable = false;                  # 系统级 nil / nixpkgs-fmt / highlight
  desktop.wallpaperColor.enable = false;    # pywal + imagemagick + python3 取色链路

  # Demo 第 1 档精简（VM 适配，几乎不损桌面体验）
  hardware.enableRedistributableFirmware = lib.mkForce false;  # VM 不加载真实硬件固件，去掉 linux-firmware
  fonts.minimal = true;                                        # 最小字体集：Emoji + Nerd Font + Noto Sans（英文无 CJK）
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

  # Home Manager 用户绑定（下沉到主机配置）
  home-manager.users.demo = import ../../home/hosts/demo.nix;
}
