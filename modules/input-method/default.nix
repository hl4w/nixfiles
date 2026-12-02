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
          # addons 是 fcitx5 loader 能加载的 .so 插件（输入法引擎、前端模块等）
          # catppuccin-fcitx5 是**主题数据包**（不是 loader addon），放到 systemPackages + pathsToLink
          addons = with pkgs; [
            qt6Packages.fcitx5-chinese-addons # 中文扩展（云拼音、仓颉等，WowType 已提供核心拼音）
            fcitx5-gtk                       # GTK 应用支持
            qt6Packages.fcitx5-qt           # Qt6 应用支持（NixOS 26.05）
            wowtype                         # WowType 整句拼音（需首次执行 wowtype-config --add-to-group）
          ];
        };
      };
    };

    # Catppuccin 主题数据包暂时不放 —— Wayland 下 classicui 不默认加载，
    # pathsToLink 未生效，主题文件即使在 store 里也不会被 waylandim 使用。
    # 如果以后需要 classicui 样式：catppuccin-fcitx5 + classicui.conf + 手动启用 classicui
    environment.systemPackages = with pkgs; [
      qt6Packages.fcitx5-configtool   # GUI 配置工具
      wowtype                         # wowtype-config / wowtype-check / wowtype-show
    ];

    # 首次启用 WowType：部署后执行一次 `wowtype-config --add-to-group`
    # 把 WowType 写入 fcitx5 的输入法列表（写入 ~/.config/fcitx5/profile，运行时状态，
    # 不在本仓库声明式管理范围内），随后 `fcitx5 -r` 或重新登录生效。
  };
}
