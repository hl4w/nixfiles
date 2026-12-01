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

  # 用户声明（预置主机用主机名当用户名；新主机由 install.sh 动态写入实际用户名）
  users.users.laptop = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # Home Manager 用户绑定（每台主机自己声明，mkHost 不再硬编码）
  home-manager.users.laptop = import ../../home/hosts/laptop.nix;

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
