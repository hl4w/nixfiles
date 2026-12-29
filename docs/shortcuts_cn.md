# HL4W NixOS Configuration - 快捷键参考

**Version: v26.05.05**（锁定 NixOS 26.05；版本号规则以 [flake.nix](../flake.nix) 头部注释为准）

本文档说明 Hyprland 与 Niri 窗口管理器的快捷键配置，与 `home/common/hyprland.nix` / `home/common/niri.nix` 中的实际配置逐项对应。两个窗口管理器默认均提供 5 个工作区。

> 自 Hyprland 0.55 起，配置格式为 **Lua**（Home Manager `configType = "lua"`，生成 `~/.config/hypr/hyprland.lua`）；下表的「Hyprland 命令」列对应 Lua dispatcher `hl.dsp.*`。

---

## Hyprland 快捷键

**配置摘要**：Lua 配置格式；master 布局，gaps 5/10（内 / 外），边框 2px，圆角 12px，启用模糊与阴影；动画启用（windows / fade / workspaces，速度 7）；XWayland 启用。

### 基础操作

| 快捷键 | 功能 | Lua dispatcher |
|--------|------|----------------|
| `Super + Q` | 关闭活动窗口 | `hl.dsp.window.close()` |
| `Super + E` | 打开文件管理器 | `hl.dsp.exec_cmd("nemo")` |
| `Super + Space` | 打开应用启动器 | `hl.dsp.exec_cmd("anyrun")`（默认；`launcherBackend = "rofi"` 时为 `hl.dsp.exec_cmd("rofi -show drun -replace -i -p '搜索' -mesg 'Enter 启动 · Esc 取消'")`） |
| `Super + Return` | 打开终端 | `hl.dsp.exec_cmd("foot")` |
| `Super + B` | 打开浏览器 | `hl.dsp.exec_cmd("firefox")`（`hyprland.apps.browser`，设 null 则不生成） |
| `Super + C` | 打开编辑器 | `hl.dsp.exec_cmd("foot -e nvim")`（`hyprland.apps.editor`，默认 null → 不绑定） |
| `Super + P` | 打开电源菜单 | `hl.dsp.exec_cmd("powermenu")`（`hyprland.apps.powerMenu`，设 null 则不生成） |
| `Super + Escape` | 锁屏 | `hl.dsp.exec_cmd("noctalia-shell ipc call lockScreen lock")`（`hyprland.apps.lock`，默认取 `desktop.lockCommand`；DMS 主机为 `dms ipc call lock lock`，设 null 则不生成） |

### 窗口移动（方向键 = hjkl）

| 快捷键 | 功能 | Lua dispatcher |
|--------|------|----------------|
| `Super + H` | 窗口左移 | `hl.dsp.window.move({ direction = "left" })` |
| `Super + J` | 窗口下移 | `hl.dsp.window.move({ direction = "down" })` |
| `Super + K` | 窗口上移 | `hl.dsp.window.move({ direction = "up" })` |
| `Super + L` | 窗口右移 | `hl.dsp.window.move({ direction = "right" })` |

### 窗口大小调整（每次 ±10px）

| 快捷键 | 功能 | Lua dispatcher |
|--------|------|----------------|
| `Super + Shift + H` | 向左缩窄宽度 | `hl.dsp.window.resize({ x = -10, y = 0, relative = true })` |
| `Super + Shift + J` | 向下增加高度 | `hl.dsp.window.resize({ x = 0, y = 10, relative = true })` |
| `Super + Shift + K` | 向上缩窄高度 | `hl.dsp.window.resize({ x = 0, y = -10, relative = true })` |
| `Super + Shift + L` | 向右增加宽度 | `hl.dsp.window.resize({ x = 10, y = 0, relative = true })` |

### 工作区操作（共 5 个）

| 快捷键 | 功能 | Lua dispatcher |
|--------|------|----------------|
| `Super + 1` – `Super + 5` | 切换到对应工作区 | `hl.dsp.focus({ workspace = N })` |
| `Super + Shift + 1` – `Super + Shift + 5` | 将活动窗口移动到对应工作区 | `hl.dsp.window.move({ workspace = N })` |

### 窗口状态

