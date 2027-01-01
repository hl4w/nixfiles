# Niri 配色占位模块 —— 故意留空
#
# HM release-26.05 没有 wayland.windowManager.niri 模块，配色无法通过
# wayland.windowManager.niri.settings 设置；完整配置（含配色）在 niri.nix 里
# 由 xdg.configFile 直接生成 ~/.config/niri/config.kdl。
#
# 保留空文件只为不破坏 hosts 里既有的 imports 列表
# （删掉会报 "Path does not exist in Git repository"）。
{ ... }:

{
  #  intentionally empty — colors are defined in niri.nix via xdg.configFile
}
