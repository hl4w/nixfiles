# Noctalia Shell 用户级配置（v4 legacy / Quickshell 实现）
#
# Noctalia v4 的配置是运行时 JSON（$XDG_CONFIG_HOME/quickshell/noctalia/settings.json），
# 不参与 Nix 求值，因此这里不做声明式覆盖，只做一件和跨层统一有关的事：
#
#   首次激活时播种壁纸目录 —— 让 shell 的壁纸和 SDDM 登录背景同源：
#   SDDM 背景 = desktop.wallpaperPath（wallpapers/default.jpg），
#   Noctalia 壁纸目录 = ~/.wallpapers（wallpapers/ 在家目录的副本，见 home/common/shell.nix）。
#
# 文件已存在就不再写入，保留用户在 Noctalia 设置界面里的修改（否则每次
# nixos-rebuild 都会把运行时配置冲掉，而这个文件在 store 里的 symlink 是只读的，
# 直接 home.file 会让 Noctalia 保存设置时报 EROFS）。
#
# 主色不单独下发：Noctalia 从同一张壁纸取色，niri/SDDM 用 desktop.accentHex。
#
# 注意: 路径与键名对应 v4 的 quickshell 配置；若上游把配置目录迁到
#       ~/.config/noctalia/，这里的播种会静默失效（只是不再生效，不影响启动）。
{ config, lib, osConfig, pkgs, ... }:

let
  settingsFile = "${config.xdg.configHome}/quickshell/noctalia/settings.json";

  # 只写壁纸相关的子集，其余键交给 Noctalia 自己补默认值
  seed = pkgs.writeText "noctalia-settings-seed.json" (builtins.toJSON {
    wallpaper = {
      directory = "${config.home.homeDirectory}/.wallpapers";
      enabled = true;
      fillMode = "crop";
      randomEnabled = false;
      randomIntervalSec = 300;
      transitionDuration = 1500;
    };
  });
in
lib.mkIf (osConfig.desktop.shell == "noctalia") {
  home.activation.noctaliaWallpaperSeed =
    lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      target=${lib.escapeShellArg settingsFile}
      if [ ! -e "$target" ]; then
        mkdir -p "$(dirname "$target")"
        install -m 0644 ${seed} "$target"
      fi
    '';
}
