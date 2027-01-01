# QEMU Guest Agent（QEMU/KVM 虚拟机支持）：宿主机通信通道，时间同步、休眠唤醒通知。
# 与 VMware open-vm-tools 并列，都用 mkDefault true 让 hypervisor 自动探测；
# 非 QEMU 环境下服务不会被 udev 规则触发，无副作用。
#
# NixOS 26.05 选项路径: services.qemuGuest.enable（驼峰，不是 qemu-guest-agent）
# 官方模块: nixpkgs/nixos/modules/virtualisation/qemu-guest-agent.nix
{ pkgs, lib, ... }:

{
  services.qemuGuest = {
    enable = lib.mkDefault true;
  };
}
