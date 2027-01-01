# Hyprland 系统级配置（NixOS 26.05 的 programs.hyprland）
#
# 详细配置（settings/keybinds 等）在 Home Manager 的 wayland.windowManager.hyprland
# （见 home/common/hyprland.nix）。
#
# Hyprland 0.55 (NixOS 26.05) 变更: 默认配置语言从 hyprlang 换成 Lua；
# Xwayland 改为独立声明（见下方 xwayland.enable）。参考: wiki.nixos.org/wiki/Hyprland
{ pkgs, lib, config, ... }:

{
  # lib.mkIf 放在 config 块内部（而非模块顶层），否则与 desktop.nix 形成循环依赖：
  # desktop.nix 无条件导入本模块，模块顶层若用 config.desktop.windowManager 做条件判断，
  # 会触发 config thunk 求值 → 合并所有模块的 config → 再次回到这里
  config = lib.mkIf (config.desktop.windowManager == "hyprland") {
    programs.hyprland = {
      enable = true;
      package = pkgs.hyprland;
      xwayland.enable = true;
      withUWSM = false;               # 不用 UWSM，直接由 SDDM 启动
    };

    # 仅系统级必需的包；用户级包在 home/common/apps.nix
    environment.systemPackages = with pkgs; [
      xdg-desktop-portal-hyprland
      hyprpaper               # 壁纸工具
      hyprpicker              # 颜色拾取
    ];
  };
}
