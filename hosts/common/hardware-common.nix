# 硬件公共配置：汇总所有主机类型共享的基础硬件配置
{ pkgs, lib, ... }:

{
  boot.kernelParams = [
    "iommu=pt"  # IOMMU 直通模式
  ];

  hardware.graphics.enable = true;

  # 通用 2D 驱动：modesetting 在几乎所有硬件上都能作为 fallback；
  # vmwgfx 是 VMware 虚拟机、virtio 是 QEMU/KVM 虚拟显卡。
  # 物理机的 AMD/Intel/NVIDIA 由主机级模块在硬件探测后覆盖。
  services.xserver.videoDrivers = lib.mkDefault [
    "vmwgfx"
    "virtio"
    "modesetting"
  ];

  # 音频配置在 modules/hardware/sound.nix；NetworkManager 是 26.05 桌面安装的默认选择
}
