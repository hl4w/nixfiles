# Niri 配置生成器（输出 config.kdl 文本）
#
# 单独成文件的原因：
#   Home Manager 用它生成 ~/.config/niri/config.kdl；flake 的 checks
#   （lib/checks/niri.nix）直接取 HM 真实写出的那份文本跑 niri validate，
#   不存在需要手工同步的参数副本。若校验的是另一套手抄 KDL，等于没校验。
#
# 参数只有标量/字符串，不引入 attrs 类型 option（原因见 theme-options.nix）：
#   accentHex / inactiveHex — 跨层共享主色
#   apps                    — 应用命令（terminal / fileManager / launcher / editor /
#                             browser / lock）；某个值为 null 时对应 bind 整条不生成
#   polkitAgent             — polkit 认证代理路径；null = 不 spawn
#   imeArgs                 — 输入法自启参数（如 [ "fcitx5" "-d" ]）；null = 不 spawn
#   outputName / outputScale — output 块；name = null 时不生成
#   cornerRadius            — 窗口圆角半径（window-rule geometry-corner-radius）；0 = 直角
#   focusRingWidth          — 聚焦环宽度（layout.focus-ring.width）
#   borderWidth             — 常驻边框宽度（layout.border.width）
#   focusFollowsMouse       — 悬停即聚焦（input.focus-follows-mouse）
#   focusFollowsMouseMaxScroll — 允许为聚焦而滚动视口的最大比例（"0%" = 只聚焦已可见窗口）
{ lib
, accentHex
, inactiveHex
, apps
, polkitAgent ? null
, imeArgs ? null
, outputName ? null
, outputScale ? 1.0
, cornerRadius ? 8.0
, focusRingWidth ? 1.0
, borderWidth ? 1.0
, focusFollowsMouse ? false
, focusFollowsMouseMaxScroll ? "0%"
}:

let
  # KDL 数值格式化：toString 对 float 会输出 6 位小数（8.0 → "8.000000"），
  # 整数值先 floor 回 int 再去掉尾巴，保持生成出来的配置可读。
  num = v: if v == builtins.floor v then toString (builtins.floor v) else toString v;
  # 应用启动 bind：命令为 null 时返回空串。
  # 主机没装对应程序时把 apps.<key> 设 null，生成阶段直接跳过绑定，而不是留死键。
  # 统一用 spawn-sh：允许命令带参数（例如 "rofi -show drun"、"foot -e nvim"）。
  appBind = key: cmd:
    lib.optionalString (cmd != null) ''
      ${key} { spawn-sh "${cmd}"; }
    '';

  appBinds =
    appBind "Mod+Return" apps.terminal
    + appBind "Mod+E" apps.fileManager
    + appBind "Mod+Space" apps.launcher
    + appBind "Mod+C" apps.editor
    + appBind "Mod+B" apps.browser
    + appBind "Mod+Escape" apps.lock;

  outputBlock = lib.optionalString (outputName != null) ''
    output "${outputName}" {
      scale ${toString outputScale}
    }

  '';

  polkitBlock = lib.optionalString (polkitAgent != null) ''
    spawn-at-startup "${polkitAgent}"

  '';

  # anyrun 守护进程：只在启动器后端是 anyrun 时拉起。
  # 不跑 daemon 时 anyrun 会以 standalone 模式启动 —— 剪贴板功能不可用、
  # 启动更慢（每次重新扫描 desktop 文件），并有告警。
  anyrunDaemonBlock = lib.optionalString (apps.launcherBackend == "anyrun") ''
    spawn-at-startup "anyrun" "daemon"

  '';

  # KDL 的 spawn-at-startup 接收多个独立字符串参数（不是 shell 命令）：
  # 因此 imeArgs 是字符串列表，逐项加引号拼成 "fcitx5" "-d"
  # （用普通双引号字符串拼接，避免在缩进字符串里再嵌一层缩进字符串）
  imeBlock = lib.optionalString (imeArgs != null) ''
    spawn-at-startup ${lib.concatMapStringsSep " " (arg: "\"${arg}\"") imeArgs}

  '';

  # 窗口圆角：window-rule 的 geometry-corner-radius（niri 自 0.1.6 起支持，
  # flake 锁定的 niri 26.04 自然包含）。语义按官方文档：
  #   geometry-corner-radius 单独用时只让 border / focus-ring 跟着做圆角，
  #   要连窗口内容一起圆角必须同时 clip-to-geometry true。
  # 不带 match 的 window-rule 匹配所有窗口；cornerRadius 为 0 时整条规则不生成（直角）。
  cornerBlock = lib.optionalString (cornerRadius > 0) ''
    window-rule {
      geometry-corner-radius ${num cornerRadius}
      clip-to-geometry true
    }

  '';
