# HL4W FAQ

## General

### What is this configuration?

HL4W is a NixOS configuration repository that uses Nix Flakes and Home Manager to manage system and user configuration across multiple machines. It supports the Hyprland and Niri window managers and runs on Wayland only.

### Why use Flakes?

Flakes provide reproducible builds, more reliable dependency management, and a cleaner structure for Nix configurations.

### What window managers are supported?

- **Hyprland**: Dynamic tiling window manager configured in Lua (Hyprland 0.55+ official format, `configType = "lua"`, writes `~/.config/hypr/hyprland.lua`)
- **Niri**: Modern scrollable-tiling window manager, recommended for laptops

### What desktop shells are available?

- **DMS Shell**: Lightweight desktop shell (module: `programs.dms-shell`, configured in `shell-dms.nix`)
- **Noctalia Shell**: Modern desktop integration shell (configured in `shell-noctalia.nix`)

Both are Wayland shells, selected in the host configuration via the `desktop.shell` option (required, no default):

```nix
desktop.shell = "noctalia"; # required; or "dms"
```

## Installation

### How do I install NixOS with this configuration?

Both paths only **generate config** — the final step (installing the system / deploying) is always yours; full prerequisites, flag tables, post-install checks and triage are in [Getting Started](getting-started.md).

```bash
# Fresh machine (booted from the NixOS ISO): partition + mount + clone + generate
sudo bash ./scripts/setup-disk.sh <disk> <hostname> <username>
cd /mnt/etc/nixos && sudo nixos-install --flake .#<hostname>

# Existing NixOS: clone, then only generate the host config (11 prompts; the initial login password is required for a new host)
git clone --depth 1 https://github.com/hl4w/nixfiles.git ~/nixfiles && cd ~/nixfiles
sudo bash ./scripts/install.sh
sudo nixos-rebuild switch --flake .#<hostname>
```

Notes: omitting `-T/-W/-S` prompts interactively (Enter accepts `desktop`/`niri`/`noctalia`); `-y` only suppresses prompts and a new host still needs `-Q` (e.g. `sudo bash ./scripts/install.sh -y -U john -H my-desktop -Q 'pw' -T desktop -W niri -S noctalia -P kde`). Re-running on an **existing** host asks every option again (window manager / desktop shell / polkit / target language / time zone — the three `desktop.*` ones only when that file already has a desktop configuration, so a `server` is never asked), each defaulting to the value already in `hosts/<host>/configuration.nix`: Enter keeps it and only the options you change are patched into that file — `-y` keeps the current values and writes nothing. Host type is inferred from the imports and only displayed; use `--reconfigure` (or `-T`) to change it. `setup-disk.sh` calls `install.sh` with `-y` and runs one `nix eval …toplevel.drvPath` check (120s timeout, warnings only); the optional follow-up step builds only **this host's** `checks.<system>.<host>-*`, and whole-repo `nix flake check --no-build` stays a manual command. Both scripts are committed with mode 644 (no exec bit), so always invoke them through `bash`. `flake.lock` is committed, no refresh needed.

Adding a host without the script: copy [the host template](../templates/host-template/configuration.nix), do not forget the `password` field, and `git add hosts/<host> home/hosts/<host>.nix` (the flake only reads tracked files).

### How do I add a new host?

See `docs/architecture.md` for detailed instructions, or simply run `sudo bash ./scripts/install.sh`.

### How do I regenerate flake.lock?

`flake.lock` locks all input versions (nixpkgs, home-manager, wowtype, etc.). Regenerate it when:

- You modify the `inputs` list in `flake.nix`
- You want to update an input to its latest version

```bash
# Update everything
nix flake update

# Update a specific input only
nix flake update nixpkgs
nix flake update home-manager

# Validate afterwards
nix flake check --no-build
```

## Configuration

### How do I customize my shell?

Edit `home/common/shell.nix` for shell settings shared by all hosts, or add host-specific overrides under `home/hosts/`.

### Adding software, services, or changing the default editor?

Task-oriented steps (add a CLI tool, a GUI app, a background service, change the default editor, add something to one host only) live in the [Customization Guide](customize.md); every section names the file and line numbers.

- Just try something: `nix shell nixpkgs#<pkg>` (gone on exit) or `nix profile install nixpkgs#<pkg>` (remove with `nix profile remove <index>`)
- Apply changes: `sudo nixos-rebuild switch --flake .#<hostname>` — there is no separate `home-manager switch` here

### How do I add custom fonts?

