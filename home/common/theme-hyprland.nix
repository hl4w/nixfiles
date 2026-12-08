# Hyprland 窗口配色主题（Home Manager 用户级）
#
# 边框配色跟随 unified-theme.nix 的 desktop.unified-theme.colors option
# （Adwaita-dark accent blue #3584e4）。
#
# 设计原则：
#   - 读取 config.desktop.unified-theme.colors 而非硬编码颜色
#   - hyprland.nix 已在主机 imports 里排在前面，option 一定存在
#   - Home Manager 模块框架会自动深层合并同名 attrset
#
# Hyprland 0.55 使用 Lua 配置，所有 hyprlang 的 "节:子节" 选项在 Lua 中都是
# 嵌套表，最终渲染为单次 hl.config({ ... }) 调用。
#
# 必须由已导入 hyprland.nix 的主机显式导入（wayland.windowManager.hyprland HM 模块必须已加载）
#
# 注意: desktop.unified-theme.colors 是 NixOS 层定义的 option（在 theme-options.nix），
#   不在 HM 的 config 树里（sharedModules 不再注册它以避免类型冲突）。
#   通过 HM 的 specialArgs.osConfig 跨层读取——HM 源码硬编码注入 osConfig = NixOS config。
{ osConfig, ... }:

let
  colors = osConfig.desktop.unified-theme.colors;

  # Hyprland 颜色格式：不带 # 的 hex（rgb(rrggbb) 或 rgba(rrggbbaa)）
  # unified-theme.nix 导出的 accent-hex 是 "#3584e4"，需要去掉前导 #
  #
  # 注意: builtins.substring 是 3 参数函数 substring start length str，
  # 只传 2 个会返回部分应用函数（partially applied primop），不是字符串。
  # 用 builtins.tail 更简洁（单参数，去掉首字符）。
  hyprActive   = builtins.tail colors.accent-hex;
  hyprInactive = builtins.tail colors.inactive-hex;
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
