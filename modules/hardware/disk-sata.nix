# SATA 磁盘布局（通用）
#
# 对应设备路径:
#   /dev/sda1 — root (ext4)
#   /dev/sda2 — /boot (vfat, EFI)
#   /dev/sda3 — swap
#
# 适用 hypervisor:
#   VMware 默认虚拟 SCSI 控制器 (vmw_pvscsi) → /dev/sdX
#   VirtualBox 默认 SATA (AHCI)             → /dev/sdX
#   KVM/QEMU 的 SATA 控制器（非 virtio-blk）→ /dev/sdX
#
# 如果 VMware 启用了 NVMe 控制器（vmware-nvme 驱动），请改用 disk-vmware-nvme.nix。
# QEMU/KVM 默认 virtio-blk → disk-qemu.nix。
#
# 使用方式: 在 hosts/<hostname>/configuration.nix 的 imports 中，
#   注释掉 disk-qemu.nix，换成 disk-sata.nix。

{ config, lib, pkgs, ... }:

lib.mkDefault {
  fileSystems = {
    "/" = {
      device = "/dev/sda1";
      fsType = "ext4";
    };
    "/boot" = {
      device = "/dev/sda2";
      fsType = "vfat";
    };
  };

  swapDevices = [
    { device = "/dev/sda3"; }
  ];
}
