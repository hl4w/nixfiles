# 硬件公共配置
# 汇总所有主机类型共享的基础硬件配置
{ pkgs, lib, ... }:

{
  # ============================================
  # 内核参数
  # ============================================
  boot.kernelParams = [
    "iommu=pt"  # IOMMU 直通模式
  ];

  # ============================================
  # 显卡配置 (NixOS 26.05)
  # ============================================
  hardware.graphics.enable = true;

  # 通用 2D 驱动: modesetting 在几乎所有硬件上都能作为 fallback
  # vmwgfx: VMware Guest Additions（Mesa svga Gallium 驱动，GL 加速）
  # virtio: QEMU/KVM 虚拟显卡
  # 物理机的 AMD/Intel/NVIDIA 由主机级模块在硬件探测后覆盖
  services.xserver.videoDrivers = lib.mkDefault [
    "vmwgfx"
    "virtio"
    "modesetting"
  ];

  # ============================================
  # 网络管理
  # ============================================
  # NetworkManager 已在 NixOS 26.05 中成为桌面安装的默认选择

  # ============================================
  # 音频配置
  # ============================================
  # 详细音频配置请参见 modules/hardware/sound.nix
}
