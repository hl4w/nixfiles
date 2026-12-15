# Niri 窗口管理器 - NixOS 系统级配置模块
#
# 注意: NixOS 26.05 中原生模块为 programs.niri（系统级），
#       详细配置（settings 等）由 Home Manager 的
#       wayland.windowManager.niri 模块管理（见 home/common/niri.nix）。
{ pkgs, lib, config, ... }:

{
  config = lib.mkIf (config.desktop.windowManager == "niri") {
    # NixOS 原生 Niri 模块（系统级：安装包、桌面会话条目等）
    programs.niri = {
      enable = true;
      package = pkgs.niri;
    };

    # Niri 相关系统包
    environment.systemPackages = with pkgs; [
      xdg-desktop-portal-gtk   # 文件选择器 / 打开 URI 等通用接口
      xdg-desktop-portal-wlr   # 截图 / 录屏后端（niri 实现 wlr-screencopy）
      xwayland                # Xwayland 兼容层
      xwayland-satellite       # niri >= 25.08 检测到后按需自动拉起，不需要 spawn
    ];

    # portal 后端显式声明。
    # 注意: NixOS 的 programs.niri 模块自己也会写 config.niri
    # （default = [ "gnome" "gtk" ] 等上游推荐值），所以这里用 mkDefault 让位，
    # 只在模块没有定义时提供 gtk fallback（避免 list 合并出重复项）。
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
