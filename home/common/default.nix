{ pkgs, config, ... }:

{
  # Home Manager 状态版本
  # 必须显式设置（HM 26.05 起无默认值），作用是在后续升级中保持向后兼容
  # 升级 HM 时不应自动跟随修改该值，除非已阅读对应版本的发布说明
  home.stateVersion = "26.05";

  imports = [
    ./shell.nix
    ./fastfetch.nix
    ./rofi.nix
    ./anyrun.nix           # anyrun 启动器（装包 + 落配置；键位由 launcherBackend 决定）
    ./editor.nix
    ./cli.nix
    ./git.nix
    ./foot.nix             # foot 终端配置（含 foot 包本身；配色取自 desktop.accentHex）
    ./dev-lsp.nix
    ./pywal.nix
    ./wallpaper-watcher.nix
    ./input-method.nix   # fcitx5 classicui Catppuccin 主题（用户态配置）
    ./shell-noctalia.nix # Noctalia 壁纸目录播种（osConfig.desktop.shell == "noctalia" 时生效）
  ];
}