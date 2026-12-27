# fastfetch 配置
#
# 生成 ~/.config/fastfetch/config.jsonc（JSONC：fastfetch 原生格式，允许注释）。
# 显示时机由 home/common/shell.nix 控制：每次登录只会由第一个终端窗口执行一次。
#
# 手动预览：fastfetch
# 只看某模块：fastfetch -s cpu:gpu:memory
#
# 为什么徽标用 chafa（字符画）而不是 sixel（位图）：
#   sixel 路线由 ImageMagick 编码，IM 的 SIXEL writer 不支持透明，
#   会把透明像素**填成黑色**（fastfetch #656，维护者原话），于是徽标不是
#   带一块深色底、就是四角发黑，怎么改源图都躲不掉。
#   chafa 是「半块字符 + 真彩前景/背景色」：透明像素不产生任何字符，
#   于是直接露出终端的半透明背景（pywal 配色 + niri 窗口模糊 + 圆角），
#   并且它输出的是文本，天然随 foot 字号 / niri 缩放一起变，不再需要
#   自己算字符格像素。nixpkgs 26.05 的 fastfetch 2.63.1 默认 imageSupport
#   = true（cmake 开 ENABLE_CHAFA，buildInputs 带 chafa，wrapper 把 libchafa
#   塞进 LD_LIBRARY_PATH），所以 chafa 路线不在求值期/运行期缺依赖。
{ pkgs, ... }:

let
  # 终端用徽标 .gite/assets/logo-term.svg → PNG。
  # 为什么不是 README 那份 logo.svg：那份带径向渐变的深色填充圆，
  # 在半透明终端里会显成一块深色圆盘（chafa 字符画也会把它画出来）。
  # 终端版只保留星形 + 描边，透明区域留给 foot 自己的背景。
  # chafa 只吃位图，不解析 SVG，所以构建期用 rsvg-convert 转一次，产物直接落在
  # store 里；rsvg 的预缩放也比让下游降采样更干净。
  # 注意：nixpkgs 没有 `rsvg-convert` 这个顶层属性，`pkgs.librsvg` 的 mainProgram
  # 就是 rsvg-convert（26.05 里 librsvg 2.62.4，bin/rsvg-convert）。
  logoSrc = ./../../.gite/assets/logo-term.svg;
  logoPng = pkgs.runCommand "hl4w-logo.png" { nativeBuildInputs = [ pkgs.librsvg ]; } ''
    # 512px 足够：18 列 × 8 行的字符画实际只覆盖约 160×160 像素，
    # 留 3 倍余量给降采样即可，没必要再把 768px 整图塞进 store。
    rsvg-convert -w 512 -o $out ${logoSrc}
  '';
in

{
  xdg.configFile."fastfetch/config.jsonc".text = ''
    {
      "$schema": "https://github.com/fastfetch-cli/fastfetch/raw/dev/doc/json_schema.json",

      // hl4w 徽标（chafa 字符画）：18 列 × 8 行，比原 sixel 的 26 × 13 小一半多。
      // 列:行 取 18:8 是为了还原 1:1 —— 字符格是高瘦的（JetBrains Mono 在
      // 11pt 下宽 ≈ 0.6em、高 ≈ 1.32em，约 1:2.2），按这个比例换算才是方形。
      // 透明区域不绘制字符，所以背景直接是终端自己的（半透明 + 模糊），
      // 不会再出现深色底块。宽度同时决定信息列从哪里开始。
      // 换回内置 NixOS logo：type 改 "builtin"、删掉 source/width/height。
      "logo": {
        "type": "chafa",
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
