# Niri 窗口管理器 - Home Manager 配置
#
# Home Manager release-26.05 没有 wayland.windowManager.niri 模块
# （modules/services/window-managers/ 目录下无 niri.nix），
# 因此改用 xdg.configFile 直接生成 ~/.config/niri/config.kdl（KDL 格式）。
#
# KDL 文本由 home/common/niri-config.nix 生成：HM 与 flake checks 里的
# niri validate 校验同一份文本，不会出现「校验的是手抄副本」的情况。
#
# 系统级配置（安装包、桌面会话、portal）在 modules/desktops/niri.nix，
# 通过 programs.niri.enable = true 管理。
#
# 本文件只负责向生成器传值：
#   - 配色：跨层共享的 desktop.accentHex / desktop.inactiveHex
#     （types.str 标量，不经过 attrs merge，不会触发历史上那次
#      "expected a list but found a string" 崩溃）
#   - 应用命令：niri.apps，null = 生成阶段跳过对应 bind
#     （主机按实际安装情况自行开关，例如没装 firefox 的主机把 browser 设 null）
#   - polkit 代理：按 desktop.polkitAgent 推导，也可显式覆盖
#   - 输入法：i18n.inputMethod 启用 fcitx5 时自动 spawn-at-startup
#   - 显示器：niri.outputName / outputScale
#   - 外观：niri.cornerRadius（窗口圆角）/ focusRingWidth / borderWidth
{ pkgs, lib, osConfig, config, ... }:

let
  cfg = config.niri;

  kdl = import ./niri-config.nix {
    inherit lib;
    accentHex = osConfig.desktop.accentHex;
    inactiveHex = osConfig.desktop.inactiveHex;
    apps = cfg.apps;
    inherit (cfg) polkitAgent outputName outputScale cornerRadius focusRingWidth borderWidth
      focusFollowsMouse focusFollowsMouseMaxScroll;
    inherit imeArgs;
  };

  # 输入法自启参数：与 NixOS 层 i18n.inputMethod 同源，不额外加开关。
  # niri 不跑 XDG autostart，缺了这一行 fcitx5 不会启动（Ctrl+Space 无效）。
  imeArgs =
    if osConfig.i18n.inputMethod.enable && osConfig.i18n.inputMethod.type == "fcitx5"
    then [ "fcitx5" "-d" ]
    else null;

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
      launcherBackend = lib.mkOption {
        type = lib.types.enum [ "rofi" "anyrun" ];
        default = "anyrun";
        description = ''
          启动器后端（Mod+Space）："anyrun"（默认，条目带一行说明）或 "rofi"。
          只影响 niri.apps.launcher 的默认值；显式设置 niri.apps.launcher
          时以 launcher 为准。anyrun 的包与配置在 home/common/anyrun.nix，
          rofi 的主题在 home/common/rofi/config.rasi —— 两者都不删，
          想回退只需把本项设为 "rofi"（或显式写 launcher 命令）。
          注意：走 home/common/lite.nix 的精简主机也 import 了 anyrun.nix，
          否则会出现「后端是 anyrun 但 PATH 里没有 anyrun」的静默失败。
        '';
      };
      launcher = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        # -p / -mesg 的参数用单引号包裹：spawn-sh 走 sh -c，单引号在
        # niri-config.nix 生成的 KDL 双引号字符串里合法，且中文参数不会被
        # rofi 的 argv 解析拆开。窗口宽高与行数放在主题里（window.width /
        # listview.lines），这里不重复，避免两处数值打架。
        # anyrun 后端不需要这些参数：尺寸/边距在 ~/.config/anyrun/config.ron
        # 与 style.css 里，键位在 config.ron 的 keybinds 里。
        default =
          if config.niri.apps.launcherBackend == "anyrun"
          then "anyrun"
          else "rofi -show drun -replace -i -p '搜索' -mesg 'Enter 启动 · Esc 取消'";
        description = "启动器命令（Mod+Space）；null = 不生成该绑定";
      };
      browser = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "firefox";
        description = "浏览器命令（Mod+B）；主机没装浏览器时设为 null";
      };
      editor = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          编辑器命令（Mod+C）。默认不绑定：编辑器是终端程序，需要主机显式写
          "foot -e nvim" 之类的「终端 + 命令」形式；null = 不生成该绑定
        '';
      };
      powerMenu = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "powermenu";
        description = "电源菜单命令（Mod+P，来自 home/common/rofi.nix）；null = 不生成该绑定";
      };
      lock = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = osConfig.desktop.lockCommand;
        description = ''
          锁屏命令（Mod+Escape）。默认取系统选项 desktop.lockCommand
          （按 desktop.shell 派生：noctalia → `noctalia-shell ipc call lockScreen lock`，
          dms → `dms ipc call lock lock`）；null = 不生成该绑定
        '';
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

    cornerRadius = lib.mkOption {
      type = lib.types.float;
      default = 12.0;
      description = ''
        窗口圆角半径（px），生成
        window-rule { geometry-corner-radius …; clip-to-geometry true; }。
        geometry-corner-radius 自 niri 0.1.6 起支持（当前 niri 锁定 26.04）。
        0 = 直角（整条规则不生成）。
      '';
    };

    focusRingWidth = lib.mkOption {
      type = lib.types.float;
      default = 1.0;
      description = "聚焦环宽度（px），只在窗口聚焦时显示";
    };

    borderWidth = lib.mkOption {
      type = lib.types.float;
      default = 1.0;
      description = "常驻边框宽度（px），所有窗口始终可见";
    };

    focusFollowsMouse = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        鼠标悬停即切换焦点（生成 input { focus-follows-mouse …; }）。
        开启后不需要先点击，键盘输入直接进入鼠标下的窗口；多显示器时
        output 也会跟着鼠标切换。默认关闭，保持既有主机行为不变。

        niri 的语义只有「开/关」，"为聚焦而滚动视口"的幅度由
        focusFollowsMouseMaxScroll 单独控制 —— 与 Hyprland 的
        followMouse（0~3 档位）不是同一套模型，两者不做合并。
      '';
      example = true;
    };

    focusFollowsMouseMaxScroll = lib.mkOption {
      type = lib.types.str;
      default = "0%";
      description = ''
        允许"为聚焦而滚动视口"的最大比例，仅在 focusFollowsMouse = true 时生效。
        "0%"（默认）= 只聚焦当前已可见的窗口；"10%" = 允许小幅滚动后再聚焦。
      '';
      example = "10%";
    };
  };

  config = {
    xdg.configFile."niri/config.kdl".text = kdl;

    # screenshot-path 指向 ~/Pictures/Screenshots，niri 不会自动创建该目录
    home.activation.niriScreenshotDir =
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        mkdir -p "$HOME/Pictures/Screenshots"
      '';
  };
}