| 快捷键 | 功能 | Lua dispatcher |
|--------|------|----------------|
| `Super + F` | 切换浮动模式 | `hl.dsp.window.float({ action = "toggle" })` |
| `Super + Shift + Return` | 切换全屏 | `hl.dsp.window.fullscreen({ action = "toggle" })` |
| `Super + Shift + F` | 与下一个窗口交换位置 | `hl.dsp.window.swap({ next = true })` |

### 鼠标绑定

鼠标绑定通过 `hl.bind(..., { mouse = true; })` 注册。

| 鼠标按钮 | 功能 | Lua dispatcher |
|----------|------|----------------|
| `Super + 左键拖动` | 移动窗口 | `hl.dsp.window.drag()` |
| `Super + 中键拖动` | 调整窗口大小 | `hl.dsp.window.resize()` |
| `Super + 右键` | 切换浮动模式 | `hl.dsp.window.float({ action = "toggle" })` |

---

## Niri 快捷键

**配置摘要**：gaps 8px；focus-ring 与 border 各 1px（active = `desktop.accentHex`，inactive = `desktop.inactiveHex`）；窗口圆角 12px（`niri.cornerRadius`，0 = 直角）。Niri 是可滚动平铺窗口管理器，不内置工作区栏（workspace bar），需配合外部 waybar / ags 使用。

> Niri 没有 reload 快捷键，修改配置后需**登出 SDDM 再重新登录**。

### 基础操作

| 快捷键 | 功能 | KDL dispatcher |
|--------|------|----------------|
| `Mod + Return` | 打开终端 | `spawn "foot"` |
| `Mod + Space` | 打开应用启动器 | `spawn-sh "anyrun"`（默认；`launcherBackend = "rofi"` 时为 `spawn-sh "rofi -show drun -replace -i -p '搜索' -mesg 'Enter 启动 · Esc 取消'"`） |
| `Mod + E` | 打开文件管理器 | `spawn "nemo"` |
| `Mod + B` | 打开浏览器 | `spawn-sh "firefox"`（`niri.apps.browser`，设 null 则不生成） |
| `Mod + C` | 打开编辑器 | `spawn-sh "foot -e nvim"`（`niri.apps.editor`；默认 null，demo 已启用） |
| `Mod + P` | 打开电源菜单 | `spawn-sh "powermenu"`（`niri.apps.powerMenu`，设 null 则不生成） |
| `Mod + Escape` | 锁屏 | `spawn-sh "noctalia-shell ipc call lockScreen lock"`（`niri.apps.lock`，默认取 `desktop.lockCommand`；DMS 主机为 `dms ipc call lock lock`，设 null 则不生成） |
| `Mod + Q` | 关闭窗口 | `close-window` |
| `Mod + Shift + Q` | 退出 Niri | `quit` |

### 聚焦与移动（Niri 把聚焦与物理移动拆成独立 dispatcher）

| 快捷键 | 功能 | KDL dispatcher |
|--------|------|----------------|
| `Mod + H` / `Mod + L` | 聚焦左 / 右列 | `focus-column-left` / `focus-column-right` |
| `Mod + J` / `Mod + K` | 聚焦下 / 上窗口 | `focus-window-down` / `focus-window-up` |
| `Mod + Ctrl + H` / `Mod + Ctrl + L` | 整列左 / 右移 | `move-column-left` / `move-column-right` |
| `Mod + Ctrl + J` / `Mod + Ctrl + K` | 窗口下 / 上移 | `move-window-down` / `move-window-up` |

### 窗口状态

| 快捷键 | 功能 | KDL dispatcher |
|--------|------|----------------|
| `Mod + F` | 切换浮动 / 平铺 | `toggle-window-floating` |
| `Mod + Shift + F` | 全屏切换 | `fullscreen-window` |
| `Mod + Ctrl + F` | 列最大化（占满剩余空间） | `maximize-column` |
| `Mod + BracketLeft` | 向左合并 / 拆出窗口（Consume / Expel） | `consume-or-expel-window-left` |
| `Mod + BracketRight` | 向右合并 / 拆出窗口（Consume / Expel） | `consume-or-expel-window-right` |

### 工作区操作

