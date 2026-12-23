# HL4W Migration Guide

## From Old Configuration

### Step 1: Backup Existing Config

```bash
# List existing generations
sudo nixos-rebuild list-generations

# Backup important dotfiles
cp -r ~/.config ~/.config.backup
cp -r ~/.local/share ~/.local/share.backup
```

### Step 2: Run Installation Script

> On a fresh machine, first run `scripts/setup-disk.sh <disk> <hostname> <username>` to partition and mount the disk (add `-e` for encryption), then pass `-T/-W/-S` or answer the interactive prompts to choose the host type, window manager and desktop shell. On an existing NixOS system, run `install.sh` directly.

```bash
# Clone repository
# Chinese users recommended to use Gitee mirror:
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git
# International users use GitHub:
# git clone --depth 1 https://github.com/hl4w/nixfiles.git
cd nixfiles

# flake.lock is committed (pinned to the v0.1.0 release), no refresh needed

# Run installation script
sudo bash ./scripts/install.sh
```

The script will guide you through:
1. Enter username, hostname, Git info
2. Select host type (Desktop/Laptop/Server)
3. Select window manager (Hyprland/Niri)
4. Select desktop shell (DMS Shell / Noctalia Shell)
5. **Optional: Auto-generate hardware configuration**

### Step 3: Generate Hardware Configuration

> This project no longer ships predefined hardware configuration files; they must be generated during installation.

The installation script can generate the hardware configuration automatically; if you skip that step, run it manually:

On the target machine, run:
```bash
nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix
```

For a fresh install, run:
```bash
sudo nixos-generate-config --root /mnt
```

### Step 4: Update UUIDs

Update `hardware-configuration.nix` using the actual values reported by:
```bash
lsblk -f
```

Verify the following:
- Root LV (`/dev/vg/root`) `device` points to the correct LVM path
- Swap LV (`/dev/vg/swap`) is properly configured
- Boot partition (EFI, `/boot`) mount point is correct

### Step 5: Migrate User Configuration

Copy your dotfiles to the appropriate `home/common/` modules or create host-specific overrides in `home/hosts/`.

Key files to migrate:
- Shell config: `~/.zshrc` → `home/common/shell.nix`
- Editor config: `~/.config/nvim` → `home/common/editor.nix`
- Git config: `~/.gitconfig` → `home/common/git.nix`

### Step 6: Test Build

```bash
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
```

### Step 7: Deploy

```bash
sudo nixos-rebuild switch --flake .#<hostname>
```

### Step 8: Update the Home Manager user configuration

```bash
# Home Manager runs as a NixOS module, so the user configuration is activated with the system rebuild
sudo nixos-rebuild switch --flake .#<hostname>
```

## Upgrading to New NixOS Version

### Step 1: Update flake.nix

```nix
inputs = {
  # Update to new version
  nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
  
  # Update home-manager to match
  home-manager = {
    url = "github:nix-community/home-manager/release-26.05";
    inputs.nixpkgs.follows = "nixpkgs";
  };
};
```

### Step 2: Update Flake Lock

```bash
# Update all inputs
nix flake update

# Or update specific input
nix flake update nixpkgs
```

### Step 3: Build and Deploy

```bash
# Test build
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel

# Deploy to system (includes the Home Manager user configuration)
sudo nixos-rebuild switch --flake .#<hostname>
```

## Package Changes

### Replaced Packages

| Old Package | New Package | Reason |
|-------------|-------------|--------|
| `exa` | `eza` | exa is deprecated; eza is the maintained fork |
| `thunar` | `nemo-with-extensions` | nemo adds PDF/image preview and ships common extensions |
| `wofi` | `rofi` | rofi has better Wayland support |
| `waybar` | WM built-in | Hyprland/Niri ship their own status bars |

### kdePackages/qt6Packages Prefix (NixOS)

Some packages now require a `kdePackages` or `qt6Packages` prefix:

