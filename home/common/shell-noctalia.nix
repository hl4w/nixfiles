# Noctalia Shell 用户级配置（v4 legacy / Quickshell 实现）
#
# 1) 生命周期：systemd 用户服务托管（见文件末尾），取代 niri 的 spawn-at-startup
# 2) 壁纸同源：Noctalia v4 的配置是运行时 JSON
#    （$XDG_CONFIG_HOME/noctalia/settings.json），不参与 Nix 求值，
#    因此首次激活时播种壁纸目录，让 shell 的壁纸和 SDDM 登录背景同源：
#    SDDM 背景 = desktop.wallpaperPath（wallpapers/default.jpg），
#    Noctalia 壁纸目录 = ~/Pictures/Wallpapers（wallpapers/ 在家目录的副本，
#    见 home/common/shell.nix；与 WALLPAPER_DIR / 取色脚本同一路径）。
#
# 文件已存在就不再写入，保留用户在 Noctalia 设置界面里的修改（否则每次
# nixos-rebuild 都会把运行时配置冲掉，而这个文件在 store 里的 symlink 是只读的，
# 直接 home.file 会让 Noctalia 保存设置时报 EROFS）。
#
# 主色不单独下发：Noctalia 从同一张壁纸取色，niri/SDDM 用 desktop.accentHex。
#
# 路径依据: flake 锁定的 noctalia-shell 4.7.6（nixpkgs 9aa1957a9779）中
#   Commons/Settings.qml: shellName = "noctalia",
#   configDir = ($XDG_CONFIG_HOME || $HOME/.config) + "/noctalia/",
#   settingsFile = configDir + "settings.json"
#   更早的 4.x 用过 ~/.config/quickshell/noctalia(-shell)/，若上游再改目录，
#   这里的播种会静默失效（只是不再生效，不影响启动）。
{ config, lib, osConfig, pkgs, ... }:

let
  settingsFile = "${config.xdg.configHome}/noctalia/settings.json";

  # 只写壁纸相关的子集，其余键交给 Noctalia 自己补默认值
  seed = pkgs.writeText "noctalia-settings-seed.json" (builtins.toJSON {
    wallpaper = {
      directory = "${config.home.homeDirectory}/Pictures/Wallpapers";
      enabled = true;
      fillMode = "crop";
      randomEnabled = false;
      randomIntervalSec = 300;
      transitionDuration = 1500;
    };
  });
in
# server 主机不 import modules/desktops/desktop.nix，osConfig 里没有 desktop 子树，
# 用 attrByPath 取默认值 null，让本模块在无 desktop 时整体不生效
# （不能写 `osConfig.desktop.shell or null`：缺 desktop 子树会抛 attribute 'desktop' missing）。
lib.mkIf ((lib.attrByPath [ "desktop" "shell" ] null osConfig) == "noctalia") {
  # Shell 生命周期交给 systemd 用户服务（取代 niri 的 spawn-at-startup）：
  # 崩溃自动重启，并随 graphical-session.target 一起起停。
  # 与 niri-config.nix 里「不生成 spawn-at-startup」是二选一关系，
  # 两条启动路径并存会拉起两个实例。
  systemd.user.services.noctalia = {
    Unit = {
      Description = "Noctalia shell";
      After = [ "graphical-session.target" ];
      PartOf = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${pkgs.noctalia-shell}/bin/noctalia-shell";
      Restart = "on-failure";
      RestartSec = 3;
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  home.activation.noctaliaWallpaperSeed =
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      target=${lib.escapeShellArg settingsFile}
      if [ ! -e "$target" ]; then
        mkdir -p "$(dirname "$target")"
        install -m 0644 ${seed} "$target"
      fi
    '';
}
