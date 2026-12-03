# VMware NVMe 磁盘布局
#
# 对应设备路径:
#   /dev/nvme0n1p1 — root (ext4)
#   /dev/nvme0n1p2 — /boot (vfat, EFI)
#   /dev/nvme0n1p3 — swap
#
# 仅当 VMware VM 启用了 NVMe 控制器（vmware-nvme 驱动）时使用。
# VMware 默认虚拟 SCSI 控制器用 disk-sata.nix。
#
# 使用方式: 在 hosts/<hostname>/configuration.nix 的 imports 中，
#   注释掉 disk-qemu.nix，换成 disk-vmware-nvme.nix。

{ config, lib, pkgs, ... }:

lib.mkDefault {
  fileSystems = {
    "/" = {
      device = "/dev/nvme0n1p1";
      fsType = "ext4";
    };
    "/boot" = {
      device = "/dev/nvme0n1p2";
      fsType = "vfat";
    };
  };

  swapDevices = [
    { device = "/dev/nvme0n1p3"; }
  ];
}
