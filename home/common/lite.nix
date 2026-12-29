{ pkgs, config, ... }:

# Demo / 体验者精简版 —— 跳过开发工具链和非必需功能以加速部署
#
# 与 home/common/default.nix 对比，砍掉:
#   - dev-lsp.nix           (rustc+llvm+clangd+go+pyright+nil 共 ~1.2GB closure)
#   - editor.nix            (neovim + treesitter + 插件 ~300MB)
#   - pywal.nix             (壁纸取色 oneshot 服务 ~50MB)
#   - wallpaper-watcher.nix (壁纸变化监听脚本 —— 依赖 pywal 的 rasi 生成)
#   - input-method.nix      (WowType 的 HM profile + classicui 主题 —— demo 默认
#                            不启用输入法；即便手动开启输入法并选 pinyin 档，默认
#                            引擎由系统层写 /etc/xdg/fcitx5/profile，不需要用户级 profile)
#
# 保留 (Niri + Noctalia 桌面基本可用所需):
#   shell.nix / fastfetch.nix / rofi.nix / anyrun.nix / cli.nix / git.nix
#   foot.nix (foot 终端 + programs.foot.settings，配色取自 desktop.accentHex)
#   cli.nix / shell.nix 会按系统层开关裁剪，demo 上 devTools 与取色链路都是关的

{
  home.stateVersion = "26.05";

  imports = [
    ./shell.nix
    ./fastfetch.nix
    ./rofi.nix
    ./anyrun.nix           # 启动器默认是 anyrun（niri.apps.launcherBackend），精简版也必须装
    ./cli.nix
    ./git.nix
    ./foot.nix             # foot 终端配置（含 foot 包本身；配色取自 desktop.accentHex）
    ./shell-noctalia.nix   # 壁纸目录播种（osConfig.desktop.shell == "noctalia" 时生效）
  ];
}
