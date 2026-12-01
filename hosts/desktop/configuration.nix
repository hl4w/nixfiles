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

  # 用户声明（示例名 silas，社区版用户请改成自己的用户名；
  # 新主机由 install.sh 动态生成，仓库预置的 demo 主机用 demo 用户名）
  users.users.silas = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # Home Manager 用户绑定（每台主机自己声明，mkHost 不再硬编码）
  home-manager.users.silas = import ../../home/hosts/desktop.nix;
}
