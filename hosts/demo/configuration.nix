# Demo 主机配置 - Hyprland + QEMU/VMware 通用
# 社区版预置: 全新 clone 后 `nix flake check` + `nix build .#nixosConfigurations.demo` 都能过
# 硬件支持: vmwgfx (VMware) + virtio (QEMU) + modesetting (fallback)
#
# ============== Demo 精简模式 ==============
# Demo 目标是让体验者最快看到 Hyprland 桌面，砍掉了非必要包以加速部署:
#   - desktop.enableInputMethod = false  → 跳过 WowType + fcitx5 + catppuccin-fcitx5 (~200MB)
#   - virtualisation.docker.enable = false → 默认关闭，Demo 保持精简不启 Docker
#   - apps.nix 未被 import               → 跳过 vscodium/vlc/firefox/keepassxc 等重型包
#   - demo.nix home.packages 精简        → 只留 foot + rofi + nemo
#
# 体验者升级到正式主机时：install.sh 生成的配置默认 enableInputMethod=true，Docker 按需显式 true
# ==============================================
#
# 磁盘布局（fileSystems / swapDevices）:
#   默认用 disk-auto.nix 自动探测 —— 求值期读 /sys DMI + /dev 设备路径，
#   自动在 disk-qemu.nix / disk-sata.nix / disk-vmware-nvme.nix 中选一个。
#
#   如需手动锁定: 注释掉 disk-auto.nix，取消注释对应模块即可:
#     QEMU / KVM / Proxmox virtio   →  disk-qemu.nix         (/dev/vda*)
#     VMware SATA (vmw_pvscsi)      →  disk-sata.nix  (/dev/sda*)
#     VMware NVMe (vmware-nvme)     →  disk-vmware-nvme.nix  (/dev/nvme0n1p*)
#
#   真实部署: 用 `sudo nixos-generate-config --show-hardware-config` 生成
#   那台机器的 hardware-configuration.nix，它会包含 boot + fileSystems，
#   自动覆盖本模块（后声明的模块覆盖前面的）。
{ pkgs, lib, ... }:

{
  imports = [
    ../common/default.nix          # 基础模块 (内核、音频、鼠标、引导、系统服务)
    ./hardware-configuration.nix   # VM 通用 boot + kernel modules（fileSystems 由 disk 模块提供）

    # ===== 磁盘布局选择 =====
    # 自动探测（默认，推荐）
    ../../modules/hardware/disk-auto.nix

    # 手动锁定（需要时把 disk-auto.nix 注释掉，改用下面其中一行）:
    # ../../modules/hardware/disk-qemu.nix           # QEMU / KVM / Proxmox virtio (/dev/vda*)
    # ../../modules/hardware/disk-sata.nix    # VMware SATA (vmw_pvscsi, /dev/sda*)
    # ../../modules/hardware/disk-vmware-nvme.nix    # VMware NVMe (vmware-nvme, /dev/nvme0n1p*)

    ../../modules/desktops/desktop.nix  # Hyprland + fcitx5 + WowType + SDDM + 主题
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

  # Demo 精简：关掉输入法模块（WowType + fcitx5 + catppuccin-fcitx5 + GTK/Qt6 前端）
  # 正式主机默认 enableInputMethod = true（见 modules/desktops/desktop.nix）
  desktop.enableInputMethod = false;

  # Demo 组合: Niri + Noctalia Shell
  desktop.windowManager = "niri";
  desktop.shell = "noctalia";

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
