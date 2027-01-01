# 网络配置模块
#
# networkmanager.enable = true 会自动把 networking.useDHCP 设为 false
# （DHCP 由 NetworkManager 自己管理），不要再手动设置 useDHCP。
{ pkgs, lib, ... }:

{
  networking = {
    networkmanager.enable = true;
    firewall = {
      enable = true;
      allowPing = true;
    };
  };

  # DNS 由 systemd-resolved 统一管理
  networking.networkmanager.dns = "systemd-resolved";
  services.resolved.enable = true;
}
