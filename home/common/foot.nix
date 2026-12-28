# foot 终端配置（用户级，Home Manager）
#
# 为什么用 programs.foot.settings 而不是手写 xdg.configFile：
#   HM 这个 option 的类型就是 pkgs.formats.ini { listsAsDuplicateKeys = true; }，
#   最终生成 $XDG_CONFIG_HOME/foot/foot.ini；且 enable 会把 foot 包加进
#   home.packages —— 所以主机配置里不要再自己列 foot（会重复声明）。
#
# 配色策略：
#   - 静态 Catppuccin Mocha 调色板作为**基线**（没有 pywal 时的保底）；
#   - `desktop.accentHex` 驱动光标色和选中色（强调色跨层同源）；
#   - pywal 运行时**叠加覆盖**：main 段 include ~/.cache/wal/colors-foot.ini，
#     同名字段以 pywal 为准。换壁纸后自动生效，无需重建。
#   - activation hook 兜底：首次部署时若 pywal 缓存不存在，用默认壁纸跑一次
#     wal -i 生成 colors-foot.ini；pywal 未装则写空文件占位（foot include 接受）。
#
# 与 pywal 链路的关系：
#   home/common/pywal.nix 的 systemd service（登录时跑 wal -R / wal -i）+
#   scripts/wallpaper-color_cn.sh 的 `wal -t -o foot`（换壁纸时跑）→ 生成模板；
#   本模块只负责 include + 首次兜底，不自己跑 wal。
{ osConfig, config, lib, pkgs, ... }:

let
  # server 主机不 import modules/desktops/desktop.nix，osConfig 里就没有 desktop.*
  # （accentHex / wallpaperPath 定义在 modules/desktops/theme-options.nix）。
  # 这里用 ? 判断，让本模块在 server 主机上整体失效，而不是让求值直接失败。
  hasDesktop = osConfig ? desktop;

  # foot.ini 的颜色写法是不带 # 的十六进制，accentHex 是 "#3584e4" 这种形式
  accent = builtins.replaceStrings [ "#" ] [ "" ] osConfig.desktop.accentHex;

  # pywal 模板输出路径（wal -t -o foot 的产物）
  walFootIni = "${config.home.homeDirectory}/.cache/wal/colors-foot.ini";
in
lib.mkIf hasDesktop {
  programs.foot = {
    enable = true;

    settings = {
      main = {
        # Nerd Font 变体（modules/system/fonts.nix 已装 nerd-fonts.jetbrains-mono），
        # fastfetch / starship 的图标字形不会裂。
        # 中文不用在这里列：foot 的渲染层 fcft 会走 fontconfig 回落到
        # Source Han Mono SC / Noto Sans CJK（fonts.nix 里已有 prefer 规则）。
        font = "JetBrainsMono Nerd Font:size=11";

        # 留白（像素，随 output scale 缩放）。
        # 默认值是 "0x0 center-when-maximized-and-fullscreen"，一旦自定义就不再居中；
        # 想要全屏也留白，需要写成 "8x8 center-when-maximized-and-fullscreen"。
        pad = "8x8";

        # 不写 dpi-aware：保持默认 no。niri 是合成器侧缩放，foot 会把 scale 乘到
        # 字号上，改 niri.outputScale 时物理尺寸不变；设成 yes 反而会忽略 scale。
        # 同理字号用 :size=（point）而不是 :pixelsize=，才能吃到这套缩放。

        # pywal 动态调色板覆盖（include 会在 foot.ini 末尾合并，
        # 同名字段以 pywal 模板为准；无 pywal 时静态调色板兜底）。
        include = walFootIni;
      };

      cursor = {
        style = "beam";
        blink = "no";   # VM 里闪烁光标晃眼，也省一点重绘
      };

      colors-dark = {
        background = "1e1e2e";
        foreground = "cdd6f4";

        # 半透明背景：让 niri 的 background-effect blur（window-rule，见
        # home/common/niri-config.nix）在终端背后可见。只影响背景色，
        # 文字仍不透明；0.92 是"能看出模糊但读代码不吃力"的折中。
        alpha = "0.92";

        regular0 = "45475a";
        regular1 = "f38ba8";
        regular2 = "a6e3a1";
        regular3 = "f9e2af";
        regular4 = "89b4fa";
        regular5 = "f5c2e7";
        regular6 = "94e2d5";
        regular7 = "bac2de";

        bright0 = "585b70";
        bright1 = "f38ba8";
        bright2 = "a6e3a1";
        bright3 = "f9e2af";
        bright4 = "89b4fa";
        bright5 = "f5c2e7";
        bright6 = "94e2d5";
        bright7 = "a6adc8";

        # 光标颜色属于**颜色段**：foot 1.27 的 [cursor] 段只有 style / blink /
        # beam-thickness / hide-when-typing 等形状项，没有 color 键
        # （写在 [cursor] 里会报 "not a valid option: color"）。
        # 这里的 cursor 是**双 RRGGBB 值**（空格分隔）：第一个是光标前景
        # （光标覆盖处的文字颜色），第二个是光标背景（光标本身的颜色）。
        # 必须两个都是合法 RRGGBB，不接受 default 这类关键字。
        # 前景用深色（与终端背景同色，形成反色效果），背景用强调色。
        # pywal 模板里也会有 cursor 键，届时会以 pywal 的为准覆盖。
        cursor = "1e1e2e ${accent}";

        # 选中文本用统一强调色，与 niri 焦点环 / SDDM 表单底同源
        selection-foreground = "1e1e2e";
        selection-background = accent;
      };
    };
  };

  # activation 兜底：确保 include 指向的 colors-foot.ini 文件存在
  # 首次部署时 pywal 还没跑过（systemd service 要等登录后才启动），
  # 没有这个文件 foot 会打印 "include file not found" 警告。
  home.activation.footWalInclude = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    target=${lib.escapeShellArg walFootIni}
    if [ ! -f "$target" ]; then
      mkdir -p "$(dirname "$target")"
      if command -v wal >/dev/null 2>&1; then
        # pywal 可用：用桌面默认壁纸跑一次 wal -i -t -o foot
        wall=${lib.escapeShellArg osConfig.desktop.wallpaperPath}
        if [ -f "$wall" ]; then
          wal -i "$wall" -t -o foot >/dev/null 2>&1 || true
        fi
      fi
      # 仍不存在 → 写空文件占位（foot include 接受空文件）
      touch "$target"
    fi
  '';
}
