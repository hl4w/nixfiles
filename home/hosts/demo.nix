# Home Manager 用户配置 - Demo 主机（Niri + Noctalia）
# Demo 精简目标: 最快看到 Niri + Noctalia 桌面体验，重包全部砍掉以加速部署
#   - 用 home/common/lite.nix 替代 home/common/default.nix
#     → 跳过 dev-lsp (rustc/llvm/clangd/go/pyright ~1.2GB)
#     → 跳过 editor.nix 的 Neovim 插件集（treesitter/LSP 配置）
#       （本文件仍装裸 neovim，供 Mod+C 用；Hyprland 主机对应 SUPER+C）
#     → 跳过 pywal + wallpaper-watcher（系统层 desktop.wallpaperColor 同样关闭）
#     → 跳过 input-method（那份是 WowType 的 HM profile；demo 走 en_US 默认值，
#       系统层输入法本就是关的，HM 侧也没有可写的 profile）
#   - cli.nix 在 demo 上只留基线段：devTools.enable = false
#     → 无 yazi / dust / duf / tokei / hyperfine / procs / home-manager CLI
#   - apps.nix 从未 import → 无 vlc / keepassxc / evince / loupe 等重包
#     （firefox 由本文件单独装，只为满足 niri 的 Mod+B）
#   - demo/configuration.nix 已关 Docker、docker 组、蓝牙与电源面板
{ pkgs, lib, config, ... }:

{
  imports = [
    ../common/lite.nix
    ../common/theme-gtk.nix
    # WM 的 HM 配置不再在这里硬编码：
    # wm.nix 读 osConfig.desktop.windowManager（本主机 configuration.nix 设为 "niri"），
    # 派生 niri.nix + theme-niri.nix 的 import —— 单一事实来源在 NixOS option 上。
    ../common/wm.nix
  ];

  # Git 覆盖默认值（home/common/git.nix 用了 mkDefault）
  programs.git.settings.user.name = lib.mkForce "Demo User";
  programs.git.settings.user.email = lib.mkForce "demo@example.com";

  # Niri 应用绑定：Mod+B / Mod+C 恢复成实际可用的命令
  # editor 是终端程序，必须由终端包一层拉起 —— foot 的用法是
  #   foot [OPTIONS] <command>
  # 且 foot 明确「忽略 -e，只作 xterm -e 兼容」，所以 `foot -e nvim` 等价于
  # `foot nvim`；Hyprland 侧同理（hl.dsp.exec_cmd 走 sh，用 "foot -e nvim" 即可）
  niri.apps = {
    browser = "firefox";
    editor = "foot -e nvim";
    # 启动器走默认后端（anyrun，条目带一行说明）；这里不再显式写
    # launcherBackend，避免与全局默认值重复、改默认时出现隐性偏差。
    # 想回退 rofi：除了 launcherBackend = "rofi"，还得自己装 rofi 包 ——
    # demo 的 home.packages 不含它（正式主机由 home/common/apps.nix 安装）。
    # 不装图形文件管理器：Mod+E 不生成绑定（null 时 appBind 跳过该行），文件浏览用终端
    fileManager = null;
  };

  # VM 的显示连接器（QEMU virtio-gpu / VMware SVGA 均为 Virtual-1）
  # 名字不一致时用 `niri msg outputs` 查；不匹配的 output 块会被 niri 忽略
  niri.outputName = "Virtual-1";

  # 悬停即聚焦：鼠标移到窗口上，键盘输入直接进该窗口，不需要先点一下。
  # 默认值是 false（见 home/common/niri.nix），这里显式打开；关掉只需删掉本行。
  # max-scroll-amount 保持默认 "0%"，即只聚焦已可见窗口，鼠标蹭到边缘不会拉走视口。
  niri.focusFollowsMouse = true;

  # Hyprland 侧没有对应行：demo 的 desktop.windowManager = "niri"，wm.nix 不会
  # import home/common/hyprland.nix，因此 hyprland.followMouse 这个 option 并不存在，
  # 写在这里会直接报 "option does not exist"。
  # 将来第一台 hyprland 主机（或临时把 demo 切成 hyprland）照抄这一行即可：
  #   hyprland.followMouse = 1;

  # Demo 最小应用集：浏览器 + 编辑器
  # 终端由 home/common/foot.nix 提供；启动器（anyrun）由 home/common/anyrun.nix 提供；
  # 电源菜单没有独立快捷键了，只能在启动器里搜「锁屏 / 重启」（power-*.desktop）
  # 仍不装 vlc / keepassxc / evince / loupe（完整 ~1.5GB+ closure）
  home.packages = with pkgs; [
    firefox   # Mod+B（未做任何 profile 预配置，保持上游默认）
    neovim    # Mod+C（裸包，不带 treesitter/LSP 插件集）
  ];
}
