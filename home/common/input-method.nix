# Home Manager 输入法配置 — Fcitx5 classicui 主题
# 系统级 fcitx5 框架在 modules/input-method/default.nix（NixOS 层），
# 用户态配置在本文件（HM 层）。
#
# 注意: Wayland 下 fcitx5 默认用 waylandim（不是 classicui）。
# classicui.conf 只在 classicui 被加载时生效，Wayland 默认不会加载它。
# 如果以后需要 classicui 样式，在 fcitx5-configtool 里手动启用 classicui 即可。
{ lib, ... }:

{
  # Catppuccin classicui 主题配置
  # Theme 值格式: catppuccin-{flavor}-{accent}
  #   flavor: latte / frappe / macchiato / mocha
  #   accent: rosewater / flamingo / pink / mauve / red / maroon / peach / yellow / green / teal / sky / sapphire / blue / lavender
  #   默认: catppuccin-mocha-mauve
  xdg.configFile."fcitx5/conf/classicui.conf".text = ''
    [ClassicUI]
    Theme=catppuccin-mocha-mauve
  '';
}
