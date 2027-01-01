# DMS-Shell 配置模块（DankMaterialShell）
#
# NixOS 26.05 的模块是 programs.dms-shell（nixos/modules/programs/wayland/dms-shell.nix）。
# 上游 2.0 已更名为 Dux Shell（包名 dux-shell），但 nixos-26.05 分支仍只提供 dms-shell。
{ pkgs, lib, config, ... }:

{
  config = lib.mkIf (config.desktop.shell == "dms") {
    programs.dms-shell = {
      enable = true;

      # 模块默认已装的依赖（不必再手工加 systemPackages）：dgop 系统监控、
      # glib + networkmanager（VPN）、matugen 动态取色、cava 频谱、
      # khal 日历、wtype 剪贴板历史粘贴。

      # 由 systemd 用户服务 dms.service 随 graphical-session.target 自启
      systemd.enable = true;
    };

    # DMS 之外仍需要的辅助工具
    environment.systemPackages = with pkgs; [
      wlr-randr                    # 显示管理
      libayatana-appindicator      # GTK 托盘图标（libappindicator-gtk3 已从 nixpkgs 移除）
      networkmanagerapplet
      pavucontrol
    ];

    # 不需要显式 services.dbus.enable = true：shell 内部会自动拉取，或由 NixOS
    # 默认启用；26.05 里显式设置反而可能与 qt/dbus 模块的环境合并产生 type mismatch。
  };
}
