# SDDM 显示管理器配置模块
# Simple Desktop Display Manager - 现代化 Qt 显示管理器
# 仅支持 Wayland 显示服务器，使用 Xwayland 兼容 X 应用
#
# 注意：此文件专门用于 SDDM 配置
# 未来如需添加其他显示管理器（如 LightDM、GDM），请创建独立模块：
# - lightdm.nix
# - gdm.nix
#
# 登录界面的主题/壁纸/字体在本模块内配置（unified-theme.nix 负责 Qt/GTK/环境变量）
{ pkgs, lib, config, ... }:

let
  cfg = config.desktop;
  sddmCfg = config.desktop.sddm;

  # sddm-astronaut 主题包定制
  #
  # 只用包自身的 override（README 的 NixOS 用法），不复制 /nix/store 里的主题目录：
  #   - embeddedTheme → 改 metadata.desktop 里的 ConfigFile=Themes/<变体>.conf
  #   - themeConfig   → 生成 Themes/<变体>.conf.user（同目录的覆盖文件）
  # 两者都是「覆盖」语义：conf.user 只覆盖显式给出的键，其余键沿用变体自带的
  # astronaut.conf / black_hole.conf 等，不需要 sed 或 patch 原文件。
  #
  # 注意: SDDM 选项里没有 themeConfig（那是包参数，不是 services.displayManager.sddm 的
  #       option），26.05 的 sddm 模块只有 enable/package/theme/settings/extraPackages/
  #       enableHidpi/autoNumlock/wayland.*/autoLogin.*。
  sddmTheme = pkgs.sddm-astronaut.override {
    embeddedTheme = sddmCfg.variant;
    themeConfig = {
      # 系统字体在 modules/system/fonts.nix 里装的是 Noto Sans；
      # 主题默认值 "Open Sans" 本仓库未安装，会静默回落到 fontconfig 默认字体
      Font = "Noto Sans";
      FontSize = toString sddmCfg.fontSize;

      # Background 是 store 里的绝对路径：QML Image.source 接受绝对路径，
      # 不需要把图片复制进主题的 Backgrounds/ 目录。
      # 这里是静态引用，不会跟随运行时换壁纸（与 pywal / ~/.wallpapers 的联动留到下一轮）
      Background = toString sddmCfg.background;
      # 亮色壁纸（雪山长城）配白色文字，需要压暗才可读
      DimBackground = "0.5";
    };
  };
in
{
  # SDDM 登录界面的可调项（host configuration.nix 可覆盖）
  options.desktop.sddm = {
    variant = lib.mkOption {
      type = lib.types.enum [
        "astronaut"
        "black_hole"
        "cyberpunk"
        "hyprland_kath"
        "jake_the_dog"
        "japanese_aesthetic"
        "pixel_sakura"
        "pixel_sakura_static"
        "post-apocalyptic_hacker"
        "purple_leaves"
      ];
      default = "astronaut";
      description = "sddm-astronaut 主题变体（对应主题包 Themes/<variant>.conf）";
    };

    background = lib.mkOption {
      type = lib.types.path;
      default = ./../../wallpapers/default.jpg;
      description = "登录界面背景壁纸（静态引用，不随运行时壁纸变化）";
    };

    fontSize = lib.mkOption {
      type = lib.types.int;
      default = 14;
      description = "登录界面字号（pt）";
    };
  };

  # 注意: 顶层已经出现 options，配置项必须全部收进显式 config 属性，
  #       否则模块系统会报 "has an unsupported attribute 'environment'"
  config = {
    # 禁用完整的 X11 服务器（使用 Xwayland 兼容 X 应用）
    services.xserver.enable = false;

    # 启用显示管理器
    # 注意: NixOS 选项路径为 services.displayManager（驼峰命名）
    #       display-manager 含连字符，不是合法的 Nix 标识符，会导致解析错误
    services.displayManager = {
      enable = true;
      # 默认会话根据窗口管理器选择动态设置
      defaultSession = lib.mkDefault (
        if cfg.windowManager == "hyprland" then "hyprland"
        else if cfg.windowManager == "niri" then "niri"
        else "hyprland"
      );
    };

    # SDDM 配置 - Simple Desktop Display Manager
    # 注意: SDDM 选项路径为 services.displayManager.sddm，
    #       services.sddm 在 NixOS 中不存在，会导致求值失败
    services.displayManager.sddm = {
      enable = true;                    # 启用 SDDM
      wayland.enable = true;            # 以 Wayland 方式运行 greeter
      package = pkgs.kdePackages.sddm;  # 使用 Qt6 版本的 SDDM（NixOS 26.05）

      # 用绝对路径指向定制后的主题，避免依赖 share/sddm/themes/ 下的同名目录
      theme = "${sddmTheme}/share/sddm/themes/sddm-astronaut-theme";

      # extraPackages 注入到 SDDM greeter 的 Qt/QML 运行时环境
      # 按 NixOS Wiki（SDDM Themes）：主题包除了 systemPackages 也要放进 extraPackages，
      # 否则 greeter 环境里找不到主题依赖的 QML 模块/资源
      extraPackages = with pkgs.kdePackages; [
        sddmTheme
        qtmultimedia      # QML QtMultimedia（sddm-astronaut 硬依赖）
        qtsvg              # SVG 图标/图片渲染
        qtvirtualkeyboard  # 虚拟键盘支持
      ];

      # 登录界面默认开启小键盘
      autoNumlock = true;

      # [Theme] 段（与模块默认值 recursiveUpdate 合并，不会覆盖 Current/ThemeDir）
      settings.Theme = {
        # HiDPI 屏幕上光标过小的常见修法
        CursorTheme = "Adwaita";
        CursorSize = 32;
        # 头像扫描会遍历家目录（慢，且 NFS/大目录更明显）；主题本身也不显示头像
        EnableAvatars = false;
      };
    };

    # 主题包 —— 保留在 systemPackages 里，让 /run/current-system/sw/share/sddm/themes/
    # 下也有同名目录，便于 sddm-greeter-qt6 --test-mode 直接预览
    environment.systemPackages = [
      sddmTheme
    ];
  };
}
