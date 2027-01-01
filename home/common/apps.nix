{ pkgs, config, ... }:

{
  home.packages = with pkgs; [
    alacritty
    kitty
    rofi
    nemo-with-extensions      # 常用扩展：fileroller/gtkhash/media-columns/renamer
    evince
    loupe                     # GTK4/Wayland 原生，eog 的官方继任者
    firefox
    vlc
    keepassxc
  ];

  # Nemo 鼠标侧键前进/后退：上游默认关闭，必须显式打开。
  # GSettings 用 X11 按钮号匹配（BTN_SIDE → 8 后退、BTN_EXTRA → 9 前进），
  # GTK3 在 Wayland 下做同样的映射，与 xwayland 无关。
  # 依赖系统层 programs.dconf.enable（modules/desktops/desktop.nix），否则不落地。
  dconf.settings."org/nemo/preferences" = {
    mouse-use-extra-buttons = true;
    # 默认 8 / 9；左右侧键反了的鼠标取消注释并对调
    # mouse-back-button = 8;
    # mouse-forward-button = 9;
  };
}