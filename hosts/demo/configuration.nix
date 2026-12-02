# Demo 主机配置 - Hyprland + QEMU/VMware 通用
# 社区版预置: 全新 clone 后 `nix flake check` + `nix build .#nixosConfigurations.demo` 都能过
# 硬件支持: vmwgfx (VMware) + virtio (QEMU) + modesetting (fallback)
#
# 硬件配置: 本文件 import ./hardware-configuration.nix（VM 通用占位），
#   里面的 /dev/vda* 路径是 QEMU/KVM 默认值。真实部署前必须用
#   `sudo nixos-generate-config --show-hardware-config` 替换。
#   install.sh 生成的新主机也是同样的模式 —— 强制 import hardware-configuration.nix，
#   但内容由 nixos-generate-config 为那台机器实际探测。
{ pkgs, lib, ... }:

{
  imports = [
    ../common/default.nix          # 基础模块 (内核、音频、鼠标、引导、系统服务)
    ./hardware-configuration.nix   # VM 通用硬件占位 (fileSystems/boot/swap; 真实部署前替换为 nixos-generate-config 输出)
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
