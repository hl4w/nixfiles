# Server 主机配置 - headless
# 主机类型: server
# 窗口管理器: 无
{ pkgs, lib, ... }:

{
  imports = [
    ../common/default.nix
  ];

  networking.hostName = "server";

  # 用户声明（示例名 silas，社区版用户请改成自己的用户名；
  # 新主机由 install.sh 动态生成，仓库预置的 demo 主机用 demo 用户名）
  users.users.silas = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # Home Manager 用户绑定（每台主机自己声明，mkHost 不再硬编码）
  # server 主机没有桌面，home/hosts/server.nix 只包含基础 shell + apps 配置
  home-manager.users.silas = import ../../home/hosts/server.nix;

  services.openssh.enable = true;

  # Server 不需要 libvirt
  virtualisation.libvirtd.enable = false;
}
