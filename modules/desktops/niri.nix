# Niri 系统级配置（NixOS 26.05 的 programs.niri）
# 详细配置在 Home Manager 的 wayland.windowManager.niri（见 home/common/niri.nix）
{ pkgs, lib, config, ... }:

{
  config = lib.mkIf (config.desktop.windowManager == "niri") {
    programs.niri = {
      enable = true;
      package = pkgs.niri;
    };

    environment.systemPackages = with pkgs; [
      xdg-desktop-portal-gtk   # 文件选择器 / 打开 URI
      xdg-desktop-portal-wlr   # 截图 / 录屏后端（niri 实现 wlr-screencopy）
      xwayland
      xwayland-satellite       # niri >= 25.08 检测到后按需拉起，不需要 spawn
    ];

    # portal 后端显式声明。programs.niri 模块自己也会写 config.niri
    # （上游推荐值），所以这里用 mkDefault 让位，只在模块没定义时提供 gtk fallback
    # （避免 list 合并出重复项）。
    # 上游明确说 screencast 需要 gnome portal；demo 不需要录屏，不额外拉 gnome。
    xdg.portal = {
      enable = true;
      config.niri.default = lib.mkDefault [ "gtk" ];
      extraPortals = with pkgs; [
        xdg-desktop-portal-gtk
        xdg-desktop-portal-wlr
      ];
    };
  };
}
