# Home Manager 用户配置 - Demo 主机
# 最小可构建集合: shell + rofi + editor + cli + git + theme + Hyprland
# 故意不 import home/common/apps.nix — 浏览器、办公套件、云盘客户端都太重
{ pkgs, lib, config, ... }:

{
  imports = [
    ../../common/default.nix
    ../../common/theme-gtk.nix
    ../../common/hyprland.nix
    ../../common/theme-hyprland.nix
  ];

  # Git 覆盖默认值（home/common/git.nix 用了 mkDefault）
  programs.git.settings.user.name = lib.mkForce "Demo User";
  programs.git.settings.user.email = lib.mkForce "demo@example.com";

  # Demo 基础应用（比 apps.nix 精简；默认终端必须匹配 hyprland.nix / niri.nix 的快捷键绑定）
  home.packages = with pkgs; [
    foot
    rofi
    nemo
    evince
    loupe
    firefox
  ];
}
