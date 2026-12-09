# Home Manager 用户配置 - Demo 主机
# Demo 精简目标: 最快看到 Hyprland 桌面体验，重包全部砍掉以加速部署
#   - 用 home/common-lite.nix 替代 home/common/default.nix
#     → 跳过 dev-lsp (rustc/llvm/clangd/go/pyright ~1.2GB)
#     → 跳过 editor (neovim+treesitter ~300MB)
#     → 跳过 pywal + wallpaper-watcher (~50MB)
#     → 跳过 input-method (系统层已关 enableInputMethod)
#   - apps.nix 从未 import → vscodium/vlc/firefox/keepassxc
#   - demo/configuration.nix 已关 enableInputMethod + Docker + docker 组
{ pkgs, lib, config, ... }:

{
  imports = [
    ../common/lite.nix
    ../common/theme-gtk.nix
    ../common/niri.nix
    ../common/shell-noctalia-autostart.nix
  ];

  # Git 覆盖默认值（home/common/git.nix 用了 mkDefault）
  programs.git.settings.user.name = lib.mkForce "Demo User";
  programs.git.settings.user.email = lib.mkForce "demo@example.com";

  # Demo 最小应用集：终端 + 启动器 + 文件管理器
  # 砍掉 firefox / evince / loupe / vscodium / vlc — 完整 ~1.5GB+ closure
  home.packages = with pkgs; [
    foot   # 默认终端（Niri 快捷键绑定需要）
    rofi   # 启动器 / 窗口切换
    nemo   # 文件管理器
  ];
}
