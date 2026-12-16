# foot 终端配置（用户级，Home Manager）
#
# 为什么用 programs.foot.settings 而不是手写 xdg.configFile：
#   HM 这个 option 的类型就是 pkgs.formats.ini { listsAsDuplicateKeys = true; }，
#   最终生成 $XDG_CONFIG_HOME/foot/foot.ini；且 enable 会把 foot 包加进
#   home.packages —— 所以主机配置里不要再自己列 foot（会重复声明）。
#
# 配色来源：desktop.accentHex（静态、跨层同源），**不接 pywal**：
#   - pywal 只写 ~/.cache/wal/，仓库里从来没有人把它接进 foot.ini；
#   - demo 甚至没装 pywal（desktop.wallpaperColor.enable = false）；
#   - scripts/wallpaper-color.sh 里那句 `wal -t -o foot` 有 foot.ini 存在性门槛，
#     而且写的是 pywal 自己的缓存产物，不是这份配置。
#   将来要让终端跟壁纸变色，正确做法是在 foot.ini 里 include pywal 的输出文件，
#   而不是把这里的静态配色删掉（否则没跑 pywal 的会话就没配色了）。
{ osConfig, ... }:

let
  # foot.ini 的颜色写法是不带 # 的十六进制，accentHex 是 "#3584e4" 这种形式
  accent = builtins.replaceStrings [ "#" ] [ "" ] osConfig.desktop.accentHex;
in
{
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
      };

      cursor = {
        style = "beam";
        blink = "no";   # VM 里闪烁光标晃眼，也省一点重绘
      };

      colors-dark = {
        background = "1e1e2e";
        foreground = "cdd6f4";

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
        # 这里的 cursor 是**双颜色值**（空格分隔）：第一个是光标前景（文字反色），
        # 第二个是光标背景（光标本身的颜色）。写单值会报 "invalid double color value"。
        # 用 default 作为第二个值，光标背景跟随系统默认（前景/背景色反转）。
        cursor = "${accent} default";

        # 选中文本用统一强调色，和 niri 焦点环 / SDDM 表单底同源
        selection-foreground = "1e1e2e";
        selection-background = accent;
      };
    };
  };
}
