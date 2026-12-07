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
    theme = "astronaut";              # sddm-astronaut 主题（现代极简风格）
  };

  # SDDM 主题包 —— 必须安装到 systemPackages 让 SDDM 能在
  # /run/current-system/sw/share/sddm/themes/astronaut/ 找到它
  #
  # 为什么 breeze 不可用：
  #   pkgs.kdePackages.breeze 是 Plasma Style 包（安装到 share/plasma/plasmastyles/），
  #   不是 SDDM 主题（需要 share/sddm/themes/<name>/）。
  #   只有 pkgs.kdePackages.plasma-desktop 包含 SDDM breeze 主题文件，
  #   但它会拉入整个 Plasma 桌面，closure 膨胀严重。
  #   sddm-astronaut 是专为 SDDM 设计的 Qt6 原生主题，独立无 Plasma 依赖。
  environment.systemPackages = [
    pkgs.sddm-astronaut
  ];
}
