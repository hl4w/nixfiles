# anyrun 启动器 - Home Manager 配置
#
# 为什么引入 anyrun：rofi 1.7 的 listview 每行只有一个「单行 + 省略号」的
# textbox，行高又是全局统一值（listview.c 的 element_height），做不出
# 「应用名 + 下一行说明」；anyrun（GTK4 + layer-shell）的每个 match 是
# 垂直 box：[title, description]，说明文字是一等公民
# （上游 anyrun/src/plugin_box.rs 的 view! 定义）。
#
# 版本：nixpkgs 26.05 的 pkgs.anyrun 是 25.12.0 ——
#   - 配置格式是 **RON**（~/.config/anyrun/config.ron），不是老版本的 TOML
#   - 样式是 GTK4 CSS（~/.config/anyrun/style.css）
#   - 25.12.0 起还依赖 anyrun-provider 提供搜索结果，nixpkgs 的包装器已经
#     用 --prefix PATH 把它放进 PATH，无需额外配置
#
# 插件：plugin 是 .so（libapplications.so 等）。config.ron 里写相对路径时
# anyrun 从 <配置目录>/plugins/ 加载；这里把 ${pkgs.anyrun}/lib/ 下的 .so
# 软链过去 —— 路径由 pkgs 派生（不硬编码 /nix/store），且该 .so 不存在时
# 在 nixos-rebuild 阶段就会报错，而不是运行时静默失败。
#
# 图标主题：Papirus-Dark 由 theme-gtk.nix 的 gtk.iconTheme 提供，GTK4 应用
# （anyrun）自动继承，这里不重复声明。
#
# 启动：本文件只负责「装包 + 落配置」，不改任何键位。
#   niri.apps.launcherBackend / hyprland.apps.launcherBackend 默认仍是 "rofi"，
#   显式改成 "anyrun" 才切换；rofi 保留（电源菜单仍走 rofi -dmenu，也留作回退）。
{ pkgs, ... }:

{
  home.packages = [ pkgs.anyrun ];

  xdg.configFile = {
    "anyrun/config.ron".source = ./anyrun/config.ron;
    "anyrun/style.css".source = ./anyrun/style.css;
    "anyrun/applications.ron".source = ./anyrun/applications.ron;

    # 插件动态库：来源是 pkgs.anyrun（跟包版本走，不写死 store 路径）
    "anyrun/plugins/libapplications.so".source = "${pkgs.anyrun}/lib/libapplications.so";
  };
}