```nix
# Old (NixOS < 26.05)
qtwayland
fcitx5-configtool
fcitx5-chinese-addons

# New (NixOS)
qt6Packages.qtwayland
qt6Packages.fcitx5-configtool
qt6Packages.fcitx5-chinese-addons
kdePackages.polkit-kde-agent-1
```

### Package Classification

Packages are now classified by level:

| Level | Packages | Location |
|-------|----------|----------|
| System | git, wget, curl, tmux, zsh, tree (always), plus nil, nixpkgs-fmt, highlight (gated by `devTools.enable`) | `modules/system/default.nix` |
| User | base: fastfetch, btop, eza, bat, fzf, fd, ripgrep, zoxide, starship; `devTools.enable` adds yazi, dust, duf, tokei, hyperfine, procs; `desktop.wallpaperColor.enable` adds imagemagick | `home/common/cli.nix` |
| Desktop | rofi, nemo-with-extensions, evince, loupe, alacritty/kitty/foot (foot default), firefox, qutebrowser, vlc, keepassxc | `home/common/apps.nix` |
| Development | clangd, clang-tools, cmake, ninja, gdb, lldb, go, gopls, python3, pyright, rustc, rust-analyzer, rustfmt, cargo | `home/common/dev-lsp.nix` |

### CLI Tools Migration

If you were using custom CLI tool configurations, migrate to the new `home/common/cli.nix` module:

1. **New Tools**: Yazi, Zoxide, dust, duf, tokei, hyperfine, procs and starship are now included by default
2. **Configuration Location**: CLI tools are now managed in `home/common/cli.nix`
3. **Zoxide Integration**: Configured automatically for smart directory navigation (jump with the `z` command)
4. **Yazi Integration**: Zoxide support is enabled, so after pressing `Ctrl+G` to open a shell you can jump with `z`
5. **FZF Integration**: Configured in `home/common/cli.nix` with Zsh integration

**CLI Tools Overview**:

| Tool | Description | Replacement For |
|------|-------------|-----------------|
| `eza` | Enhanced ls | `ls` |
| `bat` | Enhanced cat (syntax highlighting) | `cat` |
| `fd` | Fast file finder | `find` |
| `rg` (ripgrep) | Fast text search | `grep` |
| `fzf` | Fuzzy search | - |
| `yazi` | Terminal file manager | `ranger`, `nnn` |
| `zoxide` | Smart directory navigation | `cd` |
| `fastfetch` | System info display | `neofetch` |
| `btop` | System resource monitor | `htop` |
| `dust` | Disk usage analysis | `du` |
| `duf` | Disk space viewer | `df` |
| `tokei` | Code statistics | `cloc` |
| `hyperfine` | Command performance testing | - |
| `procs` | Enhanced process viewer | `ps` |
| `starship` | Cross-shell prompt | - |

### Lix Migration

If you were using native Nix, this configuration has migrated to Lix:

1. **Configuration Location**: `modules/system/default.nix`
2. **Auto-override**: An overlay makes tools that depend on Nix use Lix as well
3. **Verification**:
```bash
nix --version
# Output: nix (Lix, like Nix) 2.x.x
```

## Display Changes

### Wayland Only

This configuration now only supports Wayland/Xwayland:

- X11 display is disabled (`services.xserver.enable = false`)
- SDDM runs in Wayland mode
- Xorg tools are removed (xorg.xinit, xorg.xrandr)
- Use Wayland-native tools (wlr-randr)

### SDDM Configuration

```nix
services.displayManager.sddm = {
  enable = true;
  wayland.enable = true;  # run the greeter on Wayland (no displayServer option in 26.05)
  theme = "sddm-astronaut-theme";  # Note: package pkgs.sddm-astronaut installs to themes/sddm-astronaut-theme/
  extraPackages = with pkgs.kdePackages; [ qtmultimedia qtsvg qtvirtualkeyboard ];  # greeter QML deps
};
```

## Hyprland 0.55 Lua Config Migration

Hyprland 0.55 makes **Lua** the official config format: as soon as `$XDG_CONFIG_HOME/hypr/hyprland.lua` exists, `hyprland.conf` in the same directory is **completely ignored**, and hyprlang is kept only for a 1–2 release compatibility window. Home Manager release-26.05 supports this natively through the `configType` option, which defaults to `lua` when `home.stateVersion >= 26.05`.

