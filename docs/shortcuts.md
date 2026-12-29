# HL4W NixOS Configuration - Keyboard Shortcuts

**Version: v26.05.05** (pins NixOS 26.05; version scheme defined by the header comment in [flake.nix](../flake.nix))

This document describes the shortcuts configured for the Hyprland and Niri window managers, mapping item by item to the actual settings in `home/common/hyprland.nix` / `home/common/niri.nix`. Both window managers provide 5 workspaces by default.

> As of Hyprland 0.55 the config format is **Lua** (Home Manager `configType = "lua"`, writing `~/.config/hypr/hyprland.lua`); the "Lua dispatcher" column below maps to `hl.dsp.*`.

---

## Hyprland Shortcuts

**Config summary**: Lua config format; master layout, gaps 5/10 (inner/outer), 2px border, 12px rounding, blur and shadows enabled; animations enabled (windows / fade / workspaces, speed 7); XWayland enabled.

### Basic Operations

| Shortcut | Function | Lua dispatcher |
|----------|----------|----------------|
| `Super + Q` | Close active window | `hl.dsp.window.close()` |
| `Super + E` | Open file manager | `hl.dsp.exec_cmd("nemo")` |
| `Super + Space` | Open application launcher | `hl.dsp.exec_cmd("anyrun")` (default; with `launcherBackend = "rofi"` it is `hl.dsp.exec_cmd("rofi -show drun -replace -i -p '搜索' -mesg 'Enter 启动 · Esc 取消'")`) |
| `Super + Return` | Open terminal | `hl.dsp.exec_cmd("foot")` |
| `Super + B` | Open browser | `hl.dsp.exec_cmd("firefox")` (`hyprland.apps.browser`, `null` skips the bind) |
| `Super + C` | Open editor | `hl.dsp.exec_cmd("foot -e nvim")` (`hyprland.apps.editor`, defaults to `null` → not bound) |
| `Super + P` | Open power menu | `hl.dsp.exec_cmd("powermenu")` (`hyprland.apps.powerMenu`, `null` skips the bind) |
| `Super + Escape` | Lock screen | `hl.dsp.exec_cmd("noctalia-shell ipc call lockScreen lock")` (`hyprland.apps.lock`, defaults to `desktop.lockCommand`; `dms ipc call lock lock` on DMS hosts, `null` skips the bind) |

### Window Movement (arrow keys = hjkl)

| Shortcut | Function | Lua dispatcher |
|----------|----------|----------------|
| `Super + H` | Move window left | `hl.dsp.window.move({ direction = "left" })` |
| `Super + J` | Move window down | `hl.dsp.window.move({ direction = "down" })` |
| `Super + K` | Move window up | `hl.dsp.window.move({ direction = "up" })` |
| `Super + L` | Move window right | `hl.dsp.window.move({ direction = "right" })` |

### Window Resizing (±10px per step)

| Shortcut | Function | Lua dispatcher |
|----------|----------|----------------|
| `Super + Shift + H` | Narrow the width from the left | `hl.dsp.window.resize({ x = -10, y = 0, relative = true })` |
| `Super + Shift + J` | Increase the height downward | `hl.dsp.window.resize({ x = 0, y = 10, relative = true })` |
| `Super + Shift + K` | Narrow the height upward | `hl.dsp.window.resize({ x = 0, y = -10, relative = true })` |
| `Super + Shift + L` | Increase the width to the right | `hl.dsp.window.resize({ x = 10, y = 0, relative = true })` |

### Workspace Operations (5 total)

| Shortcut | Function | Lua dispatcher |
|----------|----------|----------------|
| `Super + 1` – `Super + 5` | Switch to the corresponding workspace | `hl.dsp.focus({ workspace = N })` |
| `Super + Shift + 1` – `Super + Shift + 5` | Move active window to the corresponding workspace | `hl.dsp.window.move({ workspace = N })` |

### Window State

