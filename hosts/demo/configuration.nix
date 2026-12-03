# Demo 主机配置 - Hyprland + QEMU/VMware 通用
# 社区版预置: 全新 clone 后 `nix flake check` + `nix build .#nixosConfigurations.demo` 都能过
# 硬件支持: vmwgfx (VMware) + virtio (QEMU) + modesetting (fallback)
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
  users.users.demo = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
    # 初始密码 —— 仅 nixos-install 时写入 shadow；nixos-rebuild 不会覆盖已改密码
    # 首次登录后请运行 passwd 修改
    password = "demo";
  };

  # Home Manager 用户绑定（下沉到主机配置）
  home-manager.users.demo = import ../../home/hosts/demo.nix;

  # Demo 不需要 libvirt（Docker 已在 virtualisation.nix 默认开启）
  virtualisation.libvirtd.enable = false;
}
