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

    // ===== 布局 =====
    layout {
      gaps 8
      border-width 2
    }

    // ===== 配色 =====
    border-color "rgba(34, 197, 94)"
    inactive-border-color "rgba(71, 85, 105)"

    // ===== 字体 =====
    font {
      family "JetBrainsMono Nerd Font"
      size 14
    }

    // ===== 工作区条 =====
    workspace-strip {
      position top
      show-workspace-numbers
      show-window-titles
    }

    // ===== 快捷键 =====
    // 与 Hyprland (home/common/hyprland.nix) 相同物理键位映射
    //
    // Niri dispatcher 名称（与 Hyprland dsp.xxx 不同）：
    //   close-window, quit, spawn, spawn-sh,
    //   focus-column-left/right, focus-window-up/down,
    //   move-column-left/right, move-window-up/down,
    //   toggle-floating, toggle-fullscreen, toggle-overview,
    //   focus-workspace-by-index, move-column-to-workspace-by-index,
    //   focus-workspace-up/down, show-hotkey-overlay
    //
    // spawn vs spawn-sh:
    //   spawn  "binary" "arg1" "arg2"  — 直接 exec，每个参数单独字符串
    //   spawn-sh "shell command"        — 走 sh -c，适合管道/引号/变量
    //
    // resize / swap 等动作 Hyprland 用鼠标或方向键，Niri 有自己的处理方式，
    // 见下方 [Niri-only] 注释段。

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
      Mod+F           { toggle-floating; }
      // Hyprland 用 Shift+Return 做 fullscreen toggle，
      // Niri 默认是 Shift+F。为了统一用 Shift+F（更直观），
      // 如果希望完全对齐 Hyprland，可以改成 Mod+Shift+Return
      Mod+Shift+F     { toggle-fullscreen; }

      // ── 工作区（与 Hyprland SUPER+N / SUPER+SHIFT+N 同物理键）──────────────
      // SUPER+1..5  = 切换到工作区
      // SUPER+SHIFT+1..5 = 把当前列移到工作区
      Mod+1           { focus-workspace-by-index "1"; }
      Mod+2           { focus-workspace-by-index "2"; }
      Mod+3           { focus-workspace-by-index "3"; }
      Mod+4           { focus-workspace-by-index "4"; }
      Mod+5           { focus-workspace-by-index "5"; }

      Mod+Shift+1     { move-column-to-workspace-by-index "1"; }
      Mod+Shift+2     { move-column-to-workspace-by-index "2"; }
      Mod+Shift+3     { move-column-to-workspace-by-index "3"; }
      Mod+Shift+4     { move-column-to-workspace-by-index "4"; }
      Mod+Shift+5     { move-column-to-workspace-by-index "5"; }

      // ── 工作区上下切换（滚轮）──────────────────────────────────────────
      Mod+WheelScrollDown   { focus-workspace-down; }
      Mod+WheelScrollUp     { focus-workspace-up; }

      // ── 其他 Niri 默认有用键 ──────────────────────────────────────────
      Mod+D           { toggle-overview; }
      Mod+Shift+Slash { show-hotkey-overlay; }

      // [Niri-only] resize（Hyprland 没有直接等价物）
      //   - / = 列宽缩放，  Shift+ = 窗口高度缩放
      //   Ctrl+R = 重置窗口高度为自动
      Mod+Minus       { decrease-column-width "10%"; }
      Mod+Equal       { increase-column-width "10%"; }
      Mod+Shift+Minus { decrease-window-height "10%"; }
      Mod+Shift+Equal  { increase-window-height "10%"; }
      Mod+Ctrl+R      { reset-window-height; }
    }
  '';
}