| Shortcut | Function | Lua dispatcher |
|----------|----------|----------------|
| `Super + F` | Toggle floating mode | `hl.dsp.window.float({ action = "toggle" })` |
| `Super + Shift + Return` | Toggle fullscreen | `hl.dsp.window.fullscreen({ action = "toggle" })` |
| `Super + Shift + F` | Swap position with next window | `hl.dsp.window.swap({ next = true })` |

### Mouse Bindings

Mouse bindings are registered via `hl.bind(..., { mouse = true; })`.

| Mouse Button | Function | Lua dispatcher |
|--------------|----------|----------------|
| `Super + Left drag` | Move window | `hl.dsp.window.drag()` |
| `Super + Middle drag` | Resize window | `hl.dsp.window.resize()` |
| `Super + Right click` | Toggle floating mode | `hl.dsp.window.float({ action = "toggle" })` |

---

## Niri Shortcuts

**Config summary**: gaps 8px; focus-ring and border 1px each (active = `desktop.accentHex`, inactive = `desktop.inactiveHex`); window corner radius 12px (`niri.cornerRadius`, 0 = square). Niri is a scrollable-tiling window manager with no built-in workspace bar — pair it with an external bar such as waybar or ags.

> Niri has no reload shortcut; after editing the config, **log out of SDDM and log back in**.

### Basic Operations

| Shortcut | Function | KDL dispatcher |
|----------|----------|----------------|
| `Mod + Return` | Open terminal | `spawn "foot"` |
| `Mod + Space` | Open application launcher | `spawn-sh "anyrun"` (default; with `launcherBackend = "rofi"` it is `spawn-sh "rofi -show drun -replace -i -p '搜索' -mesg 'Enter 启动 · Esc 取消'"`) |
| `Mod + E` | Open file manager | `spawn "nemo"` |
| `Mod + B` | Open browser | `spawn-sh "firefox"` (`niri.apps.browser`, `null` skips the bind) |
| `Mod + C` | Open editor | `spawn-sh "foot -e nvim"` (`niri.apps.editor`; defaults to `null`, enabled on demo) |
| `Mod + P` | Open power menu | `spawn-sh "powermenu"` (`niri.apps.powerMenu`, `null` skips the bind) |
| `Mod + Escape` | Lock screen | `spawn-sh "noctalia-shell ipc call lockScreen lock"` (`niri.apps.lock`, defaults to `desktop.lockCommand`; `dms ipc call lock lock` on DMS hosts, `null` skips the bind) |
| `Mod + Q` | Close window | `close-window` |
| `Mod + Shift + Q` | Quit Niri | `quit` |

### Focus & Movement (Niri splits focus and physical move into separate dispatchers)

| Shortcut | Function | KDL dispatcher |
|----------|----------|----------------|
| `Mod + H` / `Mod + L` | Focus previous / next column | `focus-column-left` / `focus-column-right` |
| `Mod + J` / `Mod + K` | Focus window down / up | `focus-window-down` / `focus-window-up` |
| `Mod + Ctrl + H` / `Mod + Ctrl + L` | Move column left / right | `move-column-left` / `move-column-right` |
| `Mod + Ctrl + J` / `Mod + Ctrl + K` | Move window down / up | `move-window-down` / `move-window-up` |

### Window State

| Shortcut | Function | KDL dispatcher |
|----------|----------|----------------|
| `Mod + F` | Toggle floating / tiling | `toggle-window-floating` |
| `Mod + Shift + F` | Toggle fullscreen | `fullscreen-window` |
| `Mod + Ctrl + F` | Maximize column (fill available width) | `maximize-column` |
| `Mod + BracketLeft` | Consume or expel window left | `consume-or-expel-window-left` |
| `Mod + BracketRight` | Consume or expel window right | `consume-or-expel-window-right` |

### Workspace Operations

