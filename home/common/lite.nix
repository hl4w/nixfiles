{ pkgs, config, ... }:

# Demo / 体验者精简版 —— 跳过开发工具链和非必需功能以加速部署
#
# 与 home/common/default.nix 对比，砍掉:
#   - dev-lsp.nix           (rustc+llvm+clangd+go+pyright+nil 共 ~1.2GB closure)
#   - editor.nix            (neovim + treesitter + 插件 ~300MB)
#   - pywal.nix             (壁纸取色 oneshot 服务 ~50MB)
#   - wallpaper-watcher.nix (壁纸变化监听脚本 —— 依赖 pywal 的 rasi 生成)
#   - input-method.nix      (Catppuccin classicui 主题配置 —— 系统层已关 enableInputMethod)
#
# 保留 (Hyprland 桌面基本可用所需):
#   shell.nix / fastfetch.nix / rofi.nix / cli.nix / git.nix

{
  home.stateVersion = "26.05";

  imports = [
    ./shell.nix
    ./fastfetch.nix
    ./rofi.nix
    ./cli.nix
    ./git.nix
    ./shell-noctalia.nix   # 壁纸目录播种（osConfig.desktop.shell == "noctalia" 时生效）
  ];
}
