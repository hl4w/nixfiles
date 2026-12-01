# Server 主机配置 - headless
# 主机类型: server
# 窗口管理器: 无
{ pkgs, lib, ... }:

{
  imports = [
    ../common/default.nix
  ];

  networking.hostName = "server";

  # 用户声明（预置主机用主机名当用户名；新主机由 install.sh 动态写入实际用户名）
  users.users.server = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # Home Manager 用户绑定（每台主机自己声明，mkHost 不再硬编码）
  # server 主机没有桌面，home/hosts/server.nix 只包含基础 shell + apps 配置
  home-manager.users.server = import ../../home/hosts/server.nix;

  services.openssh.enable = true;

  # Server 不需要 libvirt
  virtualisation.libvirtd.enable = false;
}
