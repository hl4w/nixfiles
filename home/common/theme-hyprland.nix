# Hyprland 窗口配色主题（Home Manager 用户级）
#
# 边框色来自跨层共享的 NixOS option（desktop.accentHex / desktop.inactiveHex，
# 见 modules/desktops/theme-options.nix）。
#
# 这两个 option 必须保持 types.str 标量，不要改回 attrs：
#   早先做成 lib.types.attrs 时触发过
#     error: expected a list but found a string: "#3584e4"
#     at lib/attrsets.nix:1717 (head builtin during filterAttrsByKey)
#   26.05 的 attrs merge 会对子 key 递归 filterAttrsByKey，遇到字符串就送进 head()。
#
# Hyprland 0.55 使用 Lua 配置，边框颜色不带 # 直接写 hex。
# 本文件须由已导入 hyprland.nix 的主机显式导入
# （HM 的 wayland.windowManager.hyprland 模块必须先加载）。
{ osConfig, ... }:

let
  accentHex   = osConfig.desktop.accentHex;
  inactiveHex = osConfig.desktop.inactiveHex;

  # Nix 字符串不是字符列表，不能用 builtins.tail（它给 list 用），
  # 用 substring 1 6 "#3584e4" → "3584e4"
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
