# 系统级输入法配置 - NixOS 26.05 标准配置（仅 Wayland）
# 参考: https://wiki.nixos.org/wiki/Fcitx5
#
# 引擎：WowType 整句拼音（fcitx5 addon，来自 flake input），
#       另外装 Catppuccin 输入法主题 + WowType 命令行工具。
#
# 躲不掉的部分（nixpkgs 的 qt6Packages.fcitx5-with-addons 包装写死）：
#   fcitx5 内核 + fcitx5-gtk / fcitx5-qt IM 模块 + fcitx5-configtool，
#   所以不要再把它们重复列进 addons / systemPackages。
#
# Wayland 前提：waylandFrontend = true 时 nixpkgs 只设 XMODIFIERS，不设
#   GTK_IM_MODULE / QT_IM_MODULE；Wayland 原生应用（foot、GTK3、Qt6）通过
#   text-input-v3 直接交给 fcitx5 内核自带的 waylandim 前端，Xwayland 走 XIM。
{ pkgs, lib, config, inputs, ... }:

let
  # WowType（fcitx5 引擎，来自 flake input `wowtype`）。
  # 它 follows 系统的 nixpkgs，保证 addon 与 fcitx5 版本一致。
  wowtype = inputs.wowtype.packages.${pkgs.stdenv.hostPlatform.system}.default;
in

{
  config = lib.mkIf config.desktop.enableInputMethod {
    i18n.inputMethod = {
      enable = true;
      type = "fcitx5";
      fcitx5 = {
        waylandFrontend = true;

        # addons 是 fcitx5 loader 能加载的 .so 插件。注意: GTK/Qt IM 模块与
        # fcitx5-configtool 由 fcitx5-with-addons 包装无条件带上，不该重复列；
        # catppuccin-fcitx5 是主题数据包、不是 loader addon，放 systemPackages。
        addons = [
          pkgs.qt6Packages.fcitx5-chinese-addons   # 拼音引擎本体
          wowtype                                 # WowType 整句拼音（默认引擎）
        ];

        # 不写系统级 profile：Home Manager 层 home/common/input-method.nix 会写
        # ~/.config/fcitx5/profile，用户配置优先于 /etc/xdg 的系统兜底。
      };
    };

    # catppuccin-fcitx5 是配色主题；wowtype 带 wowtype-config / -check / -show
    environment.systemPackages = with pkgs; [
      catppuccin-fcitx5
      wowtype
    ];

    # 默认只链接 /share 顶层，不会自动链接深层子路径，所以显式声明
    environment.pathsToLink = [
      "/share/fcitx5/themes"
    ];

    # niri 不跑 XDG autostart，fcitx5 由 home/common/niri.nix 的
    # spawn-at-startup "fcitx5" "-d" 拉起
  };
}
