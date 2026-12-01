# Laptop 主机配置 - Niri
# 主机类型: laptop
# 窗口管理器: Niri
{ pkgs, lib, ... }:

{
  imports = [
    ../common/default.nix
    ../../modules/desktops/desktop.nix
    ../../modules/hardware/bluetooth.nix
  ];

  networking.hostName = "laptop";

  # 用户声明（示例名 silas，社区版用户请改成自己的用户名；
  # 新主机由 install.sh 动态生成，仓库预置的 demo 主机用 demo 用户名）
  users.users.silas = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # Home Manager 用户绑定（每台主机自己声明，mkHost 不再硬编码）
  home-manager.users.silas = import ../../home/hosts/laptop.nix;

  # NetworkManager VPN 插件（NixOS 26.05: 原 packages 已重命名为 plugins）
  networking.networkmanager.plugins = with pkgs; [
    networkmanager-openconnect
    networkmanager-vpnc
    networkmanager-openvpn
  ];

  # 笔记本 WiFi 省电
  networking.networkmanager.wifi.powersave = true;

  # 笔记本电源管理
  powerManagement = {
    enable = true;
    cpuFreqGovernor = "powersave";
  };
}
