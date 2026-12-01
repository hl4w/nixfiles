# 虚拟化配置模块（可选）
# VMware open-vm-tools 和 QEMU guest-agent 都用 mkDefault，
# 非对应 hypervisor 上服务启动失败无副作用。
{ pkgs, lib, ... }:

{
  virtualisation = {
    docker.enable = true;
    libvirtd.enable = lib.mkDefault false;

    # VMware Workstation 虚拟机支持（open-vm-tools）
    vmware.guest.enable = lib.mkDefault true;
  };
}
