# Demo 主机配置 - Hyprland + QEMU/VMware 通用
# 社区版预置: 全新 clone 后无需任何硬件配置就能 `nix flake check` 通过
# 硬件支持: vmwgfx (VMware) + virtio (QEMU) + modesetting (fallback)
#
# 注意: 本文件**故意不 import hardware-configuration.nix** —— 它是 VM 通用配置，
# 不声明 fileSystems（那是每台真实机器独有的），nix flake check 只做语法+选项校验，
# 不检查 hardware assertions。install.sh 生成的真实主机**会强制加入** hardware-configuration.nix。
{ pkgs, lib, ... }:

{
  imports = [
    ../common/default.nix          # 基础模块 (内核、音频、鼠标、引导、系统服务)
    ../../modules/desktops/desktop.nix  # Hyprland + fcitx5 + WowType + SDDM + 主题
    ../../modules/hardware/qemu-guest-agent.nix  # QEMU/KVM 时间同步与通信
    ../../modules/services/virtualisation.nix    # Docker + VMware guest
  ];

  networking.hostName = "demo";

  # Demo 用户（仓库预置，install.sh 生成的新主机会覆盖此块）
  users.users.demo = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # Home Manager 用户绑定（下沉到主机配置）
  home-manager.users.demo = import ../../home/hosts/demo.nix;

  # Demo 不需要 libvirt（Docker 已在 virtualisation.nix 默认开启）
  virtualisation.libvirtd.enable = false;
}
