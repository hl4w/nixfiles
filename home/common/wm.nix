# 窗口管理器的 Home Manager 入口 —— 按 osConfig 派生 import
#
# 为什么需要这一层：
#   WM 的选择本来就只有一个事实来源 —— 主机 configuration.nix 里的
#   desktop.windowManager。但 HM 侧需要的不是「一个值」，而是「import 哪几个文件」
#   （niri.nix + theme-niri.nix，或 hyprland.nix + theme-hyprland.nix）。
#   早期 install_cn.sh 把这件事也写进了 home/hosts/<host>.nix 的 imports 列表，
#   于是同一个事实有了第二个副本；两边不一致时不会报任何错，只在登录后表现为
#   「某个配置文件根本没生成」—— 这类故障定位成本极高。
#
#   本文件把「选哪个 WM」重新收敛回 osConfig，主机配置里只保留 option。
#
# 不要重复导入：同一台主机不要再顺手 import wm.nix 与 niri.nix / hyprland.nix
#   单体，重复导入同一模块会触发 option 重复声明。
#
# 用 lib.optional 而不是 lib.mkIf：imports 里放路径列表是最保守的写法，
#   不依赖模块系统对 _type = "if" 的 import 处理。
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
