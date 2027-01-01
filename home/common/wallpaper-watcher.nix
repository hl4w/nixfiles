# 壁纸变化监听服务
#
# 开关与 home/common/pywal.nix 同一判据（desktop.wallpaperColor.enable）：
#   本服务 Requires=pywal.service，取色链路关掉时监听器只会因依赖缺失反复重启，
#   因此两个 unit 必须成对启停 —— 脚本落盘与 unit 定义一起放进同一个 mkIf。
#   server 主机没有 desktop 子树，attrByPath 取到 false，整块不生效。
{ pkgs, lib, osConfig, ... }:

let
  wpEnabled = lib.attrByPath [ "desktop" "wallpaperColor" "enable" ] false osConfig;
in
lib.mkIf wpEnabled {
  # 创建壁纸监听器脚本
  home.file.".config/wallpaper-watcher/wallpaper-watcher.sh" = {
    source = ./../../scripts/wallpaper-watcher.sh;
    executable = true;
  };

  # 启动壁纸监听服务（systemd user service）
  systemd.user.services.wallpaper-watcher = {
    Unit = {
      Description = "Wallpaper change watcher";
      After = [ "graphical-session.target" "pywal.service" ];
      Requires = [ "pywal.service" ];
    };
    Service = {
      Type = "simple";
      ExecStart = "${pkgs.bash}/bin/bash %h/.config/wallpaper-watcher/wallpaper-watcher.sh";
      Restart = "on-failure";
      RestartSec = "5";
    };
    Install = {
      WantedBy = [ "graphical-session.target" ];
    };
  };

  # Home Manager 的 systemd.user.services.<name>.enable = true 已由
  # Install.WantedBy 自动处理，无需额外声明 systemd.user.enable
}
