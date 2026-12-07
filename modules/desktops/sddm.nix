# SDDM 显示管理器配置模块
# Simple Desktop Display Manager - 现代化 Qt 显示管理器
# 仅支持 Wayland 显示服务器，使用 Xwayland 兼容 X 应用
#
# 注意：此文件专门用于 SDDM 配置
# 未来如需添加其他显示管理器（如 LightDM、GDM），请创建独立模块：
# - lightdm.nix
# - gdm.nix
#
# 主题配置由 unified-theme.nix 统一管理
{ pkgs, lib, config, ... }:

let
  cfg = config.desktop;
in
{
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
    # theme 名必须与主题包在 share/sddm/themes/ 下的子目录名一致。
    # nixpkgs.sddm-astronaut 安装到 share/sddm/themes/sddm-astronaut-theme/
    # 所以这里是 "sddm-astronaut-theme"，不是包名 "sddm-astronaut"。
    theme = "sddm-astronaut-theme";

    # extraPackages 注入到 SDDM greeter 的 Qt/QML 运行时环境。
    # sddm-astronaut 的 Main.qml 里 import QtMultimedia，必须显式提供 QML 模块。
    extraPackages = with pkgs.kdePackages; [
      qtmultimedia      # QML QtMultimedia（sddm-astronaut 硬依赖）
      qtsvg              # SVG 图标/图片渲染
      qtvirtualkeyboard  # 虚拟键盘支持
    ];
  };

  # SDDM 主题包 —— 必须在 systemPackages 中，让 SDDM 能在
  # /run/current-system/sw/share/sddm/themes/sddm-astronaut-theme/ 找到主题目录
  #
  # 为什么不用 breeze：
  #   pkgs.kdePackages.breeze 是 Plasma Style（share/plasma/plasmastyles/），
  #   不是 SDDM 主题（需要 share/sddm/themes/<name>/）。
  #   只有 pkgs.kdePackages.plasma-desktop 包含 SDDM breeze 主题文件，
  #   但它拉入整个 Plasma 桌面，closure 膨胀严重。
  environment.systemPackages = [
    pkgs.sddm-astronaut
  ];
}
