# QEMU Guest Agent（QEMU/KVM 虚拟机支持）
# 提供 guest 端与宿主机通信通道: 时间同步、休眠/唤醒通知、文件交换。
# 与 VMware open-vm-tools 并列，都用 mkDefault true 让 hypervisor 自动探测。
# 非 QEMU 环境下 qemu-guest-agent 服务启动失败无副作用。
{ pkgs, lib, ... }:

{
  services.qemu-guest-agent = {
    enable = lib.mkDefault true;
  };
}
