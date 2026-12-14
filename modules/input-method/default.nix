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
            wowtype                         # WowType 整句拼音（默认引擎，HM 层声明式 profile 配置）
          ];
        };
      };
    };

    # Catppuccin 主题数据包 —— 即使 Wayland 下 classicui 不默认加载也保留，
    # 以后手动启用 classicui 时立刻有主题可用
    environment.systemPackages = with pkgs; [
      catppuccin-fcitx5               # Catppuccin 配色主题（latte/frappe/macchiato/mocha）
      qt6Packages.fcitx5-configtool   # GUI 配置工具
      wowtype                         # wowtype-config / wowtype-check / wowtype-show
    ];

    # pathsToLink: 把 catppuccin-fcitx5 包内的 share/fcitx5/themes 链接到系统路径
    # NixOS 默认只链接 /bin /lib /share 顶层，不会自动链接深层子路径
    environment.pathsToLink = [
      "/share/fcitx5/themes"
    ];

    # 默认引擎 WowType + 输入法列表由 Home Manager 层
    # home/common/input-method.nix 声明式配置（HM settings.inputMethod），
    # 生成 ~/.config/fcitx5/profile，替代原先的 wowtype-config --add-to-group 手动步骤。
    # classicui 主题也由 HM settings.addons.classicui.globalSection 声明。
  };
}