### Syntax Mapping

| hyprlang | Lua (HM `settings` → generated call) |
|----------|-------------------------------------|
| `general { gaps_in = 5 }` | `config = { general = { gaps_in = 5; }; }` → `hl.config({...})` |
| `bezier = overshoot,0.4,1,0.2,1` | `hl.curve("overshoot", { type = "bezier", points = {{0.4, 1}, {0.2, 1}} })` |
| `animation = windows,1,7,overshoot` | `hl.animation({ leaf = "windows", enabled = true, speed = 7, bezier = "overshoot" })` |
| `windowrulev2 = float,class:^(foot)$` | `window_rule = { match.class = "^(foot)$"; float = true; }` → `hl.window_rule({...})` |
| `bind = SUPER, Q, killactive` | `bind = { _args = [ "SUPER + Q" <hl.dsp.window.close()> ]; }` |
| `bindm = SUPER, mouse:272, movewindow` | `bind = { _args = [ "SUPER + mouse:272" <hl.dsp.window.drag()> { mouse = true; } ]; }` |

Key points:
- Join modifiers with `" + "` (`"SUPER + SHIFT + Q"`); valid modifiers are `SHIFT` / `CTRL` / `ALT` / `SUPER` / `MOD1`–`MOD5`
- Dispatchers become `hl.dsp.*` (`window.close` / `exec_cmd` / `window.move` / `window.resize` / `window.float` / `window.fullscreen` / `window.swap` / `focus` / `window.drag`)
- Direction arguments use full names: `left` / `down` / `up` / `right`
- Colors only accept hexadecimal `rgb(rrggbb)` or `rgba(rrggbbaa)` — **not** comma-separated decimals like `rgba(34, 197, 94)`
- `bindm` is deprecated; mouse bindings pass a third argument `{ mouse = true; }` to `hl.bind`
- Keys removed in 0.55: `general:no_wallpaper`, `decoration:blur:new_windows`

### Writing It in Home Manager

```nix
wayland.windowManager.hyprland = {
  enable = true;
  configType = "lua";
  settings = {
    config = { general = { gaps_in = 5; }; };
    bind = [
      { _args = [ "SUPER + Q" (lib.generators.mkLuaInline "hl.dsp.window.close()") ]; }
    ];
    window_rule = [ { match.class = "^(foot|kitty)$"; float = true; } ];
  };
};
```

This generates `~/.config/hypr/hyprland.lua` and, alongside it, `~/.config/hypr/.luarc.json` (pointing at the bundled Lua stubs for editor completion).

### Verification

```bash
hyprctl reload        # no output means no config errors
hyprctl config -h     # 0.55+ config diagnostics entry point
```

To roll back temporarily, set `configType` back to `"hyprlang"` (only within the official compatibility window).

## Boot Configuration

### UEFI with systemd-boot

GRUB is replaced by systemd-boot:

```nix
boot.loader = {
  systemd-boot = {
    enable = true;
    configurationLimit = 3;  # Keep 3 boot entries
  };
  efi = {
    canTouchEfiVariables = true;
    efiSysMountPoint = "/boot";
  };
};
```

## Chinese Mirror Configuration

Configure Chinese mirrors to speed up binary downloads:

```nix
nixConfig = {
  substituters = [
    "https://mirrors.ustc.edu.cn/nix-channels/store"
    "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
    "https://mirrors.bfsu.edu.cn/nix-channels/store"
    "https://cache.nixos.org"
  ];
};
```

## Wallpaper Auto-color Migration

If you were using a custom wallpaper setup, migrate to the new auto-color system:

1. **Wallpaper directory**: The system creates `~/Pictures/Wallpapers/` automatically and syncs wallpapers from the project's `wallpapers/` directory

2. **Set wallpaper and apply colors**:
```bash
# Set specified wallpaper
wp-color -s your-wallpaper.png

# Pick a random wallpaper from ~/Pictures/Wallpapers
wp-color -d

# Apply the existing color scheme only (no re-extraction)
wp-color -a
```

