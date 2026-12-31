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
#   niri.apps.launcherBackend / hyprland.apps.launcherBackend 默认 "anyrun"，
#   显式设成 "rofi" 才回退（rofi 包由 home/common/apps.nix 安装，用上游默认主题）。
#
# 电源项进搜索：本文件额外往 ~/.local/share/applications/ 落四个 .desktop
#   （锁屏/注销/重启/关机），让 Mod+Space 的 applications 插件直接能搜到 ——
#   这是目前唯一的电源菜单入口（原 Mod+P 的 rofi powermenu 已移除）。
#   详见下方 powerEntries 之前的注释。
{ pkgs, lib, osConfig, ... }:

let
  # ==================== 电源项 .desktop 条目 ====================
  # 为什么是 .desktop，而不是在 config.ron 里多挂一个插件：
  #   anyrun 的 config.ron 只能声明「启动时加载哪些插件」，一个实例内的所有插件
  #   结果是按插件分组显示的，没有「把四个固定项并进 applications 列表」的开关；
  #   applications 插件本身就会扫 XDG data 目录，所以最省事的做法是让这四项
  #   变成它眼里的「应用」。
  #
  # 已核实的收录条件（v25.12.0 的 plugins/applications/src/scrubber.rs）：
  #   - 先读 $XDG_DATA_DIRS/*/applications/，再读 $XDG_DATA_HOME/applications/
  #     （未设置 XDG_DATA_HOME 时回退 $HOME/.local/share/applications/），
  #     而且后读的那一批是同名覆盖关系 —— 用户目录优先级更高；
  #   - 只收 [Desktop Entry] 段里 Type=Application 的条目；
  #   - NoDisplay 缺省即收录，显式写 NoDisplay=true 会被跳过（这里不写它）；
  #   - 标题取 Name，说明取 Comment —— applications.ron 里 hide_description=false，
  #     Comment 就是结果下面那行灰字；
  #   - 模糊匹配同时看 Name / Comment / Keywords（lib.rs 的 get_matches），
  #     所以中文名 + 英文 Keywords 可以两种语言都搜到；
  #   - Exec 先抹掉 %f/%u 等字段码，再整串交给 `sh -c` 执行
  #     （plugins/applications/src/lib.rs 的 handler）。
  #
  # 落盘位置：home-manager 的 xdg.dataFile 写到 xdg.dataHome（默认
  #   ~/.local/share，与是否开启 xdg.enable 无关），与上面 anyrun 的回退路径
  #   是同一个目录，所以不需要额外设 XDG_DATA_HOME。
  #
  # $USER：desktop entry 规范里 Exec 不经过 shell，所以注销那条显式用
  #   `sh -c "..."` 包一层，不依赖 anyrun「顺手 sh -c」这个实现细节。
  #   引号必须用双引号 —— Desktop Entry 规范的 Exec 只认双引号与反斜杠转义，
  #   单引号在按规范解析的启动器（KDE / GLib 的 g_shell_parse_argv）里不被剥离，
  #   会连同引号一起当成参数传给 sh；双引号在 Nix 里用 '' 字符串包住即可原样保留。
  # server 主机不 import modules/desktops/desktop.nix，osConfig 里没有 desktop 子树，
  # 用 attrByPath 安全取值；null 表示没有桌面会话，不生成锁屏项。
  lockCmd = lib.attrByPath [ "desktop" "lockCommand" ] null osConfig;

  powerEntries =
    lib.optionalAttrs (lockCmd != null) {
      lock = {
        name = "锁屏";
        comment = "锁定屏幕（跟随 desktop.shell 自带的锁屏）";
        icon = "system-lock-screen";
        # Keywords 用分号分隔、以分号结尾（Desktop Entry 规范），
        # applications 插件对 Name / Comment / Keywords 都做模糊匹配，
        # 所以中文名也能用英文单词搜到
        keywords = "锁屏;锁;lock;lockscreen;screen;";
        exec = lockCmd;
      };
    }
    // {
      logout = {
        name = "注销";
        comment = "退出当前用户的图形会话";
        icon = "system-log-out";
        keywords = "注销;登出;退出;logout;log out;signout;sign out;exit;";
        exec = ''sh -c "${pkgs.systemd}/bin/loginctl terminate-user $USER"'';
      };
      reboot = {
        name = "重启";
        comment = "重启系统";
        icon = "system-reboot";
        keywords = "重启;重新启动;reboot;restart;";
        exec = "${pkgs.systemd}/bin/systemctl reboot";
      };
      shutdown = {
        name = "关机";
        comment = "关闭系统";
        icon = "system-shutdown";
        keywords = "关机;关闭;shutdown;poweroff;power off;halt;";
        exec = "${pkgs.systemd}/bin/systemctl poweroff";
      };
    };
in
{
  home.packages = [ pkgs.anyrun ];

  xdg.configFile = {
    "anyrun/config.ron".source = ./anyrun/config.ron;
    "anyrun/style.css".source = ./anyrun/style.css;
    "anyrun/applications.ron".source = ./anyrun/applications.ron;

    # 插件动态库：来源是 pkgs.anyrun（跟包版本走，不写死 store 路径）
    "anyrun/plugins/libapplications.so".source = "${pkgs.anyrun}/lib/libapplications.so";
  };

  # 四个电源项：文件名用 ASCII，Name/Comment/Keywords 用中英混排
  # （展示走 Name，搜索同时匹配 Name / Comment / Keywords）
  xdg.dataFile = lib.mapAttrs' (
    slug: entry:
    lib.nameValuePair "applications/power-${slug}.desktop" {
      text = ''
        [Desktop Entry]
        Type=Application
        Name=${entry.name}
        Comment=${entry.comment}
        Keywords=${entry.keywords}
        Icon=${entry.icon}
        Exec=${entry.exec}
        Terminal=false
      '';
    }
  ) powerEntries;
}
