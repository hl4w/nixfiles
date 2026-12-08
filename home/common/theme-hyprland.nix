# Hyprland 窗口配色主题（Home Manager 用户级）
#
# 边框配色硬编码 Adwaita-dark accent blue #3584e4。
#
# 为什么不读 NixOS option？
#   曾多次尝试把 colors 做成 NixOS shared option，结果都触发：
#     error: expected a list but found a string: "#3584e4"
#     at lib/attrsets.nix:1717 (head builtin during filterAttrsByKey)
#   根因是 nixpkgs 26.05 的 lib.types.attrs merge 对子 key 递归 filterAttrsByKey，
#   遇到字符串值时传给 head() 崩溃。没有 option = 没有 merge = 100% 不会崩。
#
# Hyprland 0.55 使用 Lua 配置，边框颜色不带 # 直接写 hex 值。
# 必须由已导入 hyprland.nix 的主机显式导入（wayland.windowManager.hyprland HM 模块必须已加载）
{ ... }:

let
  # Adwaita-dark accent blue —— GNOME 默认强调色
  accentHex   = "#3584e4";
  inactiveHex = "#3d3d3d";

  # Hyprland 颜色格式：不带 # 的 hex（rgb(rrggbb)）
  # Nix 字符串不是字符列表，不能用 builtins.tail（它给 list 用的）。
  # 用 builtins.substring start length str —— 三个参数：
  #   substring 1 6 "#3584e4"  →  "3584e4"
  hyprActive   = builtins.substring 1 6 accentHex;
  hyprInactive = builtins.substring 1 6 inactiveHex;
in

{
  wayland.windowManager.hyprland.settings.config = {
    general = {
      col = {
        active_border   = "rgb(${hyprActive})";
        inactive_border = "rgb(${hyprInactive})";
      };
    };

    decoration = {
      rounding = 12;
      blur = {
        enabled = true;
        size = 3;
        passes = 2;
      };
      shadow = {
        enabled = true;
        range = 4;
        render_power = 3;
      };
    };
  };
}
