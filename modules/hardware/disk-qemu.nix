# QEMU / KVM virtio 磁盘布局
#
# 对应设备路径:
#   /dev/vda1 — root (ext4)
#   /dev/vda2 — /boot (vfat, EFI)
#   /dev/vda3 — swap
#
# mkDefault 说明:
#   本模块是 hypervisor 自动探测选出来的模板，优先级最低 ——
#   setup-disk.sh 生成的 hardware-configuration.nix（每台机器真实磁盘布局）
#   里同名字段会自然覆盖这里。
#
#   也就是说:
#   - Demo VM 在硬件配置之前先跑起来 —— 用本模块的 /dev/vda1 ✅
#   - setup-disk.sh 跑过一遍后有了 hardware-configuration.nix —— 它覆盖本模块 ✅
#   - 物理机部署 —— 用 nixos-generate-config 生成的硬件配置覆盖本模块 ✅

{ config, lib, pkgs, ... }:

lib.mkDefault {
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