in
''
  // Niri 配置（KDL 格式）
  // 由 home/common/niri-config.nix 生成（Home Manager 与 flake checks 共用）
  // Home Manager release-26.05 无 wayland.windowManager.niri 模块，只能落文件
  //
  // 键盘布局不在本文件写：niri 的 libxkbcommon 上下文在未配置 input.keyboard.xkb
  // 时读取 XKB_DEFAULT_*，唯一来源是 services.xserver.xkb（modules/desktops/desktop.nix）

  // ===== 显示器 =====
  // 连接器名用 niri msg outputs 查；outputName 为 null 时不生成该块
  ${outputBlock}
  // ===== 启动进程 =====
  // 桌面 Shell 改由 systemd user service 托管（graphical-session.target），
  // 这里不再 spawn-at-startup，避免同一进程两条启动路径。
  // polkit 认证代理必须显式启动，否则 GUI 提权操作会静默失败。
  // 输入法同理：niri 不跑 XDG autostart，fcitx5 只能靠这里拉起。
  ${polkitBlock}${imeBlock}${anyrunDaemonBlock}
  // ===== 输入 =====
  input {
    keyboard {
      // 不写 xkb 块 = 布局/变体/选项全部跟随 XKB_DEFAULT_*
      repeat-delay 300
      repeat-rate 40
      numlock
    }

    touchpad {
      tap
      natural-scroll
    }

    // 悬停即聚焦：鼠标移到窗口上就把键盘焦点切过去，不需要先点一下。
    // max-scroll-amount 限制"为聚焦而横向滚动视口"的幅度：
    //   "0%"（默认）= 只聚焦当前已可见的窗口，鼠标蹭到屏幕边缘不会把视口拉走；
    //   "10%"      = 允许小幅滚动后再聚焦。
    // 注意：niri 的 outputs-only 参数是 "next release" 才有的字段，
    //       本仓库锁定的版本没有它，写进去会让 niri validate 报未知字段。
    ${lib.optionalString focusFollowsMouse ''
      focus-follows-mouse max-scroll-amount="${focusFollowsMouseMaxScroll}"
    ''}
  }

  // ===== 杂项 =====
  // 让应用走服务端装饰：niri 自己画边框，标题栏风格统一
  prefer-no-csd
  // path 支持 ~ 和 strftime 占位符（目录由 HM activation 预先创建）
  screenshot-path "~/Pictures/Screenshots/Screenshot from %Y-%m-%d %H-%M-%S.png"

  // ===== 布局 =====
  layout {
    gaps 8

    // Focus ring（聚焦环，默认 on，配色来自 desktop.accentHex / inactiveHex）
    focus-ring {
      width ${num focusRingWidth}
      active-color "${accentHex}"
      inactive-color "${inactiveHex}"
    }

    // Border（始终可见的边框，默认 off —— 必须显式 on；颜色同 focus-ring）
    border {
      on
      width ${num borderWidth}
      active-color "${accentHex}"
      inactive-color "${inactiveHex}"
    }
  }

  // ===== 窗口圆角 =====
  // 全窗口生效的 window-rule（详见文件头 cornerRadius 参数）
  ${cornerBlock}
  // ===== 窗口背景模糊 =====
  // niri 26.04 起支持 background-effect（flake 锁定的 nixpkgs 26.05 内的版本即 26.04）。
  // 不写 match = 所有窗口生效；模糊范围是窗口几何区域背后，
  // 跟随上面 window-rule 的 geometry-corner-radius（12px 圆角）。
  // xray 保持默认（开）：只采样壁纸并复用缓存，几乎不增加 GPU 开销；
  // 代价是模糊的是壁纸而非下层窗口内容，且窗口不透明时完全看不到效果
  // （终端靠 foot 的 colors alpha 半透明，见 home/common/foot.nix）。
  // 注意：这不是"整屏壁纸模糊"，窗口之间的 gaps 与无窗口区域仍然清晰。
  window-rule {
    background-effect {
      blur true
    }
  }

  // ===== 启动器（anyrun）layer 模糊 =====
  // 上面那条是 window-rule，只作用于普通窗口，管不到 layer-shell 表面，
  // 所以 anyrun 必须单独用 layer-rule。
  // namespace 由 anyrun 自己设死为 "anyrun"（src/app.rs 的 set_namespace），
  // 可用 `niri msg layers` 核对。
  // 三个联动点：
  //   1. geometry-corner-radius 28 必须等于 style.css 里 box.main 的
  //      border-radius：niri 26.04 用它裁剪 layer 背后的模糊形状
  //      （src/layer/mapped.rs 把 rules.geometry_corner_radius 传进
  //      background_effect::render_for_tile），不写就是直角模糊块。
  //   2. xray false：默认 true 只采样壁纸、复用缓存，最省 GPU，但启动器背后
  //      若是窗口而不是壁纸，看到的是"壁纸的模糊"而不是"下层内容的模糊"。
  //      代价是非 xray 效果仍属实验性，图层开合动画期间会短暂消失
  //      （anyrun 是瞬时出现，实际观感影响很小）。想省 GPU 就删掉这行。
  //   3. 依赖 config.ron 的 close_on_click=false：为 true 时 anyrun 把表面
  //      撑成整屏，模糊也就覆盖整屏。
  layer-rule {
    match namespace="^anyrun$"
    geometry-corner-radius 28
    background-effect {
      blur true
      xray false
    }
  }

  // ===== 窗口规则 =====
  // 设置类/对话框类窗口平铺没有意义，默认浮动
  window-rule {
    match app-id="^(pavucontrol|nm-connection-editor|blueman-manager)$"
    open-floating true
  }

  // 终端默认半屏宽；Mod+R 仍可在预设列宽之间切换
  window-rule {
    match app-id="^foot$"
    default-column-width { proportion 0.5; }
  }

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
  //   focus-next-floating-window
  //
  // KDL 参数写法:
  //   spawn  "binary" "arg1"      — 多字符串，直接 exec
  //   spawn-sh "shell command"    — 一个字符串，走 sh -c
  //   focus-workspace 2           — 裸数字，WorkspaceReferenceArg::Index
  //   set-column-width "-10%"     — 带引号字符串，SizeChange

  binds {
    // ── 启动应用（apps.* 为 null 时整条不生成）─────────────────────────
  ${appBinds}
    Mod+Q           { close-window; }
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
    Mod+F           { toggle-window-floating; }
    // Hyprland 用 Shift+Return 做 fullscreen toggle；
    // Niri 官方默认是 Shift+F，这里保持与 Hyprland 物理键一致
    Mod+Shift+F     { fullscreen-window; }

    // ── 工作区（与 Hyprland SUPER+N / SUPER+SHIFT+N 同物理键）──────────────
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
    Mod+Ctrl+Page_Down  { move-column-to-workspace-down; }
    Mod+Ctrl+Page_Up    { move-column-to-workspace-up; }

    // ── 列宽预设切换（1/3 ↔ 1/2 ↔ 2/3 循环）──────────────────────────────
    Mod+R           { switch-preset-column-width; }

    // ── 列最大化（占满剩余空间）────────────────────────────────────────
    // Niri 默认 Mod+F，但我们 Mod+F 留给 toggle-window-floating
    Mod+Ctrl+F      { maximize-column; }

    // ── Consume / Expel（合并或拆出窗口到相邻列）──────────────────────────
    // Niri 默认 Mod+BracketLeft / Mod+BracketRight
    Mod+BracketLeft   { consume-or-expel-window-left; }
    Mod+BracketRight  { consume-or-expel-window-right; }

    // [Niri-only] resize（Hyprland 没有直接等价物）
    // set-column-width / set-window-height 接收 KDL 位置参数："-10%" / "+10%"
    Mod+Minus       { set-column-width "-10%"; }
    Mod+Equal       { set-column-width "+10%"; }
    Mod+Shift+Minus { set-window-height "-10%"; }
    Mod+Shift+Equal  { set-window-height "+10%"; }
    Mod+Ctrl+R      { reset-window-height; }
  }
''
