# Home Manager 输入法配置 — Fcitx5 classicui 主题
# 系统级 fcitx5 框架在 modules/input-method/default.nix（NixOS 层），
# 用户态配置（classicui 主题、profile 输入法列表）在本文件（HM 层）。
#
# 注意: 本文件只包含 classicui.conf 主题。其他 fcitx5 用户态配置
# （如 profile 输入法列表、skin 等）暂不在声明式管理范围内，
# 由用户首次运行 wowtype-config --add-to-group + fcitx5-configtool 手动配置。
{ lib, ... }:

{
  # Catppuccin 主题 —— classicui.conf 是 fcitx5 Qt6 UI 模块的配置文件
  # fcitx5 启动时自动读取 ~/.config/fcitx5/conf/classicui.conf
  # catppuccin-fcitx5 包提供主题文件，本文件只负责告诉 classicui 用哪个
  #
  # Theme 值格式: catppuccin-{flavor}-{accent}
  #   flavor: latte / frappe / macchiato / mocha
  #   accent: rosewater / flamingo / pink / mauve / red / maroon / peach / yellow / green / teal / sky / sapphire / blue / lavender
  #   默认: catppuccin-mocha-mauve
  xdg.configFile."fcitx5/conf/classicui.conf".text = ''
    [ClassicUI]
    Theme=catppuccin-mocha-mauve
  '';
}