| 快捷键 | 功能 | KDL dispatcher |
|--------|------|----------------|
| `Mod + 1` – `Mod + 5` | 切换到对应工作区 | `focus-workspace N` |
| `Mod + Shift + 1` – `Mod + Shift + 5` | 将当前列移到对应工作区 | `move-column-to-workspace N` |
| `Mod + WheelScrollUp` / `Mod + WheelScrollDown` | 上 / 下一个工作区 | `focus-workspace-up` / `focus-workspace-down` |
| `Mod + Ctrl + Page_Up` / `Mod + Ctrl + Page_Down` | 当前列移到上 / 下一个工作区 | `move-column-to-workspace-up` / `move-column-to-workspace-down` |

### 列宽 / 窗口高度调整

| 快捷键 | 功能 | KDL dispatcher |
|--------|------|----------------|
| `Mod + Minus` / `Mod + Equal` | 列宽 -10% / +10% | `set-column-width "-10%"` / `set-column-width "+10%"` |
| `Mod + Shift + Minus` / `Mod + Shift + Equal` | 窗口高 -10% / +10% | `set-window-height "-10%"` / `set-window-height "+10%"` |
| `Mod + Ctrl + R` | 重置窗口高度 | `reset-window-height` |
| `Mod + R` | 列宽预设循环（1/3 ↔ 1/2 ↔ 2/3） | `switch-preset-column-width` |

### 其他

| 快捷键 | 功能 | KDL dispatcher |
|--------|------|----------------|
| `Mod + D` | 平铺总览（所有工作区缩略图） | `toggle-overview` |
| `Mod + Shift + Slash` | 弹出官方 Hotkey Overlay | `show-hotkey-overlay` |

---

## 通用说明

### Super 键

本配置中 `Super` 键指 **Windows 键**；在 macOS 键盘上对应 **Command 键**。

### 键盘布局

- Hyprland 的 XKB 布局设为 `us`（`settings.config.input.kb_layout = "us"`）；启用中文输入时（`nixfiles.locale = "zh_CN"`）由 Fcitx5 处理，无需单独的 CN 布局
- `Alt + Shift` 保留为布局切换组合键（`kb_options = "grp:alt_shift_toggle"`）

### 浮动窗口规则

下面列出默认以浮动模式打开的应用（Hyprland `settings.window_rule`，按 `match.class` 正则匹配）：

| 应用 | class 正则 |
|------|-----------|
| Foot 终端 | `foot` |
| Kitty 终端 | `kitty` |
| Alacritty 终端 | `alacritty` |
| Rofi | `rofi` |
| Nemo 文件管理器 | `nemo` |

合并后为一条规则：`match.class = "^(foot|kitty|alacritty|rofi|nemo)$"`、`float = true`。

### 启动器

启动器后端由 `niri.apps.launcherBackend` / `hyprland.apps.launcherBackend` 决定（enum `rofi` / `anyrun`，默认 `anyrun`）。rofi 的模块与主题都保留，设成 `"rofi"` 即回退。

#### anyrun（默认）

- **配置文件**：`home/common/anyrun/config.ron`（主配置）、`style.css`（GTK4 CSS）、`applications.ron`（applications 插件）；模块 `home/common/anyrun.nix` 声明式写入 `~/.config/anyrun/`
- **外观**：Catppuccin Mocha，720px 宽、10px 圆角、2px 强调色边框；窗口位于屏幕高度的 30% 处（`config.ron` 的 `y: Fraction(0.3)`），比 rofi 的居中更靠上
- **条目**：图标 + 应用名 + **下一行说明**（取 `.desktop` 的 `Comment` 字段）。说明行由 `applications.ron` 的 `hide_description: false` 打开，只想要单行就改回 `true`
- **电源项也能搜到**：锁屏 / 注销 / 重启 / 关机四项由 `anyrun.nix` 写成 `~/.local/share/applications/power-*.desktop`（`xdg.dataFile`），在启动器里输入「锁屏」「重启」即可选中；`Mod + P` 的 `powermenu` 仍保留，两条入口共用 `desktop.lockCommand` 与 systemd 命令。条目名是中文，但每条都写了 `Keywords`（如 `reboot;restart;`），中英文都能搜到
- **插件**：`libapplications.so`；`anyrun.nix` 把它从 `${pkgs.anyrun}/lib` 软链到 `~/.config/anyrun/plugins/`，`config.ron` 里用相对文件名引用
- **没有** `-p` / `-mesg`：这两个是 rofi 专有参数；anyrun 的键位写在 `config.ron` 的 `keybinds`（回车启动 / 上下选择 / Esc 取消）
- **常驻进程**：`anyrun daemon` 由 niri 的 `spawn-at-startup` / Hyprland 的 `exec_cmd` 拉起（仅当后端是 anyrun）；没有它时 anyrun 以 standalone 模式运行 —— 剪贴板不可用、启动稍慢，并且会打一条警告

