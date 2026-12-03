# VMware SATA 磁盘布局
#
# 对应设备路径:
#   /dev/sda1 — root (ext4)
#   /dev/sda2 — /boot (vfat, EFI)
#   /dev/sda3 — swap
#
# VMware 默认虚拟 SCSI 控制器时用 /dev/sdX；
# 如果启用了 VMware NVMe 控制器（vmware-nvme 驱动），请改用 disk-vmware-nvme.nix。
#
# 使用方式: 在 hosts/<hostname>/configuration.nix 的 imports 中，
#   注释掉 disk-qemu.nix，换成 disk-vmware-sata.nix。

{ config, lib, pkgs, ... }:

{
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
