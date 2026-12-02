# Home Manager 输入法配置 — Fcitx5 classicui 主题 + Wayland 强制启用
# 系统级 fcitx5 框架在 modules/input-method/default.nix（NixOS 层），
# 用户态配置（classicui 主题、profile addon 顺序）在本文件（HM 层）。
#
# 关键: Wayland 下 fcitx5 默认启用 waylandim、禁用 classicui。
# Catppuccin 主题只针对 classicui（classicui.conf 的 Theme=catppuccin-mocha-mauve），
# 所以必须通过 profile 强制启用 classicui 并设为最高优先级。
# classicui 在 Wayland 下完全可用（fcitx5 changelog: "classicui: support blur mask on kwin x11&wayland"）。
{ lib, ... }:

{
  # ---- classicui 主题 ----
  # Catppuccin classicui 主题配置
  # Theme 值格式: catppuccin-{flavor}-{accent}
  #   flavor: latte / frappe / macchiato / mocha
  #   accent: rosewater / flamingo / pink / mauve / red / maroon / peach / yellow / green / teal / sky / sapphire / blue / lavender
  #   默认: catppuccin-mocha-mauve
  xdg.configFile."fcitx5/conf/classicui.conf".text = ''
    [ClassicUI]
    Theme=catppuccin-mocha-mauve
  '';

  # ---- Wayland 强制启用 classicui ----
  # fcitx5 默认 profile 里 classicui 被禁用（Priority=-1），Wayland 下用 waylandim。
  # 我们手动写 profile 覆盖默认，把 classicui 提到最高优先级。
  # 这是 fcitx5 用户态配置，与 NixOS 层的 i18n.inputMethod.fcitx5 addons 并行工作。
  #
  # 如果你**不想要** classicui（想用原生 waylandim UI），删除本段 xdg.configFile."fcitx5/profile"。
  xdg.configFile."fcitx5/profile".text = ''
    [Groups/Order]
    # ClassicUI 放最前面，确保 Wayland 下优先使用
    classicui
    waylandim
    xcb
    im-select
    x11
    dbus

    [Addon/classicui]
    Name=classicui
    Priority=100

    [Addon/waylandim]
    Name=waylandim
    Priority=50

    [Addon/xcb]
    Name=xcb
    Priority=50

    [Addon/x11]
    Name=x11
    Priority=50

    [Addon/im-select]
    Name=im-select
    Priority=50

    [Addon/dbus]
    Name=dbus
    Priority=50
  '';
}
