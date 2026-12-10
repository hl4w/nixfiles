# 桌面环境共享 options —— 用于 HM sharedModules 注册
# 与 desktop.nix 内联的同名 options.desktop = { windowManager, shell } 分开：
#   - 本文件只注册在 HM sharedModules → HM 模块（home/common/*.nix）可读 config.desktop.*
#   - desktop.nix 内联的注册在 NixOS 模块链 → NixOS 模块（modules/desktops/*.nix）可读
# 两个系统各自独立的模块系统，同名 option 不会跨系统 merge。
# 注意：HM 模块系统的 lib.types 是子集，没有完整 NixOS 的类型集。
#   - 不用 lib.types.enum（HM 里可能没有）→ 不传 type，让 Nix 从 default 自动推断
#   - 这样也避免了 lib.types.attrs 对子 key 递归导致的 head() 崩溃
{ lib, ... }:

{
  options.desktop = {
    windowManager = lib.mkOption {
      default = "hyprland";
      description = "选择窗口管理器（hyprland / niri）";
    };

    shell = lib.mkOption {
      default = "dms";
      description = "选择桌面 shell（dms / noctalia）";
    };
  };
}
