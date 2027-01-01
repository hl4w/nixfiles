# anyrun 启动器 - Home Manager 配置（装包 + 落配置，不改键位）
#
# 为什么用 anyrun 而不是 rofi：rofi 1.7 的 listview 每行只有一个「单行 + 省略号」
# textbox，行高又是全局统一值（listview.c 的 element_height），做不出「应用名 +
# 下一行说明」；anyrun（GTK4 + layer-shell）每个 match 是垂直 box
# [title, description]，说明文字是一等公民（上游 src/plugin_box.rs 的 view! 定义）。
#
# 版本：nixpkgs 26.05 的 pkgs.anyrun 是 25.12.0 —— 配置格式是 RON
# （~/.config/anyrun/config.ron，不是老版本的 TOML），样式是 GTK4 CSS
# （~/.config/anyrun/style.css）；25.12.0 起还依赖 anyrun-provider 提供搜索结果，
# nixpkgs 的包装器已用 --prefix PATH 把它放进 PATH，无需额外配置。
#
# 插件是 .so（libapplications.so 等）：config.ron 里写相对路径时 anyrun 从
# <配置目录>/plugins/ 加载，这里把 ${pkgs.anyrun}/lib/ 下的 .so 软链过去 ——
# 路径由 pkgs 派生（不硬编码 /nix/store），该 .so 不存在时在 nixos-rebuild 阶段
# 就会报错，而不是运行时静默失败。
#
# 图标主题 Papirus-Dark 由 theme-gtk.nix 的 gtk.iconTheme 提供，GTK4 应用自动继承。
# 键位不改：niri / hyprland 的 apps.launcherBackend 默认 "anyrun"，显式设成
# "rofi" 才回退（rofi 包由 home/common/apps.nix 安装，用上游默认主题）。
#
# 电源项进搜索：额外往 ~/.local/share/applications/ 落四个 .desktop（锁屏/注销/
# 重启/关机），让 Mod+Space 的 applications 插件直接能搜到 —— 这是目前唯一的
# 电源菜单入口（原 Mod+P 的 rofi powermenu 已移除）。
{ pkgs, lib, osConfig, ... }:

let
  # 为什么用 .desktop 而不是在 config.ron 里多挂一个插件：config.ron 只能声明
  # 「启动时加载哪些插件」，一个实例内各插件的结果按插件分组显示，没有「把四个
  # 固定项并进 applications 列表」的开关；applications 插件本身会扫 XDG data
  # 目录，所以最省事的做法是让这四项变成它眼里的「应用」。
  #
  # 已核实的收录条件（v25.12.0 的 plugins/applications/src/scrubber.rs）：
  #   - 先读 $XDG_DATA_DIRS/*/applications/，再读 $XDG_DATA_HOME/applications/
  #     （未设置时回退 $HOME/.local/share/applications/），后者同名覆盖前者；
  #   - 只收 [Desktop Entry] 段里 Type=Application 的条目；
  #   - NoDisplay 缺省即收录，显式写 NoDisplay=true 会被跳过（这里不写）；
  #   - 标题取 Name，说明取 Comment（applications.ron 里 hide_description=false，
  #     Comment 就是结果下面那行灰字）；
  #   - 模糊匹配同时看 Name / Comment / Keywords（lib.rs 的 get_matches），
  #     所以中文名 + 英文 Keywords 可以两种语言都搜到；
  #   - Exec 先抹掉 %f/%u 等字段码，再整串交给 `sh -c` 执行（lib.rs 的 handler）。
  #
  # 落盘位置：HM 的 xdg.dataFile 写到 xdg.dataHome（默认 ~/.local/share，与是否
  # 开启 xdg.enable 无关），正是上面 anyrun 的回退路径，不需要额外设 XDG_DATA_HOME。
  #
  # $USER：desktop entry 规范里 Exec 不经过 shell，所以注销那条显式用
  # `sh -c "..."` 包一层，不依赖 anyrun「顺手 sh -c」这个实现细节。引号必须用
  # 双引号 —— 规范只认双引号与反斜杠转义，单引号在按规范解析的启动器
  # （KDE / GLib 的 g_shell_parse_argv）里不被剥离，会连同引号一起当作参数。
  # server 主机不 import modules/desktops/desktop.nix，osConfig 里没有 desktop 子树，
  # 用 attrByPath 安全取值；null 表示没有桌面会话，不生成锁屏项。
  lockCmd = lib.attrByPath [ "desktop" "lockCommand" ] null osConfig;

  powerEntries =
    lib.optionalAttrs (lockCmd != null) {
      lock = {
        name = "锁屏";
        comment = "锁定屏幕（跟随 desktop.shell 自带的锁屏）";
        icon = "system-lock-screen";
        # Keywords 用分号分隔、以分号结尾（Desktop Entry 规范）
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
