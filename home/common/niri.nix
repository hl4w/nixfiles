# Niri 窗口管理器 - Home Manager 配置
#
# 注意: Home Manager release-26.05 没有 wayland.windowManager.niri 模块
#       （modules/services/window-managers/ 目录下无 niri.nix），
#       因此改用 xdg.configFile 直接生成 ~/.config/niri/config.kdl（KDL 格式）。
#
# KDL 文本由 home/common/niri-config.nix 生成：HM 和 flake checks 里的
# niri validate 校验同一份文本，避免出现「校验的是手抄副本」。
#
# 系统级配置（安装包、桌面会话、portal）在 modules/desktops/niri.nix
# 通过 programs.niri.enable = true 管理。
#
# 本文件只负责把取值喂给生成器：
#   - 配色：跨层共享的 desktop.accentHex / desktop.inactiveHex
#     （types.str 标量，不经过 attrs merge，不会触发历史上的
#      "expected a list but found a string" 崩溃）
#   - 应用命令：niri.apps，null = 生成阶段跳过对应 bind（demo 砍 firefox/codium）
#   - polkit 代理：按 desktop.polkitAgent 推导，也可显式覆盖
#   - 显示器：niri.outputName / outputScale
{ pkgs, lib, osConfig, config, ... }:

let
  cfg = config.niri;

  kdl = import ./niri-config.nix {
    inherit lib;
    accentHex = osConfig.desktop.accentHex;
    inactiveHex = osConfig.desktop.inactiveHex;
    apps = cfg.apps;
    inherit (cfg) polkitAgent outputName outputScale;
  };

  # polkit 认证代理路径（对应的包由 modules/desktops/desktop.nix 安装）
  defaultPolkitAgent =
    if osConfig.desktop.polkitAgent == "kde"
    then "${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1"
    else "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent";
in
{
  options.niri = {
    apps = {
      terminal = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "foot";
        description = "终端命令（Mod+Return）；null = 不生成该绑定";
      };
      fileManager = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "nemo";
        description = "文件管理器命令（Mod+E）；null = 不生成该绑定";
      };
      launcher = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "rofi -show drun -replace -i";
        description = "启动器命令（Mod+Space）；null = 不生成该绑定";
      };
      browser = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "firefox";
        description = "浏览器命令（Mod+B）；demo 未安装 firefox，设为 null";
      };
      editor = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "codium";
        description = "编辑器命令（Mod+C）；demo 未安装 codium，设为 null";
      };
      powerMenu = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "powermenu";
        description = "电源菜单命令（Mod+P，来自 home/common/rofi.nix）；null = 不生成该绑定";
      };
    };

    polkitAgent = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = defaultPolkitAgent;
      description = "polkit 认证代理的可执行路径；null = niri 不启动它";
    };

    outputName = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "output 块匹配的连接器名（niri msg outputs 查看）；null = 不生成 output 块";
    };

    outputScale = lib.mkOption {
      type = lib.types.float;
      default = 1.0;
      description = "output 块的缩放倍率（仅在 outputName 非 null 时生效）";
    };
  };

  config = {
    xdg.configFile."niri/config.kdl".text = kdl;

    # screenshot-path 指向 ~/Pictures/Screenshots，niri 不会自动建目录
    home.activation.niriScreenshotDir =
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        mkdir -p "$HOME/Pictures/Screenshots"
      '';
  };
}
