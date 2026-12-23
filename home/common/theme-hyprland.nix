# Hyprland 窗口配色主题（Home Manager 用户级）
#
# 边框配色来自跨层共享的 NixOS option（desktop.accentHex / desktop.inactiveHex，
# 见 modules/desktops/theme-options.nix）。
#
# 现在可以安全读取 option 的原因：
#   历史实现把 colors 做成 lib.types.attrs，触发过：
#     error: expected a list but found a string: "#3584e4"
#     at lib/attrsets.nix:1717 (head builtin during filterAttrsByKey)
#   根因是 26.05 的 attrs merge 对子 key 递归 filterAttrsByKey，遇到字符串时把它
#   传给 head() 导致崩溃。
#   现在改为 types.str 标量类型，不存在 attrs merge 路径，不会再崩。
#
# Hyprland 0.55 使用 Lua 配置，边框颜色不带 # 直接写 hex 值。
# 本文件须由已导入 hyprland.nix 的主机显式导入（HM 的 wayland.windowManager.hyprland
# 模块必须先加载）。
{ osConfig, ... }:

let
  accentHex   = osConfig.desktop.accentHex;
  inactiveHex = osConfig.desktop.inactiveHex;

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
