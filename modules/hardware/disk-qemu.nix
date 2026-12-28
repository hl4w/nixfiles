# QEMU / KVM virtio 磁盘布局
#
# 设备用 setup-disk_cn.sh 建文件系统时打的 label 定位，不用 /dev/vdaN:
#   /dev/disk/by-label/nixos — root (ext4)
#   /dev/disk/by-label/BOOT  — /boot (vfat, EFI)
#
# 为什么不用 /dev/vdaN:
#   setup-disk_cn.sh 的分区顺序是「分区1=ESP(vfat) / 分区2=root(ext4)」，
#   而按分区号猜测的写法正好相反（曾把根分区指向 ESP，initrd 挂根失败，
#   重启直接进 emergency mode）。by-label 与分区编号、磁盘总线都无关，
#   vda / sda / nvme 通用。
#
# mkDefault 说明:
#   本模块是 hypervisor 自动探测选出来的模板，优先级最低 ——
#   setup-disk_cn.sh 生成的 hardware-configuration.nix（每台机器真实磁盘布局）
#   里同名字段会自然覆盖这里。两者都指向同一个分区（一个 by-label、
#   一个 by-uuid），可以共存。
#
# 不再声明 swapDevices: setup-disk_cn.sh 只建 ESP + root 两个分区，没有 swap。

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