#### rofi（回退态）

把 `launcherBackend` 设为 `"rofi"` 后使用下面这套：

- **配置文件**：`home/common/rofi/config.rasi`（声明式写入 `~/.config/rofi/config.rasi`，模块为 `home/common/rofi.nix`）
- **外观**：Catppuccin Mocha 配色，720px 宽、10px 圆角、2px 强调色边框，横向双栏（左栏只剩搜索卡片，模式标签栏已隐藏；右侧列表 6 行，条目超出时出现滚动条），鼠标悬停即选中。标题与底部提示由启动命令的 `-p "搜索"` / `-mesg "Enter 启动 · Esc 取消"` 提供
- **背景**：自动使用当前壁纸的**模糊版** `~/.cache/blurred_wallpaper.png`（缩放 75% + `blur 50x30`，参考 gitea-nixfiles25 的 `wallpaper.sh`）；该路径由 `pywal.service`（登录时）与 `wallpaper-watcher.service`（壁纸变更时）写入 `~/.cache/current_wallpaper.rasi` 的 `@current-image`。`magick` 不可用或处理失败时退回未模糊的原图；文件缺失时由 `rofi.nix` 的 activation 写入 `current-image: none` 兜底，避免 rofi 报 `Failed to import`
- **遮罩**：壁纸铺在 window 层，mainbox 叠加 `rgba(30, 30, 46, 0.88)`，输入框与模式按钮叠加 `rgba(24, 24, 37, 0.92)`，在保留壁纸观感的同时保证文字对比度（亮壁纸处正文 ≥ 7.8:1，达到 WCAG AA）
- **模组**：`drun`（桌面应用，显示 Papirus-Dark 图标）、`run`（执行命令）。标签栏已隐藏，切换用 rofi 默认的 `kb-mode-next` / `kb-mode-previous`（Ctrl+Tab / Ctrl+Shift+Tab）
- **电源菜单**：`powermenu` 脚本（由 `home/common/rofi.nix` 内的 `writeShellScriptBin` 生成）通过 `rofi -dmenu` 提供「锁屏 / 注销 / 重启 / 关机」。rofi 没有内置的 `powermenu` 模式，执行 `rofi -show powermenu` 会报 *Mode powermenu is not found*。其中「锁屏」调用 `desktop.lockCommand`（`modules/desktops/desktop.nix`，按 `desktop.shell` 派生：noctalia → `noctalia-shell ipc call lockScreen lock`，DMS → `dms ipc call lock lock`），即桌面 shell 自带锁屏，不安装 hyprlock / swaylock；该命令与 `Mod + Escape` / `Super + Escape` 绑定同源。电源菜单脚本与启动器后端无关（anyrun 没有 dmenu 等效物），始终走 `rofi -dmenu`；启动器命令里的 `-p` / `-mesg` 只在 rofi 回退态下存在，对它没有影响

### 自定义快捷键

如需修改快捷键，请编辑对应窗口管理器的配置文件：

- **Hyprland**：`home/common/hyprland.nix`（`settings.bind` / `settings.window_rule` / `settings.config`，Lua 格式），系统级启用位于 `modules/desktops/hyprland.nix`
- **Niri**：`home/common/niri.nix`（`xdg.configFile."niri/config.kdl"` 中的 `binds` 块），系统级启用位于 `modules/desktops/niri.nix`

Hyprland 的键位语法用 `" + "` 连接各修饰键（如 `"SUPER + SHIFT + Q"`），合法修饰键为 `SHIFT` / `CTRL` / `ALT` / `SUPER` / `MOD1`–`MOD5`。

修改后执行 `sudo nixos-rebuild switch --flake .#<hostname>` 生效（Home Manager 以 NixOS 模块方式运行，用户配置随系统重建一并激活）。
