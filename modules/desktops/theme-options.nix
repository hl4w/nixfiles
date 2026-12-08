# 主题相关的 NixOS options
#
# 本文件只定义 options，不写任何 config。
# 被 modules/desktops/unified-theme.nix 导入（NixOS 系统级模块链）。
#
# 注意: colors（边框配色）已硬编码在 HM 模块里（theme-hyprland.nix / niri.nix），
#   不再作为 NixOS option。原因是 nixpkgs 26.05 的 lib.types.attrs merge 函数
#   对子 key 递归 filterAttrsByKey 时把字符串值传给 head() → 崩溃:
#     "expected a list but found a string: '#3584e4'"
#   没有 option = 没有 merge = 100% 不会崩。
{ lib, ... }:

{
  options.desktop.unified-theme = {
    themeMode = lib.mkOption {
      type = lib.types.enum [ "dark" "light" "auto" ];
      default = "auto";
      description = "主题模式：dark（深色）、light（浅色）、auto（自动根据时间切换）";
    };
    dayStart = lib.mkOption {
      type = lib.types.int;
      default = 6;
      description = "白天开始时间（小时），用于自动模式判断";
    };
    nightStart = lib.mkOption {
      type = lib.types.int;
      default = 18;
      description = "夜晚开始时间（小时），用于自动模式判断";
    };
  };
}
