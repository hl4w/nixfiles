# Noctalia Shell 自动启动 —— XDG autostart
# 放置 ~/.config/autostart/noctalia-shell.desktop
#
# 这是跨 Window Manager 的通用方案：
#   - Niri 原生支持 xdg-desktop-autostart（默认配置注释明确提到）
#   - Hyprland 也支持 XDG autostart
#   - 所以不需要在 niri.nix / hyprland.nix 里分别写 spawn-at-startup / exec-once
#
# 与 DMS 的区别：
#   DMS 通过 programs.dms-shell.enable = true 在 NixOS 层创建
#   systemd user service (wantedBy = graphical-session.target) 自动启动，
#   不需要单独的 autostart 模块。Noctalia-Shell 在 NixOS 层没有
#   原生模块，只能靠 XDG autostart 手动拉起。
{ pkgs, ... }:

{
  xdg.configFile."autostart/noctalia-shell.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Version=1.0
    Name=Noctalia Shell
    Comment=Modern desktop integration shell for Wayland
    Exec=${pkgs.noctalia-shell}/bin/noctalia-shell
    StartupNotify=false
    Terminal=false
    X-GNOME-Autostart-Phase=Applications
    X-GNOME-AutoRestart=false
    X-GNOME-Autostart-Notify=true
    X-KDE-autostart-after=panel
  '';
}
