# 鼠标配置模块
#
# Wayland 下鼠标/侧键配置由窗口管理器直接管理（Hyprland bind、Niri mousebindings），
# 侧键用 pass 把事件透传给应用，因此系统层不需要任何配置。
#
# 按钮编号（调试时可参考）：1 左键 / 2 中键（滚轮按下） / 3 右键 /
# 4-5 滚轮上下 / 6-7 滚轮倾斜 / 8-9 侧键（后退/前进）。
#
# 调试按钮（需手动装 libinput-tools）：
#   sudo nix-shell -p libinput-tools --run "libinput debug-events --show-keycodes"
{ pkgs, ... }:

{
}
