# Rofi 启动器与电源菜单
#
# 参考 gitea-nixfiles25 的 home/rofi：
#   - 原实现用 home.activation 里的 `cp -rf configs/* ~/.config/rofi/`（命令式拷贝，
#     不参与 Nix 求值、不可回滚），这里改为 xdg.configFile 声明式管理；
#   - 主题源文件保留在 home/common/rofi/config.rasi，可直接编辑后 rebuild 生效。
{ pkgs, lib, osConfig, ... }:

let
  # 电源菜单。
  # rofi 没有内置 powermenu mode，`rofi -show powermenu` 会报
  # "Mode powermenu is not found"（原 hyprland.nix 的绑定即存在该问题）。
  # 这里用 -dmenu 列出选项，选中后执行对应动作。
  # 「锁屏」项调用桌面 shell 自带锁屏（noctalia v4: IPC lockScreen/lock；
  # DMS: IPC lock/lock），命令来自系统选项 desktop.lockCommand
  # （modules/desktops/desktop.nix，按 desktop.shell 派生），
  # 因此不需要额外安装 hyprlock / swaylock。
  lockCmd = osConfig.desktop.lockCommand;

  powermenu = pkgs.writeShellScriptBin "powermenu" ''
    set -eu

    entries=$'锁屏\n注销\n重启\n关机'

    chosen=$(printf '%s\n' "$entries" | ${pkgs.rofi}/bin/rofi -dmenu -i -p "电源" -no-custom) || exit 0

    case "$chosen" in
      锁屏) ${lockCmd} ;;
      注销) loginctl terminate-user "$USER" ;;
      重启) systemctl reboot ;;
      关机) systemctl poweroff ;;
    esac
  '';
in
{
  # rofi 默认读取 $XDG_CONFIG_HOME/rofi/config.rasi
  xdg.configFile."rofi/config.rasi".source = ./rofi/config.rasi;

  home.packages = [ powermenu ];

  # 兜底：config.rasi 里 @import "~/.cache/current_wallpaper.rasi"，
  # 该文件正常由 pywal.service / wallpaper-watcher 在取色后生成；
  # 若从未成功取色（如首次部署尚未登录桌面），@import 目标缺失会让
  # rofi 打印 Failed to import 且 @current-image 未定义。
  # 这里在 activation 时补一个 `current-image: none;` 的空实现。
  home.activation.rofiWallpaperRasi = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    rasi="$HOME/.cache/current_wallpaper.rasi"
    if [ ! -f "$rasi" ]; then
      mkdir -p "$HOME/.cache"
      printf '* { current-image: none; }\n' > "$rasi"
    fi
  '';
}
