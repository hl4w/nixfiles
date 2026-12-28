# SATA 磁盘布局（通用）
#
# 设备用 setup-disk_cn.sh 建文件系统时打的 label 定位，不用 /dev/sdaN:
#   /dev/disk/by-label/nixos — root (ext4)
#   /dev/disk/by-label/BOOT  — /boot (vfat, EFI)
#
# 为什么不用 /dev/sdaN:
#   setup-disk_cn.sh 的分区顺序是「分区1=ESP(vfat) / 分区2=root(ext4)」，
#   按分区号猜测会把根分区指向 ESP。by-label 与分区编号无关。
#
# 不再声明 swapDevices: setup-disk_cn.sh 不建 swap 分区。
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
      device = "/dev/disk/by-label/nixos";
      fsType = "ext4";
    };
    "/boot" = {
      device = "/dev/disk/by-label/BOOT";
      fsType = "vfat";
    };
  };
}
