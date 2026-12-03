# Demo 主机硬件配置 — VM 通用 boot/kernel 占位
#
# 本文件只声明 boot + kernel 模块（VM 通用，QEMU/VMware/其他都能跑）。
# fileSystems / swapDevices 由独立 disk 模块提供，
# 在 hosts/demo/configuration.nix 的 imports 里选择对应 hypervisor 的磁盘布局。
#
# 为什么 fileSystems 不能自动探测？
#   NixOS fileSystems 在 Nix 求值期（纯函数）就必须确定 device 路径，
#   不像 guest-agent 那样可以靠 mkDefault + 运行时 systemd 自动判断 hypervisor。
#   所以磁盘布局只能通过 import 链选择。
#
# 真实部署: 用 nixos-generate-config 生成正确的 hardware-configuration.nix
#   sudo nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix
#   这份 nixos-generate-config 输出会同时包含 boot + fileSystems，
#   会自动覆盖下面的 mkDefault boot 块（NixOS 模块后声明的值覆盖前面的 mkDefault）。

{ config, lib, pkgs, ... }:

{
  boot = lib.mkDefault {
    # EFI boot — 现代虚拟机和物理机都支持
    loader = {
      efi = {
        canTouchEfiVariables = true;
      };
    };

    # 内核模块 — VM 常用驱动（同时覆盖 QEMU/KVM + VMware + VirtualBox，非对应 hypervisor 上模块不加载无副作用）
    initrd.availableKernelModules = [
      "virtio_pci"   # QEMU/KVM virtio
      "vmw_pvscsi"   # VMware paravirtual SCSI
      "ahci"         # SATA 通用（VMware + VirtualBox 默认 SATA 控制器）
      "xhci_pci"     # USB 3.0
      "e1000"        # 虚拟网卡 fallback（VMware / VirtualBox / QEMU 都支持）
    ];
    kernelModules = [
      "virtio_net"
      "virtio_blk"
      "vmw_vmci"          # VMware guest 通信
      "vboxvideo"         # VirtualBox 显卡驱动
      "vboxguest"         # VirtualBox Guest Additions 内核接口
      "vboxsf"            # VirtualBox 共享文件夹
    ];
  };

  # VMware open-vm-tools / QEMU guest-agent — 由 modules/services/virtualisation.nix
  # 和 modules/hardware/qemu-guest-agent.nix 提供（都用 mkDefault，hypervisor 自动探测），
  # 本 hardware-configuration.nix 不再重复。
}
