# Home Manager 用户配置 - Demo 主机（Niri + Noctalia）
# Demo 精简目标: 最快看到 Niri + Noctalia 桌面体验，重包全部砍掉以加速部署
#   - 用 home/common/lite.nix 替代 home/common/default.nix
#     → 跳过 dev-lsp (rustc/llvm/clangd/go/pyright ~1.2GB)
#     → 跳过 editor (neovim+treesitter ~300MB)
#     → 跳过 pywal + wallpaper-watcher（系统层 desktop.wallpaperColor 同样关闭）
#     → 跳过 input-method（那份是 WowType 的 HM profile；demo 用系统层 pinyin 档）
#   - cli.nix 在 demo 上只留基线段：devTools.enable = false
#     → 无 yazi / dust / duf / tokei / hyperfine / procs / home-manager CLI
#   - apps.nix 从未 import → 无 firefox / vlc / keepassxc / evince / loupe
#   - demo/configuration.nix 已关 Docker、docker 组、蓝牙与电源面板
{ pkgs, lib, config, ... }:

{
  imports = [
    ../common/lite.nix
    ../common/theme-gtk.nix
    ../common/niri.nix
  ];

  # Git 覆盖默认值（home/common/git.nix 用了 mkDefault）
  programs.git.settings.user.name = lib.mkForce "Demo User";
  programs.git.settings.user.email = lib.mkForce "demo@example.com";

  # Niri 绑定推导：demo 没装 firefox，editor 默认已是 null，
  # 因此这两个 bind 在生成阶段直接跳过（不留死键）；
  # 终端 / 文件管理器 / 启动器 / 电源菜单照常
  niri.apps = {
    browser = null;
  };

  # VM 的显示连接器（QEMU virtio-gpu / VMware SVGA 均为 Virtual-1）
  # 名字不一致时用 `niri msg outputs` 查；不匹配的 output 块会被 niri 忽略
  niri.outputName = "Virtual-1";

  # Demo 最小应用集：终端 + 启动器 + 文件管理器
  # 砍掉 firefox / evince / loupe / vlc — 完整 ~1.5GB+ closure
  home.packages = with pkgs; [
    foot   # 默认终端（Niri 快捷键绑定需要）
    rofi   # 启动器 / 窗口切换
    nemo   # 文件管理器
  ];
}
