# 主题相关的 NixOS options
#
# 本文件只定义 options，不写任何 config。
# 被 modules/desktops/unified-theme.nix 导入（NixOS 系统级模块链）。
#
# 跨层共享的唯一来源（SDDM / niri / Hyprland / Noctalia 都消费这里）：
#   desktop.accentHex     — 强调色（窗口边框、登录表单底板）
#   desktop.inactiveHex   — 非激活窗口边框色
#   desktop.wallpaperPath — 默认壁纸（登录界面背景）
#   desktop.wallpaperColor.enable — 壁纸取色链路（pywal/imagemagick/python3）
#
# 注意: 这里**没有** desktop.theme 选项（历史文档曾这样写，属漂移）。
#       配色只由上面三个标量 + 各层模块自己的默认值决定。
#
# 类型说明: 这三个都是 types.str / types.path 这类标量类型，不要改成 attrs。
#   历史上把配色做成 lib.types.attrs 时，26.05 的 merge 会对子 key 递归调用
#   filterAttrsByKey → 把字符串传给 head() 崩溃:
#     "expected a list but found a string: '#3584e4'"
#   标量类型不走 attrs merge 路径，不会触发该问题，所以可以安全地做成 option。
{ lib, ... }:

{
  options.desktop = {
    accentHex = lib.mkOption {
      type = lib.types.str;
      default = "#3584e4";
      description = ''
        强调色（#RRGGBB）。niri/Hyprland 窗口边框、SDDM 表单底板共用该值；
        Noctalia 从同一张壁纸取色，因此不需要单独下发。
      '';
    };

    inactiveHex = lib.mkOption {
      type = lib.types.str;
      default = "#3d3d3d";
      description = "非激活窗口边框色（#RRGGBB）";
    };

    wallpaperPath = lib.mkOption {
      type = lib.types.path;
      default = ../../wallpapers/default.jpg;
      description = ''
        默认壁纸文件。SDDM 登录背景直接引用该文件；
        Noctalia 的壁纸目录指向 wallpapers/ 在用户家目录的副本（~/Pictures/Wallpapers）。
      '';
    };

    unified-theme = {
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

    # 壁纸取色链路（pywal + imagemagick + python3，以及 rofi 的模糊背景）。
    # 与 Noctalia 无关：Noctalia 自己从壁纸取色，不读 ~/.cache/wal。
    # 体验型主机设为 false 可整批省掉这条链路。
    wallpaperColor = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          是否安装 pywal 壁纸取色链路（系统级 pywal/imagemagick/python3，
          用户级 imagemagick）。关闭后 wp-color / wp-random 别名不可用，
          rofi 也不再生成模糊背景图 —— 终端与 Starship 的主题色保持静态。
        '';
      };
    };
  };
}
