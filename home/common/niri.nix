# Niri 窗口管理器 - Home Manager 配置
#
# 注意: Home Manager release-26.05 没有 wayland.windowManager.niri 模块
#       （modules/services/window-managers/ 目录下无 niri.nix）。
#       因此改用 xdg.configFile 直接生成 ~/.config/niri/config.kdl（KDL 格式）。
#
# 系统级配置（安装包、桌面会话）在 modules/desktops/niri.nix
# 通过 programs.niri.enable = true 管理。
#
# 快捷键与 Hyprland (home/common/hyprland.nix) 保持相同的物理键位：
#   Mod = Super on TTY（等价于 Hyprland 的 SUPER）
#   差异说明见每个 Niri 独有的 dispatcher 注释
#
# 配色（border-color 等）也合并在此文件，因为 KDL 配置是单一文件，
# 不能像 attrset 那样由多个模块自动 merge。
{ pkgs, ... }:

{
  xdg.configFile."niri/config.kdl".text = ''
    // Niri 配置（KDL 格式）
    // 由 home/common/niri.nix 通过 xdg.configFile 生成
    // Home Manager release-26.05 无 wayland.windowManager.niri 模块
    //
    // 参考 default-config.kdl 的完整顶层节点列表（缩进 0）:
    //   input {}, layout {}, spawn-at-startup "...", spawn-sh-at-startup "...",
    //   hotkey-overlay {}, screenshot-path "...", animations {},
    //   window-rule {}, binds {}
    //
    // 注意 layout {} 内部还可嵌套子块:
    //   focus-ring {}, border {}, shadow {}, struts {}, preset-column-widths {}
    //   这些不是顶层节点！它们是 layout 的子节点。
    //
    // Niri 没有内置字体 / workspace-strip —— 字体靠 GTK/Qt 环境变量，
    // workspace 条用外部 waybar/ags。

    // ===== 布局 =====
    layout {
      gaps 8

      // Focus ring（聚焦环，默认 on，active-color / inactive-color 控制颜色）
      focus-ring {
        width 2
        active-color "#22c55e"
        inactive-color "#475569"
      }

      // Border（始终可见的边框，默认 off —— 必须显式 on）
      border {
        on
        width 2
        active-color "#22c55e"
        inactive-color "#475569"
      }
    }

    // ===== 启动进程 =====
    // spawn-at-startup "waybar"  // 需要的话启用外部 bar
    // Niri 原生支持 xdg-desktop-autostart（Noctalia 就是靠这个启动的）

    // ===== 快捷键 =====
    // 与 Hyprland (home/common/hyprland.nix) 相同物理键位映射
    //
    // Niri dispatcher 名来自 niri_ipc Action enum (Rust PascalCase → kebab-case):
    //   close-window, quit, spawn, spawn-sh,
    //   focus-column-left/right, focus-window-up/down,
    //   move-column-left/right, move-window-up/down,
    //   toggle-window-floating, fullscreen-window, toggle-overview,
    //   focus-workspace, move-column-to-workspace,
    //   focus-workspace-up/down, show-hotkey-overlay,
    //   set-column-width, set-window-height, reset-window-height,
    //   move-column-to-workspace-down/up, switch-preset-column-width,
    //   maximize-column, consume-or-expel-window-left/right,
    //   focus-next-floating-window, focus-next-tiling-window  (TODO: 待确认)
    //
    // KDL 参数写法（来自 default-config.kdl + 官方 wiki）:
    //   spawn  "binary" "arg1" "arg2"  — 多字符串，直接 exec
    //   spawn-sh "shell command"        — 一个字符串，走 sh -c
    //   focus-workspace 2               — 裸数字，WorkspaceReferenceArg::Index
    //   set-column-width "-10%"         — 带引号字符串，SizeChange

    binds {
      // ── 启动应用（与 Hyprland SUPER 同物理键）────────────────────────
      Mod+Q           { close-window; }
      Mod+E           { spawn "nemo"; }
      // rofi 带空格参数 → spawn-sh 走 sh -c
      Mod+R           { spawn-sh "rofi -show drun -replace -i"; }
      Mod+Return      { spawn "foot"; }
      Mod+C           { spawn "codium"; }
      Mod+B           { spawn "firefox"; }
      Mod+P           { spawn-sh "powermenu"; }
      Mod+Shift+Q     { quit; }

      // ── 窗口移动（与 Hyprland SUPER+H/J/K/L 同物理键）───────────────────
      // Niri 把"移动"和"聚焦"分成不同 dispatcher，这里先聚焦再 move
      // H = 左,  L = 右,  J = 下,  K = 上
      Mod+H           { focus-column-left; }
      Mod+L           { focus-column-right; }
      Mod+J           { focus-window-down; }
      Mod+K           { focus-window-up; }

      // Ctrl+方向 = 物理移动（整列 / 窗口）
      // Hyprland 直接 move，Niri 需要单独的 move-column / move-window
      Mod+Ctrl+H      { move-column-left; }
      Mod+Ctrl+L      { move-column-right; }
      Mod+Ctrl+J      { move-window-down; }
      Mod+Ctrl+K      { move-window-up; }

      // ── 窗口状态（与 Hyprland 同物理键）─────────────────────────────────
      // Niri 官方名: toggle-window-floating / fullscreen-window
      Mod+F           { toggle-window-floating; }
      // Hyprland 用 Shift+Return 做 fullscreen toggle；
      // Niri 官方默认是 Shift+F，这里保持与 Hyprland 物理键一致
      Mod+Shift+F     { fullscreen-window; }

      // ── 工作区（与 Hyprland SUPER+N / SUPER+SHIFT+N 同物理键）──────────────
      // Niri 官方名不带 -by-index 后缀，且参数是位置参数（不是属性）
      // focus-workspace 1..5  = 切换到第 N 个工作区
      // move-column-to-workspace 1..5 = 把当前列移到第 N 个工作区
      Mod+1           { focus-workspace 1; }
      Mod+2           { focus-workspace 2; }
      Mod+3           { focus-workspace 3; }
      Mod+4           { focus-workspace 4; }
      Mod+5           { focus-workspace 5; }

      Mod+Shift+1     { move-column-to-workspace 1; }
      Mod+Shift+2     { move-column-to-workspace 2; }
      Mod+Shift+3     { move-column-to-workspace 3; }
      Mod+Shift+4     { move-column-to-workspace 4; }
      Mod+Shift+5     { move-column-to-workspace 5; }

      // ── 工作区上下切换（滚轮）──────────────────────────────────────────
      Mod+WheelScrollDown   { focus-workspace-down; }
      Mod+WheelScrollUp     { focus-workspace-up; }

      // ── 其他 Niri 默认有用键 ──────────────────────────────────────────
      Mod+D           { toggle-overview; }
      Mod+Shift+Slash { show-hotkey-overlay; }

      // ── 工作区上下滚动（整列移动到上/下一个工作区）───────────────────────
      // Hyprland 没有 move-column-to-workspace-down/up 等价物
      Mod+Ctrl+Page_Down  { move-column-to-workspace-down; }
      Mod+Ctrl+Page_Up    { move-column-to-workspace-up; }

      // ── 列宽预设切换（1/3 ↔ 1/2 ↔ 2/3 循环）──────────────────────────────
      // Niri 默认 Mod+R，但我们 Mod+R 留给 rofi
      Mod+Shift+R     { switch-preset-column-width; }

      // ── 列最大化（占满剩余空间）────────────────────────────────────────
      // Niri 默认 Mod+F，但我们 Mod+F 留给 toggle-window-floating
      Mod+Ctrl+F      { maximize-column; }

      // ── Consume / Expel（合并或拆出窗口到相邻列）──────────────────────────
      // Niri 默认 Mod+BracketLeft / Mod+BracketRight
      Mod+BracketLeft   { consume-or-expel-window-left; }
      Mod+BracketRight  { consume-or-expel-window-right; }

      // ── 窗口在 Floating ↔ Tiling 间切换焦点 ─────────────────────────────
      // 默认 Mod+Shift+V；dispatcher 名待确认（见下方注释）
      // TODO: 首次部署后在 VM 上跑 `niri msg action | head -80` 确认名
      // 当前猜测: focus-next-floating-window / focus-next-tiling-window
      // 临时占位，注释掉以免 parse error
      // Mod+Shift+V   { <dispatcher-name>; }

      // [Niri-only] resize（Hyprland 没有直接等价物）
      // set-column-width / set-window-height 接收 KDL 位置参数："-10%" / "+10%"
      Mod+Minus       { set-column-width "-10%"; }
      Mod+Equal       { set-column-width "+10%"; }
      Mod+Shift+Minus { set-window-height "-10%"; }
      Mod+Shift+Equal  { set-window-height "+10%"; }
      Mod+Ctrl+R      { reset-window-height; }
    }
  '';
}
