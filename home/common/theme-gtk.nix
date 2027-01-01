# GTK 主题配置（Home Manager 用户级）
#
# 纯无条件块，不引用 config —— 避免模块返回值顶层表达式触发 NixOS modules
# 框架的 config thunk 循环依赖。GTK 主题是所有图形主机都需要的基础配置，
# 不依赖 WM 模块是否加载。
#
# HM 没有 xdg.iconTheme 选项（xdg 模块只管 base directories 和 session variables），
# 图标主题统一由 gtk.iconTheme 设置，已包含 Papirus-Dark。
#
# HM 26.05+: gtk.gtk4.theme 不再默认镜像 gtk.theme，需显式设置。
# WM 特定主题配色在 theme-hyprland.nix / theme-niri.nix，由主机 imports 决定。
{ pkgs, ... }:

{
  gtk = {
    enable = true;
    theme = {
      name = "Adwaita-dark";
      package = pkgs.gnome-themes-extra;
    };
    iconTheme = {
      name = "Papirus-Dark";
      package = pkgs.papirus-icon-theme;
    };
    font = {
      name = "Noto Sans";
      size = 11;
    };
    gtk3.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
      gtk-decoration-layout = "menu:minimize,maximize,close";
    };
    gtk4.extraConfig = {
      gtk-application-prefer-dark-theme = 1;
    };
    # gtk.gtk4.theme 刻意不设：gnome-themes-extra 的 Adwaita-dark 只提供 gtk-3.0，
    # 没有 gtk-4.0/gtk.css，指向它会让每个 GTK4 程序启动时报
    # "Theme parser error: ... Failed to import .../gtk-4.0/gtk.css"，然后回落到
    # GTK4 内建 Adwaita（prefer-dark 已在上面的 extraConfig 打开，仍是深色）。
    # 回落的正是想要的结果，就不写这段无效 import。
  };
}
