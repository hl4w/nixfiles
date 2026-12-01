# QEMU Guest Agent（QEMU/KVM 虚拟机支持）
# 提供 guest 端与宿主机通信通道: 时间同步、休眠/唤醒通知、文件交换。
# 与 VMware open-vm-tools 并列，都用 mkDefault true 让 hypervisor 自动探测。
# 非 QEMU 环境下 qemu-guest-agent 服务不会被 systemd udev 规则触发，无副作用。
#
# NixOS 26.05 选项路径: services.qemuGuest.enable（驼峰，不是连字符 qemu-guest-agent）
# 官方模块: nixpkgs/nixos/modules/virtualisation/qemu-guest-agent.nix
{ pkgs, lib, ... }:

{
  services.qemuGuest = {
    enable = lib.mkDefault true;
  };
}
