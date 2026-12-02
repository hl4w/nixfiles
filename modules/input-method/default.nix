# 系统级输入法配置 - NixOS 26.05 标准配置（仅 Wayland）
# 参考: https://wiki.nixos.org/wiki/Fcitx5
#
# 当前输入法引擎为 WowType（整句拼音，fcitx5 addon，来自 flake input），
# 因此不再需要 RIME / oh-my-rime，相关 addon、flake input、home/common/input.nix 已移除。
{ pkgs, lib, config, inputs, ... }:

let
  # WowType 智能拼音输入法（fcitx5 引擎，来自 flake input `wowtype`）
  # 与系统共用同一份 nixpkgs（inputs.nixpkgs.follows），保证 addon 与 fcitx5 版本一致
  wowtype = inputs.wowtype.packages.${pkgs.stdenv.hostPlatform.system}.default;
in

{
  config = lib.mkIf config.desktop.enableInputMethod {
    # 核心输入法配置 - NixOS 会自动设置环境变量
    i18n = {
      inputMethod = {
        enable = true;
        type = "fcitx5";
        fcitx5 = {
          waylandFrontend = true;   # Wayland 桌面支持
          # addons 会自动处理依赖，无需手动添加到 systemPackages
          addons = with pkgs; [
            qt6Packages.fcitx5-chinese-addons # 中文扩展（云拼音、仓颉等，WowType 已提供核心拼音）
            fcitx5-gtk                       # GTK 应用支持
            qt6Packages.fcitx5-qt           # Qt6 应用支持（NixOS 26.05）
            catppuccin-fcitx5               # Catppuccin 配色主题（latte/frappe/macchiato/mocha）
            wowtype                         # WowType 整句拼音（需首次执行 wowtype-config --add-to-group）
          ];
        };
      };
    };

    # GUI 配置工具 + WowType 命令行工具
    environment.systemPackages = with pkgs; [
      qt6Packages.fcitx5-configtool  # GUI 配置工具
      wowtype                        # wowtype-config / wowtype-check / wowtype-show
    ];

    # Catppuccin 主题 —— 写入 classicui.conf
    # 可选值: latte / frappe / macchiato / mocha × 14 种 accent (mauve 是默认)
    # catppuccin-fcitx5 包提供主题文件，本文件只负责告诉 classicui 用哪个
    xdg.configFile."fcitx5/conf/classicui.conf".text = ''
      [ClassicUI]
      Theme=catppuccin-mocha-mauve
    '';

    # 首次启用 WowType：部署后执行一次 `wowtype-config --add-to-group`
    # 把 WowType 写入 fcitx5 的输入法列表（写入 ~/.config/fcitx5/profile，运行时状态，
    # 不在本仓库声明式管理范围内），随后 `fcitx5 -r` 或重新登录生效。
  };
}
