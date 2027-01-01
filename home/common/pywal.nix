# pywal 取色服务（Home Manager 用户级）
#
# 设计:
#   - pywal.service 是 oneshot 服务，登录时执行一次
#   - 优先恢复上次配色（wal -R），失败则从当前壁纸重新提取（wal -i）
#   - wallpaper-watcher.service 通过 Requires/After 依赖本服务，
#     确保壁纸监听启动前已有可用的配色缓存
#
# 开关: desktop.wallpaperColor.enable（modules/desktops/theme-options.nix）。
#   server 主机不 import modules/desktops/desktop.nix，osConfig 里没有 desktop 子树，
#   attrByPath 取到 false —— pywal 包与本服务整块不生效（写法与 home/common/shell.nix
#   的 wpEnabled、home/common/cli.nix 的取色档一致）。桌面主机默认 true，行为不变。
{ pkgs, config, lib, osConfig, ... }:

let
  wpEnabled = lib.attrByPath [ "desktop" "wallpaperColor" "enable" ] false osConfig;

  # 整个启动流程集中到一个脚本，避免 ExecStart 中长串 shell 拼接的转义问题
  pywalRestore = pkgs.writeShellScript "pywal-restore" ''
    set -u

    home=${config.home.homeDirectory}
    wal_cache="$home/.cache/wal"

    # 优先恢复上次配色；无缓存则从当前壁纸提取
    ${pkgs.pywal}/bin/wal -R 2>/dev/null \
      || ${pkgs.pywal}/bin/wal -i "$(head -n 1 "$wal_cache/wal" 2>/dev/null || echo "$home/Pictures/Wallpapers/default.jpg")" 2>/dev/null \
      || true

    # 生成终端模板（wal -t 会写 ~/.cache/wal/colors-<terminal>.ini）
    # foot/kitty/alacritty 各自在配置里 include 这些文件实现动态配色
    ${pkgs.pywal}/bin/wal -t -o foot -o kitty -o alacritty >/dev/null 2>&1 || true
  '';
in
lib.mkIf wpEnabled {
  systemd.user.services.pywal = {
    Unit = {
      Description = "pywal - Generate color scheme from wallpaper";
      After = [ "graphical-session.target" ];
    };

    Service = {
      # oneshot: 执行一次即退出，配合 RemainAfterExit 保持 active 状态
      # 供 wallpaper-watcher.service 的 Requires 依赖
      Type = "oneshot";
      RemainAfterExit = true;

      ExecStart = "${pywalRestore}";
    };

    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };
}