| Shortcut | Function | KDL dispatcher |
|----------|----------|----------------|
| `Mod + 1` – `Mod + 5` | Switch to corresponding workspace | `focus-workspace N` |
| `Mod + Shift + 1` – `Mod + Shift + 5` | Move current column to corresponding workspace | `move-column-to-workspace N` |
| `Mod + WheelScrollUp` / `Mod + WheelScrollDown` | Previous / next workspace | `focus-workspace-up` / `focus-workspace-down` |
| `Mod + Ctrl + Page_Up` / `Mod + Ctrl + Page_Down` | Move column to previous / next workspace | `move-column-to-workspace-up` / `move-column-to-workspace-down` |

### Column Width / Window Height Resize

| Shortcut | Function | KDL dispatcher |
|----------|----------|----------------|
| `Mod + Minus` / `Mod + Equal` | Column width -10% / +10% | `set-column-width "-10%"` / `set-column-width "+10%"` |
| `Mod + Shift + Minus` / `Mod + Shift + Equal` | Window height -10% / +10% | `set-window-height "-10%"` / `set-window-height "+10%"` |
| `Mod + Ctrl + R` | Reset window height | `reset-window-height` |
| `Mod + R` | Cycle preset column widths (1/3 ↔ 1/2 ↔ 2/3) | `switch-preset-column-width` |

### Misc

| Shortcut | Function | KDL dispatcher |
|----------|----------|----------------|
| `Mod + D` | Toggle overview (all workspace thumbnails) | `toggle-overview` |
| `Mod + Shift + Slash` | Show official hotkey overlay | `show-hotkey-overlay` |

---

## General Notes

### Super Key

In this configuration, `Super` refers to the **Windows key**; on macOS keyboards it maps to the **Command key**.

### Keyboard Layout

- Hyprland's XKB layout is set to `us` (`settings.config.input.kb_layout = "us"`); when Chinese input is enabled (`nixfiles.locale = "zh_CN"`) it is handled by Fcitx5, so no separate CN layout is needed
- `Alt + Shift` is kept as the layout toggle (`kb_options = "grp:alt_shift_toggle"`)

### Floating Window Rules

The following applications open in floating mode by default (Hyprland `settings.window_rule`, matched by the `match.class` regex):

| Application | class regex |
|-------------|-------------|
| Foot terminal | `foot` |
| Kitty terminal | `kitty` |
| Alacritty terminal | `alacritty` |
| Rofi | `rofi` |
| Nemo file manager | `nemo` |

They are merged into a single rule: `match.class = "^(foot|kitty|alacritty|rofi|nemo)$"`, `float = true`.

### Launcher

The launcher backend is chosen by `niri.apps.launcherBackend` / `hyprland.apps.launcherBackend` (enum `rofi` / `anyrun`, default `anyrun`). Both the rofi module and its theme are kept — set it to `"rofi"` to fall back.

#### anyrun (default)

- **Config files**: `home/common/anyrun/config.ron` (main config), `style.css` (GTK4 CSS), `applications.ron` (applications plugin); the `home/common/anyrun.nix` module writes them to `~/.config/anyrun/`
- **Appearance**: Catppuccin Mocha, 720px wide, 10px rounding, 2px accent border; the window sits at 30% of the screen height (`y: Fraction(0.3)` in `config.ron`), higher than rofi's centered placement
- **Entries**: icon + application name + **a description on the next line** (the `.desktop` `Comment` field). The description line is enabled by `hide_description: false` in `applications.ron`; set it back to `true` for single-line rows
- **Power actions are searchable too**: lock / logout / reboot / shutdown are written by `anyrun.nix` into `~/.local/share/applications/power-*.desktop` (`xdg.dataFile`), so typing 锁屏 or 重启 in the launcher selects them; the `Mod + P` `powermenu` is still there, and both entries share `desktop.lockCommand` and the systemd commands. Entry names are Chinese, but each one also carries `Keywords` (e.g. `reboot;restart;`), so English searches work too
- **Plugin**: `libapplications.so`; `anyrun.nix` symlinks it from `${pkgs.anyrun}/lib` into `~/.config/anyrun/plugins/`, and `config.ron` references it by bare file name
- **No** `-p` / `-mesg`: those are rofi-only flags; anyrun's keys live in `config.ron` under `keybinds` (Return to launch / Up-Down to move / Escape to cancel)
- **Daemon**: `anyrun daemon` is started by niri's `spawn-at-startup` / Hyprland's `exec_cmd` (only when the backend is anyrun); without it anyrun runs in standalone mode — no clipboard support, slower startup, plus a warning

