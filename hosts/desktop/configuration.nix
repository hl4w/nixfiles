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

  # 用户声明（已从 flake.nix + hosts/common 下沉）
  users.users.silas = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # Home Manager 用户绑定（每台主机自己声明，mkHost 不再硬编码）
  home-manager.users.silas = import ../../home/hosts/desktop.nix;
}
