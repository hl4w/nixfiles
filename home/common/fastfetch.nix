# fastfetch 配置
#
# 生成 ~/.config/fastfetch/config.jsonc（JSONC：fastfetch 原生格式，允许注释）。
# 显示时机由 home/common/shell.nix 控制：每次登录只会由第一个终端窗口执行一次。
#
# 手动预览：fastfetch
# 只看某模块：fastfetch -s cpu:gpu:memory
{ pkgs, ... }:

let
  # 仓库徽标 .gite/assets/logo.svg → PNG。
  # fastfetch 的 sixel / kitty / chafa 图片 logo 只吃位图，不解析 SVG，
  # 所以构建期用 rsvg-convert 转一次，产物直接落在 store 里（源码单一来源）。
  # 注意：nixpkgs 没有 `rsvg-convert` 这个顶层属性，`pkgs.librsvg` 的 mainProgram
  # 就是 rsvg-convert（26.05 里 librsvg 2.62.4，bin/rsvg-convert）。
  logoSrc = ./../../.gite/assets/logo.svg;
  logoPng = pkgs.runCommand "hl4w-logo.png" { nativeBuildInputs = [ pkgs.librsvg ]; } ''
    rsvg-convert -w 768 -o $out ${logoSrc}
  '';
in

{
  xdg.configFile."fastfetch/config.jsonc".text = ''
    {
      "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",

      // hl4w 徽标（sixel 真彩图）：foot 支持 sixel，直接按像素渲染。
      // width/height 单位是字符格：26 列 × 13 行，按字符格高≈宽×2 换算正好还原 1:1 方形。
      // 换回内置 NixOS logo：type 改 "builtin"、删掉 source/width/height。
      "logo": {
        "type": "sixel",
        "source": "${logoPng}",
        "width": 26,
        "height": 13,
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
