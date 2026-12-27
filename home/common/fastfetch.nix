# fastfetch 配置
#
# 生成 ~/.config/fastfetch/config.jsonc（JSONC：fastfetch 原生格式，允许注释）。
# 显示时机由 home/common/shell.nix 控制：每次登录只会由第一个终端窗口执行一次。
#
# 手动预览：fastfetch
# 只看某模块：fastfetch -s cpu:gpu:memory
#
# 徽标走 sixel（真彩位图），透明背景靠 ImageMagick 的 keycolor：
#   fastfetch 的 sixel 由 ImageMagick 编码（image.c 的 printImageSixel 把
#   imageInfo->magick 设成 "SIXEL" 再 ImageToBlob）。nixpkgs 26.05 锁的是
#   ImageMagick 7.1.2-35，其 coders/sixel.c 是自带编码器（不再依赖 libsixel）：
#   DCS 头固定输出 P2=1（未绘制像素保持原样 = 透明），并把 alpha < 50% 的
#   像素映射到 keycolor 索引后跳过（`pix != keycolor` 才置位）。
#   所以透明区域不会被涂黑 —— 「IM 的 sixel 把透明像素写成黑色」是 2023 年
#   libsixel 编码器时代的结论（fastfetch #656），对 7.1.2-35 已不成立；
#   foot 1.7+ 也支持 P2=1 的透明 sixel。
{ pkgs, ... }:

let
  # 终端用徽标 .gite/assets/logo-term.svg → PNG。
  # 为什么不是 README 那份 logo.svg：那份带径向渐变的深色填充圆，
  # 在终端里会显成一块深色圆盘（sixel 会把每个不透明像素照原样画出来）。
  # 终端版只有星形 path，背景全透明，透明区直接露出 foot 自己的底色。
  # fastfetch 的图片 logo 只吃位图、不解析 SVG，所以构建期用 rsvg-convert 转
  # 一次，产物直接落在 store 里；rsvg 的预缩放也比让下游降采样更干净。
  # 注意：nixpkgs 没有 `rsvg-convert` 这个顶层属性，`pkgs.librsvg` 的 mainProgram
  # 就是 rsvg-convert（26.05 里 librsvg 2.62.4，bin/rsvg-convert）。
  logoSrc = ./../../.gite/assets/logo-term.svg;
  logoPng = pkgs.runCommand "hl4w-logo.png" { nativeBuildInputs = [ pkgs.librsvg ]; } ''
    # 512px 足够：18 列宽只画到约 158px，留 3 倍余量给降采样即可，
    # 没必要把更大的位图塞进 store。
    rsvg-convert -w 512 -o $out ${logoSrc}
  '';
in

{
  xdg.configFile."fastfetch/config.jsonc".text = ''
    {
      "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",

      // hl4w 徽标（sixel 真彩图）：源图是 logo-term.svg（只有星形、背景全透明）。
      // 透明像素不落笔，四角与星形之间直接露出终端自己的半透明底
      // （pywal 配色 + niri 窗口模糊 + 圆角），不会再出现深色圆盘。
      // 18 列 × 8 行 ≈ 158 × 155 像素，比原来的 26 × 13 小一半多；列:行 取 18:8
      // 是为了还原 1:1 —— 字符格是高瘦的（JetBrains Mono 11pt 下宽 ≈ 0.6em、
      // 高 ≈ 1.32em，约 1:2.2），按这个比例换算才是方形。宽度同时决定信息列起点。
      // 换回内置 NixOS logo：type 改 "builtin"、删掉 source/width/height。
      "logo": {
        "type": "sixel",
        "source": "${logoPng}",
        "width": 18,
        "height": 8,
        "padding": { "top": 1, "right": 2 }
      },

      // 键值分隔符
      "display": {
        "separator": " ➜ "
      },

      "modules": [
        "title",
        "separator",
        "os",
        "host",
        "kernel",
        "uptime",
        "packages",
        "break",
        "wm",
        "de",
        "shell",
        "terminal",
        "break",
        "cpu",
        "gpu",
        "memory",
        "swap",
        { "type": "disk", "folders": "/" },
        "break",
        "localip",
        "locale",
        { "type": "datetime", "key": "Time" },
        "break",
        "colors"
      ]
    }
  '';
}
