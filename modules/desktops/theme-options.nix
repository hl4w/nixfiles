# 主题相关的 NixOS + Home Manager 共享 options
#
# 本文件只定义 options，不写任何 config。
# 目的：让这些 options 同时在 NixOS 层和 HM 层可见 ——
#   HM 模块（home/common/niri.nix、theme-hyprland.nix）的 { config, ... }
#   需要能访问 config.desktop.unified-theme.colors，但 HM 自己没有 desktop.* options。
#
# 使用方式：
#   flake.nix:
#     home-manager.sharedModules = [ ./modules/desktops/theme-options.nix ];
#   modules/desktops/unified-theme.nix:
#     imports = [ ./theme-options.nix ];   # 让 NixOS 层也有同一份 option 定义
#
# 设计原则：
#   - 纯 option 定义，不依赖 pkgs / config（除了 lib）
#   - 不写任何 NixOS-only 的 config（qt.style / environment.* 等）
#     那些留在 unified-theme.nix 里，只在 NixOS 层被求值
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

    # 导出窗口管理器边框配色，供 Hyprland / Niri 读取
    # 默认跟随 Adwaita-dark（与 qt.style = "adwaita-dark" 和 GTK 设置一致）
    #
    # 重要: 不指定 type —— 让 Nix 从 default 推断。
    #   lib.types.attrs 在 nixpkgs 26.05 的 merge 函数会对子 key 递归做
    #   filterAttrsByKey，遇到字符串值时把它当列表 head 解包 → 崩溃:
    #     "expected a list but found a string: '#3584e4'"
    colors = lib.mkOption {
      default = {
        # Adwaita-dark accent blue —— GNOME 默认强调色
        accent-hex   = "#3584e4";
        accent-rgba  = "rgba(53, 132, 228)";

        # 非活动边框：深灰，与 Adwaita-dark window_bg_color 一致
        inactive-hex  = "#3d3d3d";
        inactive-rgba = "rgba(61, 61, 61)";
      };
      description = "窗口管理器边框配色（Adwaita-dark 主题），供 Hyprland/Niri 读取";
    };
  };
}
