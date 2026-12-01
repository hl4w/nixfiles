# Demo 主机配置 - Hyprland + QEMU/VMware 通用
# 社区版预置: 全新 clone 后无需任何硬件配置就能 `nix flake check` / `nix build` 通过
# 硬件支持: vmwgfx (VMware) + virtio (QEMU) + modesetting (fallback)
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
