{ pkgs, config, ... }:

{
  # qutebrowser 在上游被标记 insecure（"Still accepts eMudhra TLS certs"），
  # 需显式放行才能求值。Home Manager 使用独立的 nixpkgs 实例，因此该放行
  # 必须声明在 HM 模块内，写在系统级 nixpkgs.config 不会生效。
  # 该列表按 "<name>-<version>" 精确匹配，qutebrowser 升级后需同步更新版本号。
  nixpkgs.config.permittedInsecurePackages = [
    "qutebrowser-3.7.0"
  ];

  home.packages = with pkgs; [
    alacritty
    kitty
    foot
    rofi
    nemo-with-extensions      # Nemo 文件管理器 + 常用扩展（fileroller/gtkhash/media-columns/renamer 等）
    evince                    # PDF 阅读器
    loupe                     # 图片查看器（GNOME 官方继任者，GTK4/Wayland 原生）
    firefox
    qutebrowser
    vlc
    keepassxc
  ];

  # Nemo 的鼠标侧键导航（后退 / 前进）。
  # Nemo 用 GSettings 的 X11 按钮号匹配：BTN_SIDE → 8（后退）、BTN_EXTRA → 9（前进）。
  # GTK3 在 Wayland 下做同样的映射，niri / Hyprland 都会把未绑定的按钮原样
  # 交给焦点窗口，所以 Wayland 下同样生效（与 xwayland 无关）。
  # 上游默认是关闭的，必须显式打开。
  # 前提：系统层已开 programs.dconf.enable（modules/desktops/desktop.nix），
  #       否则 GSettings 没有 dconf 后端，这几行不会落地。
  dconf.settings."org/nemo/preferences" = {
    mouse-use-extra-buttons = true;
    # 默认就是 8 / 9，通常无需改动；若鼠标左右侧键反了，取消注释并对调
    # mouse-back-button = 8;
    # mouse-forward-button = 9;
  };
}