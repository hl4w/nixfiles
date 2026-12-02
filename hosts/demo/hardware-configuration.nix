# Demo 主机硬件配置 — VM 通用占位
# 仅供 nix flake check / nix build .#nixosConfigurations.demo 通过硬件断言检查。
#
# 真实 VM（QEMU / VMware / VirtualBox）在部署前必须替换为实际硬件配置：
#   sudo nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix
#
# 真实物理机同理 — install.sh 会自动跑 nixos-generate-config 并生成正确内容。
#
# 设备路径说明:
#   QEMU/KVM virtio → /dev/vda* (默认)
#   VMware SATA     → /dev/sda*
#   VirtualBox SATA → /dev/sda*
#   物理机 NVMe      → /dev/nvme0n1p*
# 推荐用 /dev/disk/by-uuid/<UUID> 替代裸设备路径（更稳定）。

{ config, lib, pkgs, ... }:

{
  boot = {
    # EFI boot — 现代虚拟机和物理机都支持
    loader = {
      efi = {
        canTouchEfiVariables = true;
        # 某些虚拟化环境需要在 NVRAM 里注册 EFI 变量，
        # VMware/Proxmox/QEMU 默认配置已处理好，一般不需要改
      };
    };

    # 内核模块 — VM 常用驱动
    initrd.availableKernelModules = [
      "virtio_pci"   # QEMU/KVM virtio
      "vmw_pvscsi"   # VMware paravirtual SCSI
      "ahci"         # SATA 通用
      "xhci_pci"     # USB 3.0
      "e1000"        # 虚拟网卡 fallback
    ];
    kernelModules = [
      "virtio_net"
      "virtio_blk"
      "vmw_vmci"
    ];
  };

  # 磁盘布局 — VM 默认值（部署到真实 VM 前必须用 nixos-generate-config 替换）
  fileSystems = {
    "/" = {
      device = "/dev/vda1";   # QEMU/KVM virtio 默认；VMware 是 /dev/sda1
      fsType = "ext4";
    };
    # EFI 分区 — 现代系统必需（1GB 分区，FAT32）
    "/boot" = {
      device = "/dev/vda2";
      fsType = "vfat";
    };
  };

  swapDevices = [
    { device = "/dev/vda3"; }
  ];

  # VMware open-vm-tools / QEMU guest-agent — 由 modules/services/virtualisation.nix
  # 和 modules/hardware/qemu-guest-agent.nix 提供（都用 mkDefault，hypervisor 自动探测），
  # 本 hardware-configuration.nix 不再重复。
}
