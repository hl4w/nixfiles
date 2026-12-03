# QEMU / KVM virtio 磁盘布局
#
# 对应设备路径:
#   /dev/vda1 — root (ext4)
#   /dev/vda2 — /boot (vfat, EFI)
#   /dev/vda3 — swap
#
# 如果部署到 VMware，需要换成 disk-vmware-sata.nix 或 disk-vmware-nvme.nix
# （在 hosts/<hostname>/configuration.nix 的 imports 里切换一行即可）。

{ config, lib, pkgs, ... }:

{
  fileSystems = {
    "/" = {
      device = "/dev/vda1";
      fsType = "ext4";
    };
    "/boot" = {
      device = "/dev/vda2";
      fsType = "vfat";
    };
  };

  swapDevices = [
    { device = "/dev/vda3"; }
  ];
}
