{ pkgs, config, ... }:

{
  # HM 状态版本：26.05 起无默认值，必须显式设置。它的作用是升级时保持向后兼容，
  # 因此升级 HM 时不要跟着改，除非已读过该版本发布说明。
  home.stateVersion = "26.05";

  imports = [
    ./shell.nix
    ./fastfetch.nix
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
