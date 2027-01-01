# 虚拟化配置模块（可选）
# VMware open-vm-tools / QEMU guest-agent / VirtualBox Guest Additions 都用 mkDefault，
# 非对应 hypervisor 上服务启动失败无副作用。
{ pkgs, lib, ... }:

{
  virtualisation = {
    # 按需启用：container 场景才需要 Docker daemon + ~200MB
    docker.enable = lib.mkDefault false;
    libvirtd.enable = lib.mkDefault false;

    # VMware Workstation 虚拟机支持（open-vm-tools）
    vmware.guest.enable = lib.mkDefault true;

    # VirtualBox Guest Additions：自动加载 vboxvideo / vboxguest / vboxsf 内核模块
    # 并启动 VBoxService（时间同步、剪贴板、分辨率自适应）
    virtualbox.guest.enable = lib.mkDefault true;
  };
}
