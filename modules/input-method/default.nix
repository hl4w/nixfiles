# 系统级输入法配置 - NixOS 26.05 标准配置（仅 Wayland）
# 参考: https://wiki.nixos.org/wiki/Fcitx5
#
# 引擎两档（desktop.inputMethodEngine）：
#   wowtype — 默认。WowType 整句拼音（fcitx5 addon，来自 flake input），
#             另外装 Catppuccin 输入法主题 + WowType 命令行工具
#   pinyin  — 最小档。只用 fcitx5-chinese-addons 自带拼音引擎，
#             不构建 WowType 整句模型、不装主题包（demo / VM 用）
#
# 两档都躲不掉的部分（nixpkgs 的 qt6Packages.fcitx5-with-addons 包装写死）：
#   fcitx5 内核 + fcitx5-gtk / fcitx5-qt IM 模块 + fcitx5-configtool
#   所以不要再把它们重复列进 addons / systemPackages。
#
# 为什么 pinyin 档在 Wayland 下就够用：
#   waylandFrontend = true 时 nixpkgs 只设 XMODIFIERS，不设 GTK_IM_MODULE /
#   QT_IM_MODULE；Wayland 原生应用（foot、GTK3、Qt6）通过 text-input-v3 直接
#   交给 fcitx5 内核自带的 waylandim 前端；Xwayland 应用走 XIM（内核自带）。
{ pkgs, lib, config, inputs, ... }:

let
  # WowType 智能拼音输入法（fcitx5 引擎，来自 flake input `wowtype`）
  # 与系统共用同一份 nixpkgs（inputs.nixpkgs.follows），保证 addon 与 fcitx5 版本一致
  wowtype = inputs.wowtype.packages.${pkgs.stdenv.hostPlatform.system}.default;

  isWowtype = config.desktop.inputMethodEngine == "wowtype";
in

{
  options.desktop.inputMethodEngine = lib.mkOption {
    type = lib.types.enum [ "wowtype" "pinyin" ];
    default = "wowtype";
    description = ''
      输入法引擎档位：
      - "wowtype" 整句拼音（flake input）+ Catppuccin 主题 + WowType 命令行工具
      - "pinyin"  仅 fcitx5-chinese-addons 自带拼音引擎（闭包最小，VM / 精简主机用）
      fcitx5 内核、GTK/Qt IM 模块、fcitx5-configtool 由 nixpkgs 的
      fcitx5-with-addons 包装提供，两档相同。
    '';
  };

  config = lib.mkIf config.desktop.enableInputMethod {
    # 核心输入法配置 - NixOS 会自动设置环境变量
    i18n.inputMethod = {
      enable = true;
      type = "fcitx5";
      fcitx5 = {
        waylandFrontend = true;   # Wayland 桌面支持

        # addons 是 fcitx5 loader 能加载的 .so 插件（输入法引擎、前端模块等）
        # 注意: GTK/Qt IM 模块（fcitx5-gtk / fcitx5-qt）和 fcitx5-configtool
        #       由 nixpkgs 的 qt6Packages.fcitx5-with-addons 包装无条件带上，
        #       不需要（也不该）重复列在这里；catppuccin-fcitx5 是**主题数据包**，
        #       不是 loader addon，放 systemPackages（见下方）
        addons =
          # 拼音引擎本体：两档共用（pinyin 档的全部内容）
          [ pkgs.qt6Packages.fcitx5-chinese-addons ]
          ++ lib.optionals isWowtype [
            wowtype                           # WowType 整句拼音（默认引擎）
          ];

        # 系统级默认 profile（/etc/xdg/fcitx5/profile）—— 只在 pinyin 档写：
        # wowtype 档的 profile 由 Home Manager 层 home/common/input-method.nix
        # 写到 ~/.config/fcitx5/profile（用户配置优先于 /etc/xdg 的系统兜底）
        settings.inputMethod =
          if isWowtype then { } else {
            GroupOrder."0" = "Default";
            "Groups/0" = {
              Name = "Default";
              "Default Layout" = "us";
              DefaultIM = "pinyin";
            };
            "Groups/0/Items/0" = { Name = "keyboard-us"; Layout = ""; };
            "Groups/0/Items/1" = { Name = "pinyin"; Layout = ""; };
          };
      };
    };

    # wowtype 档独有的附加包：
    #   catppuccin-fcitx5        Catppuccin 配色主题（latte/frappe/macchiato/mocha）
    #   wowtype                  wowtype-config / wowtype-check / wowtype-show
    # （fcitx5-configtool 由 fcitx5-with-addons 包装自带，无需再列）
    environment.systemPackages = lib.optionals isWowtype (with pkgs; [
      catppuccin-fcitx5
      wowtype
    ]);

    # pathsToLink: 把 catppuccin-fcitx5 包内的 share/fcitx5/themes 链接到系统路径
    # NixOS 默认只链接 /bin /lib /share 顶层，不会自动链接深层子路径
    environment.pathsToLink = lib.optionals isWowtype [
      "/share/fcitx5/themes"
    ];

    # 启动：niri 不跑 XDG autostart，fcitx5 由 home/common/niri-config.nix
    # 生成 spawn-at-startup "fcitx5" "-d" 拉起（见 home/common/niri.nix）。
  };
}
