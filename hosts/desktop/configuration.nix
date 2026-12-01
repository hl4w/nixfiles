# Desktop 主机配置 - Hyprland
# 主机类型: desktop
# 窗口管理器: Hyprland
{ pkgs, lib, ... }:

{
  imports = [
    ../common/default.nix
    ../../modules/desktops/desktop.nix
  ];

  networking.hostName = "desktop";

  # 用户声明（预置主机用主机名当用户名；新主机由 install.sh 动态写入实际用户名）
  users.users.desktop = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # Home Manager 用户绑定（每台主机自己声明，mkHost 不再硬编码）
  home-manager.users.desktop = import ../../home/hosts/desktop.nix;
}
