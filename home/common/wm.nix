# 窗口管理器的 Home Manager 入口 —— 按 osConfig 派生 import
#
# WM 只有一个事实来源：主机 configuration.nix 里的 desktop.windowManager。
# 不要把这个选择再抄进 home/hosts/<host>.nix 的 imports —— 两份副本不一致时
# 不会报错，只表现为「某个配置文件根本没生成」，定位成本极高。
#
# 不要重复导入：同一台主机不要再顺手 import wm.nix 与 niri.nix / hyprland.nix
# 单体，重复导入同一模块会触发 option 重复声明。
#
# 用 lib.optional 而不是 lib.mkIf：imports 里放路径列表是最保守的写法，
# 不依赖模块系统对 _type = "if" 的 import 处理。
{ osConfig, lib, ... }:

let
  wm = osConfig.desktop.windowManager;
in
{
  imports =
    lib.optional (wm == "niri") ./niri.nix
    ++ lib.optional (wm == "niri") ./theme-niri.nix
    ++ lib.optional (wm == "hyprland") ./hyprland.nix
    ++ lib.optional (wm == "hyprland") ./theme-hyprland.nix;
}
