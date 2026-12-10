# 桌面环境共享 options —— 用于 HM sharedModules 注册
# 与 desktop.nix 内联的同名 options.desktop = { windowManager, shell } 分开：
#   - 本文件只注册在 HM sharedModules → HM 模块（home/common/*.nix）可读 config.desktop.*
#   - desktop.nix 内联的注册在 NixOS 模块链 → NixOS 模块（modules/desktops/*.nix）可读
# 两个系统各自独立的模块系统，同名 option 不会跨系统 merge，enum 类型 simpleMerge 不崩。
{ lib, ... }:

{
  options.desktop = {
    windowManager = lib.mkOption {
      type = lib.types.enum [ "hyprland" "niri" ];
      default = "hyprland";
      description = "选择窗口管理器";
    };

    shell = lib.mkOption {
      type = lib.types.enum [ "dms" "noctalia" ];
      default = "dms";
      description = "选择桌面 shell";
    };
  };
}