3. **Automatic color watcher**: The system watches for wallpaper changes. Picking a wallpaper in the DMS Shell / Noctalia Shell GUI updates the colors automatically.

4. The system will automatically:
   - Extract colors from the wallpaper using pywal
   - Apply colors to terminal, shell, editors, and Shell
   - Maintain color consistency with GTK/Qt themes
   - Monitor wallpaper changes and auto-update colors

## Day/Night Theme Switching Migration

If you were using manual theme switching, migrate to the new unified theme system:

1. The system-level theme is imported automatically by `modules/desktops/desktop.nix` via `unified-theme.nix`, so no manual import is needed. The user-level theme is now split: `theme-gtk.nix` (GTK/icons, imported unconditionally by every host) and `theme-hyprland.nix` (Hyprland colors, imported only on Hyprland hosts). Niri colors are merged into `niri.nix` (KDL format; because Home Manager has no `wayland.windowManager.niri` module, the file is written to `~/.config/niri/config.kdl` via `xdg.configFile`) — import it from `home/hosts/<hostname>.nix` on Niri hosts

2. Set the theme mode in your host configuration:
```nix
desktop.unified-theme = {
  themeMode = "auto";    # dark/light/auto
  dayStart = 6;          # Day start hour
  nightStart = 18;       # Night start hour
};
```

3. Use the new theme commands:
```bash
# Auto-switch based on time
theme-auto

# Force dark mode
theme-dark

# Force light mode
theme-light
```

4. The system will:
   - Automatically switch between Adwaita (light) and Adwaita-dark (dark)
   - Switch between Papirus and Papirus-Dark icons
   - Apply theme to GTK, Qt, Shell, and SDDM
   - Support manual overrides via command line

## Common Issues

### Missing Hardware Drivers

Check `hardware-configuration.nix` and ensure all necessary kernel modules are included.

### Permission Denied

Verify that your user is in the `wheel` group and has sudo access.

### Hyprland Issues

- Check that `xdg-desktop-portal-hyprland` is installed
- Ensure SDDM is running in Wayland mode
- Verify `qt6Packages.qtwayland` is installed
- For Lua config errors check `hyprctl reload` output first: `unknown config key` usually means the key was removed in 0.55; `invalid color` means the color isn't in `rgb(rrggbb)` form
- Confirm the active file is `~/.config/hypr/hyprland.lua` — as long as it exists, `hyprland.conf` is never loaded

### Niri Issues

- Ensure Wayland session is properly configured
- Check SDDM session file exists
- Verify `xdg-desktop-portal-niri` is installed

### kdePackages Not Found

Update package references to use `kdePackages` or `qt6Packages` prefix:

```nix
# Check current references
grep -r "qtwayland\|fcitx5-configtool\|fcitx5-chinese-addons\|polkit-kde-agent" modules/ home/

# Update to proper prefix
qt6Packages.qtwayland
qt6Packages.fcitx5-configtool
qt6Packages.fcitx5-chinese-addons
kdePackages.polkit-kde-agent-1
```

### Binary Download Slow

Verify that Chinese mirrors are configured:

```bash
nix show-config | grep substituters
```

If mirrors are not showing, add them to `flake.nix` and `modules/system/default.nix`.

## Post-Migration Checklist

- [ ] Hardware configuration generated and UUIDs updated
- [ ] User dotfiles migrated to Home Manager modules
- [ ] Build succeeds: `nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel`
- [ ] System deployed: `sudo nixos-rebuild switch --flake .#<hostname>`
- [ ] Home Manager user configuration activated with the system rebuild: `sudo nixos-rebuild switch --flake .#<hostname>`
- [ ] Window manager starts correctly
- [ ] Input method works (Fcitx5 + WowType)
- [ ] Audio works (PipeWire)
- [ ] Chinese mirrors configured and working
- [ ] Wallpaper auto-color system configured (optional)
- [ ] Day/night theme switching configured (optional)