#### rofi (fallback)

Set `launcherBackend` to `"rofi"` to use the setup below:

- **Config file**: `home/common/rofi/config.rasi` (declared into `~/.config/rofi/config.rasi`; module: `home/common/rofi.nix`)
- **Appearance**: Catppuccin Mocha palette, 720px wide, 10px rounding, 2px accent border, horizontal two-column layout (the left column keeps only the search card — the mode switcher is hidden; the right column lists 6 lines and grows a scrollbar when entries overflow), hover-to-select. The title and the footer hint come from the launcher's `-p "搜索"` / `-mesg "Enter 启动 · Esc 取消"` arguments
- **Background**: automatically uses a **blurred** version of the current wallpaper, `~/.cache/blurred_wallpaper.png` (scaled to 75% + `blur 50x30`, following `wallpaper.sh` in gitea-nixfiles25); `pywal.service` (at login) and `wallpaper-watcher.service` (on wallpaper change) write that path into `@current-image` in `~/.cache/current_wallpaper.rasi`. If `magick` is unavailable or fails, rofi falls back to the unblurred original; when the file is missing, an activation in `rofi.nix` writes `current-image: none` so rofi never reports `Failed to import`
- **Overlay**: the wallpaper is painted on the window layer, the mainbox overlays `rgba(30, 30, 46, 0.88)`, and the input bar and mode buttons overlay `rgba(24, 24, 37, 0.92)`, keeping the wallpaper look while holding text contrast (≥ 7.8:1 over bright wallpapers, i.e. WCAG AA)
- **Modi**: `drun` (desktop apps with Papirus-Dark icons), `run` (run a command). The mode switcher is hidden; switch with rofi's default `kb-mode-next` / `kb-mode-previous` (Ctrl+Tab / Ctrl+Shift+Tab)
- **Power menu**: the `powermenu` script (generated by `writeShellScriptBin` in `home/common/rofi.nix`) offers Lock screen / Logout / Reboot / Shutdown through `rofi -dmenu`. rofi has no built-in `powermenu` mode, so `rofi -show powermenu` fails with *Mode powermenu is not found*. The Lock entry calls `desktop.lockCommand` (`modules/desktops/desktop.nix`, derived from `desktop.shell`: noctalia → `noctalia-shell ipc call lockScreen lock`, DMS → `dms ipc call lock lock`), i.e. the desktop shell's built-in lock screen, with no hyprlock / swaylock installed; it is the same command bound to `Mod + Escape` / `Super + Escape`. The power menu is independent of the launcher backend (anyrun has no dmenu equivalent) and always goes through `rofi -dmenu`; the `-p` / `-mesg` arguments only exist in the rofi fallback launcher command and do not affect it

### Customizing Shortcuts

To change shortcuts, edit the configuration file of the corresponding window manager:

- **Hyprland**: `home/common/hyprland.nix` (`settings.bind` / `settings.window_rule` / `settings.config`, Lua format); system-level enablement in `modules/desktops/hyprland.nix`
- **Niri**: `home/common/niri.nix` (the `binds` block inside `xdg.configFile."niri/config.kdl"`); system-level enablement in `modules/desktops/niri.nix`

Hyprland key syntax joins modifiers with `" + "` (e.g. `"SUPER + SHIFT + Q"`); valid modifiers are `SHIFT` / `CTRL` / `ALT` / `SUPER` / `MOD1`–`MOD5`.

Apply changes with `sudo nixos-rebuild switch --flake .#<hostname>` (Home Manager runs as a NixOS module, so the user configuration is activated together with the system rebuild).
