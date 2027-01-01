{ pkgs, config, ... }:

# Demo / 体验者精简版 —— 跳过开发工具链和非必需功能以加速部署
#
# 与 home/common/default.nix 相比砍掉:
#   - dev-lsp.nix           (rustc+llvm+clangd+go+pyright+nil 共 ~1.2GB closure)
#   - editor.nix            (neovim + treesitter + 插件 ~300MB)
#   - pywal.nix             (壁纸取色 oneshot 服务 ~50MB)
#   - wallpaper-watcher.nix (依赖 pywal 的配色缓存)
#   - input-method.nix      (WowType 的 HM profile + classicui 主题；demo 默认不开
#                            输入法，这份配置用不到。手动开输入法的主机必须改用
#                            home/common/default.nix，否则没有 profile)
#
# 保留 Niri + Noctalia 桌面基本可用所需:
#   shell.nix / fastfetch.nix / anyrun.nix / cli.nix / git.nix
#   foot.nix (foot 终端 + programs.foot.settings，配色取自 desktop.accentHex)
#   cli.nix / shell.nix 会按系统层开关裁剪，demo 上 devTools 与取色链路都是关的

{
  home.stateVersion = "26.05";

  imports = [
    ./shell.nix
    ./fastfetch.nix
    ./anyrun.nix           # 启动器在这里（anyrun 默认后端），精简版也必须装
    ./cli.nix
    ./git.nix
    ./foot.nix             # foot 终端配置（含 foot 包本身；配色取自 desktop.accentHex）
    ./shell-noctalia.nix   # 壁纸目录播种（osConfig.desktop.shell == "noctalia" 时生效）
  ];
}
