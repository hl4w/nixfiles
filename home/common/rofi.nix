# Rofi 主题（启动器回退）与电源菜单（anyrun libstdin）
#
# 参考 gitea-nixfiles25 的 home/rofi：
#   - 原实现用 home.activation 里的 `cp -rf configs/* ~/.config/rofi/`（命令式拷贝，
#     不参与 Nix 求值、不可回滚），这里改为 xdg.configFile 声明式管理；
#   - 主题源文件保留在 home/common/rofi/config.rasi，可直接编辑后 rebuild 生效；
#   - 2026-12-25 起启动器默认是 anyrun（home/common/anyrun.nix），本模块只剩两件事：
#     ① 电源菜单（powermenu，已从 rofi -dmenu 换成 anyrun 的 libstdin 插件）；
#     ② rofi 的 config.rasi 主题 —— 仅在把 launcherBackend 回退成 "rofi" 时才用得上。
{ pkgs, lib, osConfig, ... }:

let
  # 电源菜单。
  # 历史：rofi 没有内置 powermenu mode（`rofi -show powermenu` 会报
  # "Mode powermenu is not found"），所以最早用 `rofi -dmenu` 列选项。
  # 2026-12-25 起改用 anyrun 的 libstdin 插件：把四项从 stdin 灌进去，
  # 选中项由插件原样写回 stdout（plugins/stdin 的 HandleResult::Stdout），
  # 再在 shell 里 case 分发。命令名仍是 powermenu，键位（Mod+P / SUPER+P）不变。
  # 已知取舍：libstdin 不支持图标与说明行（Match 里 icon/description 都是 None），
  # 四项是纯文本 —— 换取的是与启动器共用同一套 anyrun 样式与位置。
  # 「锁屏」项调用桌面 shell 自带锁屏（noctalia v4: IPC lockScreen/lock；
  # DMS: IPC lock/lock），命令来自系统选项 desktop.lockCommand
  # （modules/desktops/desktop.nix，按 desktop.shell 派生），
  # 因此不需要额外安装 hyprlock / swaylock。
  lockCmd = osConfig.desktop.lockCommand;

  powermenu = pkgs.writeShellScriptBin "powermenu" ''
    set -eu

    # 四项内容与顺序与 rofi -dmenu 版本完全一致；case 用同样的字面量匹配
    entries='锁屏
    注销
    重启
    关机'

    # 必须显式管道：spawn-sh 继承来的 stdin 不是管道（可能直接是 /dev/null），
    # libstdin 在 init 阶段一次性读完 stdin，读不到就一行条目都没有。
    # 2>/dev/null 吞掉 anyrun 的噪声（daemon 未起时的 standalone 警告等）；
    # 不加任何 rofi 参数（anyrun 只认 --plugins / -c 等自己的参数）。
    chosen=$(
      printf '%s\n' "$entries" |
        ${pkgs.anyrun}/bin/anyrun --plugins libstdin.so 2>/dev/null
    ) || exit 0

    # Esc 或点击面板外关闭时，anyrun 退出码仍是 0 但 stdout 为空 → 什么都不做
    [ -n "$chosen" ] || exit 0

    case "$chosen" in
      锁屏) ${lockCmd} ;;
      注销) ${pkgs.systemd}/bin/loginctl terminate-user "$USER" ;;
      重启) ${pkgs.systemd}/bin/systemctl reboot ;;
      关机) ${pkgs.systemd}/bin/systemctl poweroff ;;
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