Fonts are managed centrally: add the package name to `fonts.packages` in `modules/system/fonts.nix`, then rebuild.

The full list, the FontConfig fallback order and the WPS alias mapping are in [Architecture: font configuration](architecture.md#font-configuration). Slim hosts can set `fonts.minimal = true` to install only Emoji + Nerd Font + Noto Sans (the Latin family; Noto CJK joins only when `nixfiles.locale = "zh_CN"`) — in that mode adding to `fullPackages` has no effect.

### CLI Tools Quick Reference

This project ships a curated set of modern CLI tools (all configured in `home/common/cli.nix`):

| Tool | Purpose | Common Usage |
|------|---------|-------------|
| `eza` | ls replacement | `eza -la`, `eza --tree=2` |
| `bat` | cat with syntax highlighting | `bat file.md`, `bat --paging=never` |
| `fd` | Fast file finder | `fd pattern`, `fd -e rs` |
| `rg` | Fast text search | `rg keyword`, `rg -t python` |
| `fzf` | Fuzzy search | `fzf` (Ctrl+R history, Ctrl+T files) |
| `yazi` | Terminal file manager | `yazi` (Ctrl+G opens shell + zoxide) |
| `zoxide` | Smart directory navigation | `z keyword`, `zi` (interactive), `z -` (previous) |
| `dust` | Disk usage analysis | `dust`, `dust -X` (sort by size) |
| `duf` | Disk space viewer | `duf`, `duf /dev/nvme0n1` |
| `tokei` | Code statistics | `tokei`, `tokei --types Rust,Go` |
| `hyperfine` | Command benchmarking | `hyperfine "ls" "eza"`, `hyperfine --runs 10 cmd` |
| `procs` | Enhanced ps | `procs`, `procs --tree`, `procs firefox` |
| `starship` | Cross-shell prompt | Auto-loaded, config in `~/.config/starship.toml` |

### What is Lix?

This repo replaces upstream Nix with Lix (faster evaluation and fetching, fully compatible with flakes / nix-command), wired in via `nix.package` plus an overlay; `nix --version` printing `(Lix, like Nix)` means it is active.

Details and verification are in [Architecture: Lix high-performance Nix implementation](architecture.md#lix-high-performance-nix-implementation).

### How do I configure Hyprland / Niri?

System-level enablement is in `modules/desktops/{hyprland,niri}.nix`, detailed config in `home/common/{hyprland,niri}.nix` (Hyprland uses Lua: `settings.config` / `settings.bind` / `settings.window_rule`, colors in `theme-hyprland.nix`). Switch with `desktop.windowManager = "niri"` or `"hyprland"`; option derivation and module boundaries are in [Architecture: desktop configuration module](architecture.md#desktop-configuration-module), keybindings in [Shortcuts](shortcuts.md).

Focus-follows-mouse is off by default (`niri.focusFollowsMouse = false` / `hyprland.followMouse = 0`), and hosts generated by `install.sh` never turn it on; the lock key (`Mod + Escape` / `Super + Escape`) and the power menu's lock entry both read `desktop.lockCommand`. How to change either is in [Customization Guide section 6](customize.md).

### How do I configure DMS Shell / Noctalia Shell?

`modules/desktops/shell-{dms,noctalia}.nix` enable them via `programs.dms-shell.enable` / `programs.noctalia-shell.enable`; Noctalia also needs `services.upower.enable = true`. Pick one in the host config (required, no default): `desktop.shell = "noctalia";` or `"dms"`.

### How do I configure input method (Chinese)?

The engine is **WowType** (sentence pinyin, an fcitx5 addon from the flake input `wowtype`), only installed when the input method is on, i.e. when `nixfiles.locale = "zh_CN"`. The default engine and the input method list are fully declarative — everything works after a rebuild, with **zero manual commands**.

#### Two-layer responsibility split

| Layer | File | What it does |
|---|---|---|
| **System** | `modules/input-method/default.nix` | Installs the fcitx5 framework and the pinyin engine; the switch is `enableInputMethod` (defaults to following `nixfiles.locale`: `true` for `zh_CN`, `false` for `en_US`); when on, it also installs the WowType addon and the catppuccin-fcitx5 theme. The fcitx5 core, GTK/Qt IM modules and fcitx5-configtool all come from nixpkgs' `fcitx5-with-addons` wrapper |
| **User (HM)** | `home/common/input-method.nix` | Writes `~/.config/fcitx5/profile` (WowType as default) and `~/.config/fcitx5/conf/classicui.conf` (Catppuccin theme); guarded by `lib.mkIf osConfig.desktop.enableInputMethod`, so nothing is written when the system layer has the IME off |

#### Host toggle

- **Follows the system language**: `nixfiles.locale = "zh_CN"` → on (`desktop.enableInputMethod = true`, WowType engine); `"en_US"` → off (an English desktop machine has no use for fcitx5, saving the core + IM modules + configtool closure)
- English UI with Chinese input: keep `nixfiles.locale = "en_US"` and write `desktop.enableInputMethod = true`; the font module then installs CJK fonts automatically
- Demo host: off — it is an English system with the input method disabled, so it has no fcitx5 and no CJK fonts (smallest install). **Demo does not offer Chinese input** (its HM config is `home/common/lite.nix`, so no `~/.config/fcitx5/profile` is written; adding `nixfiles.locale = "zh_CN";` alone only installs the engine and leaves the default engine list empty). For Chinese input install a regular host — `install.sh --locale zh_CN` generates one whose WowType profile is complete
- To turn it off entirely: add `desktop.enableInputMethod = false` to `hosts/<your-host>/configuration.nix`
- The fcitx5 process is started by niri's `spawn-at-startup` (generated in `home/common/niri-config.nix`), not by XDG autostart

#### What gets written declaratively

```ini
# ~/.config/fcitx5/profile — WowType as default engine
[GroupOrder]
0=Default

[Groups/0]
Name=Default
Default Layout=us
DefaultIM=wowtype

[Groups/0/Items/0]
Name=keyboard-us

[Groups/0/Items/1]
Name=wowtype
```

```ini
# ~/.config/fcitx5/conf/classicui.conf — dark Catppuccin
[ClassicUI]
Theme=catppuccin-mocha-mauve
```

#### Switch Catppuccin theme

Change exactly one line in `home/common/input-method.nix`:

```nix
# Format: catppuccin-{flavor}-{accent}
# flavor: latte (light) / frappe / macchiato / mocha (darkest)
# accent: mauve / rosewater / pink / flamingo / red / peach / yellow /
#         green / teal / sky / sapphire / blue / lavender

i18n.inputMethod.fcitx5.settings.addons.classicui.globalSection.Theme =
  "catppuccin-macchiato-teal";   # ← change here
```

#### classicui does not auto-load on Wayland (by design)

On Wayland, fcitx5 defaults to `waylandim` — the compositor-native popup — and never consults classicui. The classicui theme therefore only takes effect once you **manually** enable classicui in `fcitx5-configtool`. The theme itself is pre-configured and ready to use.

#### Verify WowType is working

```bash
# 1. fcitx5 running?
fcitx5 -v

# 2. WowType engine installed?
wowtype-check

# 3. DefaultIM declared as wowtype?
cat ~/.config/fcitx5/profile | grep DefaultIM
# Expect: DefaultIM=wowtype

# 4. addon file present?
ls /nix/store/$(nix-store -q $(command -v fcitx5) | sed 's|bin/fcitx5||')/share/fcitx5/inputmethod/wowtype.conf

# 5. Keyboard shortcuts
# Ctrl+Space  — toggle CN/EN
# Ctrl+Shift+Space — toggle Fcitx5 / US keyboard
# Ctrl+Shift+H — previous candidate
# Ctrl+Shift+L — next candidate
```

#### fcitx5 not starting?

HM's `i18n.inputMethod.fcitx5` module ships a systemd user service, so fcitx5 should start automatically after a rebuild:

```bash
systemctl --user status fcitx5-daemon
systemctl --user restart fcitx5-daemon
```

### How do I use the wallpaper auto-color feature?

```bash
wp-color -s my-wallpaper.png   # set a specific wallpaper and extract colors (name or path required)
wp-random                      # pick a random wallpaper from ~/Pictures/Wallpapers
wp-color -a                    # re-apply the current scheme only
wp-color -l                    # list available wallpapers
wp-color -c                    # show the current colors
```

Colors are applied to the terminals, Starship and Neovim (DMS / Noctalia derive their own colors from the wallpaper and never read `~/.cache/wal`); the `wallpaper-watcher` user service re-extracts colors when the wallpaper changes. Mechanism: [Architecture: wallpaper auto-color system](architecture.md#wallpaper-auto-color-system).

### Wallpaper colors not applying?

Checklist:
- The host is a desktop or laptop one: the whole chain is gated by `desktop.wallpaperColor.enable` (default `true`), and a server host has no `desktop` subtree, so it gets neither pywal nor `~/Pictures/Wallpapers`
- `pywal` is installed (declared in `modules/desktops/unified-theme.nix`)
- Wallpaper directory exists: `~/Pictures/Wallpapers` (seeded on first activation by `home/common/shell.nix`)
- Colors are loaded in the shell: `source ~/.cache/wal/colors.sh`
- Watcher service is running: `systemctl --user status wallpaper-watcher`
- Manual regeneration, if needed: run `wal -R`

### Why doesn't the SDDM background change on every login?

The background changes **once per boot** (requires `desktop.sddm.rotateBackground = true` on the host):

- The home directory stays `0700`, so the sddm user cannot traverse it. At boot, `sddm-wallpaper-sync` (running as root) first copies the images from `~/Pictures/Wallpapers/` to `/var/lib/sddm-wallpapers/` (`0755`, readable by the greeter). The copy uses a staging directory plus an atomic swap; if the source directory is missing or contains no images, the previous copy is kept and the unit exits successfully
- Then `sddm-wallpaper-pick` picks one file at random and atomically replaces the `/run/sddm-wallpaper/current` symlink, which is what the theme's `Background` points at (the theme supports only a single image, and `theme.conf.user` lives in the read-only store, so swapping the file it points at is the only option)
- Limits: within the same boot, logging out back to the greeter does **not** change the image (it is already loaded); multiple monitors show the **same** image; adding or removing images needs no rebuild but only takes effect on the **next boot**

Troubleshooting:

```bash
systemctl status sddm-wallpaper-sync sddm-wallpaper-pick
readlink -f /run/sddm-wallpaper/current     # the image picked for this boot
ls /var/lib/sddm-wallpapers                 # the synchronized copy
```

### How do I use the day/night theme switching?

```bash
theme-auto    # switch by time (light 6:00-18:00, dark otherwise)
theme-dark    # force dark
theme-light   # force light
```

```nix
# hosts/<hostname>/configuration.nix
desktop.unified-theme = { themeMode = "auto"; dayStart = 6; nightStart = 18; };
```

### How do I configure Chinese mirrors?

The mirror list lives in exactly one place per side: `lib/cache.nix` for Nix, and the matching `scripts/lib/nix-cache.sh` for the installer shell (both must be kept in sync). When they take effect is described in [Architecture: Chinese mirror configuration](architecture.md#chinese-mirror-configuration) — after deployment the effective source is `/etc/nix/nix.conf` (written by `nix.settings` in `modules/system/default.nix`); during install `scripts/setup-disk{,_cn}.sh` sources `scripts/lib/nix-cache.sh` right after cloning and writes the same file in the Live environment; `nixConfig` in `flake.nix` **no longer** declares any cache (it cannot reference an `import`ed thunk — `is a thunk` — and a literal would reintroduce a third list needing manual sync). Check the current value with `nix show-config | grep substituters`.

### How to speed up Live ISO first rebuild?

On the first rebuild, binaries are pulled in order from `substitutersCN` in `lib/cache.nix` (the abroad tier is `substitutersGlobal`); the exact URLs and public keys are in [Architecture: Chinese mirror configuration](architecture.md#chinese-mirror-configuration) and are not copied here.

During install the substituters are written into the Live environment's `/etc/nix/nix.conf` by `scripts/lib/nix-cache.sh` (after cloning, before `install.sh`); once the system is deployed, `nix.settings` in `modules/system/default.nix` takes over declaratively. How long nix waits on an unreachable mirror is decided by `nix.settings.connect-timeout = 10` — Lix defaults to `0` (no limit), and without it a blocked mirror makes nix hang instead of skipping to the next source.

If the rebuild is very slow (for example downloading WowType and other GitHub packages), write `/etc/nix/nix.conf` manually on the Live ISO to add a custom mirror:

```bash
sudo mkdir -p /etc/nix
sudo tee /etc/nix/nix.conf << 'EOF'
substituters = https://your-mirror.example.com https://mirrors.ustc.edu.cn/nix-channels/store https://cache.nixos.org
trusted-public-keys = your-mirror-signing-key cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
experimental-features = nix-command flakes
EOF
sudo nix daemon
```

## Troubleshooting

### Message: experimental Nix feature 'nix-command' is disabled

The current environment (the installer ISO, or an older system without flakes) has not enabled the experimental features yet. There are three ways to handle this:

```bash
# 1. Enable per command (works for any nix command)
nix --extra-experimental-features "nix-command flakes" flake lock

# 2. Enable for the current session (also applies to nixos-install)
export NIX_CONFIG='experimental-features = nix-command flakes'
sudo NIX_CONFIG='experimental-features = nix-command flakes' nixos-install --flake .#<hostname>

# 3. Enable system-wide after installation (in configuration.nix)
nix.settings.experimental-features = [ "nix-command" "flakes" ];
```

The repo's `scripts/install.sh` and `scripts/update.sh` already pass this flag internally, and `modules/system/default.nix` enables flakes for the installed system.

### Message: Path '...' in the repository is not tracked by Git

For flakes inside a **git repository**, Nix only reads files tracked by Git (untracked files are ignored), so newly created host configs must be staged:

```bash
git add hosts/<hostname> home/hosts/<hostname>.nix
git status          # confirm the files are staged
```

If you generate the hardware config separately, stage it too: `git add hosts/<hostname>/hardware-configuration.nix`. The repo's `scripts/install.sh` already runs `git add` after generating files; manual deployment requires doing it yourself.

### Flake build fails

Read the error message to find the missing dependency or syntax error, then use the following commands to locate the problem:

```bash
# Quick evaluation only (no compile)
nix flake check --no-build

# Full error trace
nix flake check --no-build 2>&1 | tail -50

# Test a single host build
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
```

### Home Manager switch fails

```bash
# Detailed output
sudo nixos-rebuild switch --flake .#<hostname> 2>&1 | tail -30

# Verbose mode
sudo nixos-rebuild switch --flake .#<hostname> --verbose
```

### `home-manager switch` fails with does not provide attribute 'homeConfigurations."user@host".activationPackage'

This project integrates Home Manager as a NixOS module: `flake.nix` exports only `nixosConfigurations`, not `homeConfigurations`, so `home-manager switch --flake .#<username>@<hostname>` finds no matching output.

The correct approach is to rebuild the system; the user configuration (`home/`) is activated along with it:

```bash
sudo nixos-rebuild switch --flake .#<hostname>
```

In this project the `home-manager` CLI is query-only, e.g. `home-manager --version`, `home-manager generations`, `home-manager news`. Standalone Home Manager mode would additionally require exporting `homeConfigurations` from `flake.nix`, an approach this project does not use.

### Missing hardware drivers

Check that `kernelModules` and firmware are present in `hardware-configuration.nix`, and cross-check [Hardware Compatibility](hardware-compatibility.md). Regenerate it after moving to new hardware:

```bash
sudo nixos-generate-config --show-hardware-config > hosts/<host>/hardware-configuration.nix
```

### Permission denied

Make sure the user is in the `wheel` group (`id` shows `wheel`) before running `sudo bash ./scripts/...` for partitioning and installation. If the error comes from git, the repo files were most likely created by a `sudo` run and are owned by root — fix with `sudo chown -R "$USER" ~/nixfiles`.

### Hyprland won't start

Make sure:
- Graphics drivers are properly installed
- `xdg-desktop-portal-hyprland` is in the system packages
- SDDM is running in Wayland mode
- Logs are under `~/.local/share/hyprland/`
- Config syntax is valid (Hyprland 0.55+): `hyprctl config -h`
- Lua config reports `unknown config key` / `invalid color`: drop that key (removed in 0.55), or use hexadecimal colors `rgb(rrggbb)` / `rgba(rrggbbaa)`

### Niri won't start

Make sure:
- The Wayland session is properly configured
- SDDM uses the correct session file
- `xdg-desktop-portal-niri` is installed

### No sound

Check:
- PipeWire status: `systemctl --user status pipewire pipewire-pulse`
- The correct audio device is selected: `wpctl status`
- Your user is in the `audio` group: `id | grep -o 'audio'`

### SDDM won't start

Check:
- Display manager is enabled: `services.displayManager.sddm.enable = true`
- Wayland mode is enabled: `services.displayManager.sddm.wayland.enable = true`
- Graphics drivers are properly configured
- `qt6Packages.qtwayland` is installed

### kdePackages/qt6Packages package not found

In NixOS, some Qt packages require specific prefixes:

```nix
# Correct
qt6Packages.qtwayland
kdePackages.polkit-kde-agent-1
qt6Packages.fcitx5-configtool
qt6Packages.fcitx5-chinese-addons

# Wrong
qtwayland
polkit-kde-agent
fcitx5-configtool
fcitx5-chinese-addons
```

### Fcitx5 won't switch to Chinese input

```bash
# 1. Verify fcitx5 is running
fcitx5 -d

# 2. Check WowType engine
wowtype-check
fcitx5-diagnose

# 3. Check environment variables (SDDM launcher should set them)
echo $GTK_IM_MODULE   # should be fcitx
echo $QT_IM_MODULE    # should be fcitx
```

### Why the console (tty) cannot show Chinese

Chinese text on the text console (Ctrl+Alt+F2) renders as blank boxes. That is **expected**, not a missing setting: the virtual console uses PSF bitmap fonts and has **no per-character fallback** like fontconfig — a single PSF must contain every glyph it is asked to draw. nixpkgs ships no usable CJK PSF:

- `pkgs.unifont` (GNU Unifont, covers the BMP including CJK) installs `share/fonts` only (pcf / otf / bdf) — **no consolefonts**
- `pkgs/uni-vga` does produce `share/consolefonts/u_vga16.psf.gz`, but it is generated from a Latin/Cyrillic glyph map (`bdf2psf -s UniCyrX.sfm`) and carries no CJK ranges

Showing Chinese on the tty would mean building a custom derivation (Unifont's BDF + a CJK-bearing screen font map through `bdf2psf`, added to `console.packages` with `console.font` pointing at the result); the readability of 16×16 CJK bitmaps is not worth it, so this repo **deliberately does not** do it: `console.font` stays at the Latin `Lat2-Terminus16` regardless of `nixfiles.locale`. Use a graphical session (the Wayland desktop behind SDDM) for Chinese.

### Binary download is slow

Make sure the mirror list in `lib/cache.nix` is what you want and that `modules/system/default.nix` writes it into `nix.settings` (`flake.nix`'s `nixConfig` declares no cache). Verify with:

```bash
nix show-config | grep substituters
```

## Performance

### How do I optimize performance?

- Enable `powerManagement.cpuFreqGovernor = "performance"` on desktop machines
- Use `boot.kernelParams` for hardware-specific tuning
- Set `nix.settings.max-jobs` according to your CPU core count
- Enable `nix.settings.auto-optimise-store = true`

## Security

### How do I manage secrets?

The `secrets/` directory is reserved for encrypted secrets, but the default configuration does not integrate the agenix module yet. To use it, follow `secrets/README.md` to add agenix to the flake inputs and the host configuration.

### How do I enable the firewall?

The firewall is enabled by default in `modules/services/security.nix`; add any ports you need to allow.

### How do I configure UEFI boot?

UEFI boot with systemd-boot is configured in `modules/boot/default.nix`:
- Keeps 3 boot entries by default
- Uses systemd-boot rather than GRUB

## Updates

### How do I update the system?

```bash
# Update system config (after modifying modules/)
sudo nixos-rebuild switch --flake .#<hostname>

# Update Home Manager user config (after modifying home/; Home Manager runs as a NixOS module, applied with the system rebuild)
sudo nixos-rebuild switch --flake .#<hostname>

# Update flake inputs (upgrade nixpkgs and other deps)
nix flake update

# Or use the update script (one-click flake update + system rebuild)
./scripts/update.sh
```

### How do I apply changes after modifying modules?

**Modify system modules** (`modules/` directory):
```bash
sudo nixos-rebuild switch --flake .#<hostname>
```

**Modify user configuration** (`home/` directory, applied with the system rebuild):
```bash
sudo nixos-rebuild switch --flake .#<hostname>
```

**Update both system and user configuration**:
```bash
./scripts/update.sh
```

### How do I verify configuration before deployment?

```bash
# Fast syntax check (no compile)
nix flake check --no-build

# Full test build (no deploy)
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel

# Preview what would change
nixos-rebuild dry-activate --flake .#<hostname>
```

### How do I rollback after update?

```bash
# List system generations
sudo nixos-rebuild list-generations

# Rollback to previous generation
sudo nixos-rebuild switch --rollback

# Rollback to a specific generation
sudo nixos-rebuild switch --generation <number>

# User configuration (home/) rolls back together with the system generation —
# no separate Home Manager rollback is needed
# List Home Manager generations (read-only): home-manager generations
```

### How do I clean old generations?

```bash
# Clean user generations
nix-collect-garbage -d

# Clean system generations
sudo nix-collect-garbage -d

# Or use the cleanup script (-a all, -s store only, -g old generations only)
./scripts/clean.sh -a
```
