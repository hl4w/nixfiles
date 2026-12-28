# Home Manager 输入法配置 — Fcitx5 声明式配置
# 系统级 fcitx5 框架在 modules/input-method/default.nix（NixOS 层），
# 用户态配置在本文件（HM 层）。HM release-26.05 提供完整的 i18n.inputMethod.fcitx5 模块。
#
# WowType 默认引擎和 classicui 主题都用 HM 原生 settings 声明式管理，
# 不再需要手动执行 `wowtype-config --add-to-group`（两者生成同一个文件 ~/.config/fcitx5/profile）。
#
# Wayland 下 fcitx5 默认走 waylandim（不是 classicui），classicui.conf 只在
# 用户手动在 fcitx5-configtool 里启用 classicui 时生效。主题配置保留以便随时可用。
#
# catppuccin-fcitx5 主题格式: catppuccin-{flavor}-{accent}
#   flavor: latte (浅) / frappe / macchiato / mocha (最深)
#   accent: mauve / rosewater / pink / flamingo / red / maroon / peach /
#           yellow / green / teal / sky / sapphire / blue / lavender
{ lib, osConfig, ... }:

{
  # 与 NixOS 层的 lib.mkIf config.desktop.enableInputMethod 对齐：
  # 系统层没启用输入法时（nixfiles.locale = "en_US" 的桌面机默认如此）
  # 不再写这份用户态 profile / 主题，否则会留下一份指向未安装引擎（wowtype）的
  # ~/.config/fcitx5/profile。旧版靠 demo 不 import 本文件来规避，install.sh
  # 生成的主机（import home/common/default.nix）则绕不过去。
  # osConfig.desktop 在 server 主机上整体不存在，用 attrByPath 安全取默认 false，
  # 不能用 `osConfig.desktop.enableInputMethod or false`（缺 desktop 子树会报错）。
  config = lib.mkIf (lib.attrByPath [ "desktop" "enableInputMethod" ] false osConfig) {
    # ① 声明式配置输入法列表 + 默认引擎（替代手动 wowtype-config --add-to-group）
    #    生成 ~/.config/fcitx5/profile — HM 完全覆盖，不是追加
    i18n.inputMethod.fcitx5.settings.inputMethod = {
      GroupOrder."0" = "Default";
      "Groups/0" = {
        Name = "Default";
        "Default Layout" = "us";
        DefaultIM = "wowtype";                 # ← WowType 设为默认引擎
      };
      "Groups/0/Items/0" = { Name = "keyboard-us"; Layout = ""; };
      "Groups/0/Items/1" = { Name = "wowtype"; Layout = ""; };
    };

    # ② classicui 主题（HM 原生方式替代 xdg.configFile."fcitx5/conf/classicui.conf"）
    #    生成 ~/.config/fcitx5/conf/classicui.conf，INI [ClassicUI] section
    #    mocha 是 Catppuccin 最深色 flavor，mauve 为 accent
    i18n.inputMethod.fcitx5.settings.addons.classicui.globalSection.Theme =
      "catppuccin-mocha-mauve";
  };
}
