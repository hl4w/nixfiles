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

For a fresh machine (booted from the NixOS ISO), run the disk setup script. After mounting the target disk, `setup-disk.sh` clones the repository to `/mnt/etc/nixos` (or runs `git pull --ff-only` when that directory already has a `.git`), then calls `install.sh` with `-y` to generate the host configuration and `hardware-configuration.nix` (`nixos-generate-config --root /mnt`), and finally does a single-host `nix eval …toplevel.drvPath` validation (120s timeout; failures/timeouts only warn and never block). `nix flake check --no-build` runs only after an interactive confirmation inside `install.sh` — it is not a mandatory step. The repository's `flake.lock` is committed (pinned to v0.1.0), so no additional locking is needed. Review the generated files, then run `nixos-install`:

```bash
# The script is committed with mode 644 (no exec bit), so invoke it through bash
sudo bash ./scripts/setup-disk.sh <disk> <hostname> <username>

# When the script finishes, cd to /mnt/etc/nixos and install
cd /mnt/etc/nixos
sudo nixos-install --flake .#<hostname>
```

If `-T/-W/-S` are omitted, the script prompts in an interactive terminal for host type, window manager and desktop shell (pressing Enter accepts the defaults `desktop`/`niri`/`noctalia`); with `-y` or non-TTY stdin it uses the defaults and does not block.

On an existing NixOS system, run `install.sh` to generate the host configuration:

**Method 1: Using install.sh (Recommended)**

```bash
# Clone repository
# Chinese users recommended to use Gitee mirror:
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git
# International users use GitHub:
# git clone --depth 1 https://github.com/hl4w/nixfiles.git
cd nixfiles

# flake.lock is committed (pinned to the v0.1.0 release), no refresh needed

# Run installation script (prompts interactively for each configuration item)
sudo bash ./scripts/install.sh
```

The prompt order is: username → hostname → initial login password (required for a new host) → flake config name → Git user name → Git email → host type → window manager → desktop shell → polkit agent → summary confirmation and GPU detection. The script only writes config and **never deploys**; run `sudo nixos-rebuild switch --flake .#<hostname>` yourself afterwards.

For non-interactive use all required flags must be present, e.g. `sudo bash ./scripts/install.sh -y -U john -H my-desktop -Q 'your-password' -T desktop -W niri -S noctalia -P kde` (`-y` only suppresses prompts: a new host still requires `-Q`, and a missing `-U/-H/-Q/-T/-W/-S` aborts; `-N` sets the flake configuration name; run `./scripts/install.sh -h` for all options).

**Method 2: Manual Installation**

1. Boot from NixOS installer
2. Partition your disk
3. Mount partitions
4. Clone this repository
5. Generate hardware config: `nixos-generate-config --show-hardware-config > hosts/your-host/hardware-configuration.nix`
6. Add the new files to the index (the flake only reads tracked files): `git add hosts/your-host home/hosts/your-host.nix`
7. Run: `sudo nixos-install --flake .#your-host`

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

### Entry point quick-reference: add / modify features

Want to add or change a feature? Find the matching row below — each entry names the exact file and option:

| What you want | File to edit | What to write |
|---------------|-------------|---------------|
| **Add a system-level package** (git, wget, curl — shared CLI available to all users) | `modules/system/default.nix` | `system.packages = with pkgs; [ ... ];` |
| **Add a user-level CLI** (btop, eza, ripgrep — personal daily tools) | `home/common/cli.nix` | `home.packages = with pkgs; [ ... ];` |
| **Add a desktop GUI app** (vlc, keepassxc, firefox) | `home/common/apps.nix` | `home.packages = with pkgs; [ ... ];` |
| **Add a dev tool / LSP** (clangd, gopls, pyright) | `home/common/dev-lsp.nix` | `home.packages = with pkgs; [ ... ];` |
| **Try a package quickly** (without touching the config) | Run once from the shell | `nix profile install nixpkgs#<pkg>`, remove with `nix profile remove <index>` |
| **Needed by this project only** | Run once from the shell | `nix shell nixpkgs#<pkg>` — disappears when you exit |
| **Enable Docker daemon** | Your host's `configuration.nix` (NOT `virtualisation.nix`) | `virtualisation.docker.enable = true;` + add `"docker"` to `extraGroups` |
| **Enable Libvirt / virt manager** | Your host's `configuration.nix` | `virtualisation.libvirtd.enable = true;` |
| **Switch window manager** (Hyprland ↔ Niri) | Your host's `configuration.nix` | `desktop.windowManager = "hyprland"` or `"niri"` |
| **Switch desktop shell** (Noctalia ↔ DMS) | Your host's `configuration.nix` | `desktop.shell = "noctalia"` or `"dms"` |
| **Add custom fonts** | `modules/system/fonts.nix` | `fonts.packages = with pkgs; [ ... ];` |
| **Enable Fcitx5 Chinese input method** | Auto-configured | Set `desktop.enableInputMethod = true` on your host (the demo host also has it `true`, just with the minimal `pinyin` engine) |
| **Enable NVIDIA driver** | Your host's `configuration.nix` | `hardware.nvidia.enable = true;` (default `mkDefault false`) |
| **Enable Bluetooth** | Auto-configured | `hardware/bluetooth.nix` is imported; `services.bluetooth.enable = true` |
| **Enable WiFi** | Auto-configured | NetworkManager is enabled by default, and USB WiFi adapters are detected automatically |
| **Enable printer support** | Your host's `configuration.nix` | `services.printing.enable = true;` |

> [!IMPORTANT]
> After any change, apply with: `sudo nixos-rebuild switch --flake .#<hostname>`

#### Which package layer should I use?

| Scenario | Layer | Why |
|----------|-------|-----|
| All users need it, and it is part of the system itself | System-level `system.packages` | Managed by system rebuilds, never lost |
| For yourself only, left behind when you change hosts | User-level `home.packages` | Lightweight, controlled separately by `home-manager switch` |
| Quick trial to see whether it is worth keeping | `nix profile` | Nothing to commit to Git — uninstall cleanly with `nix profile remove` |
| Only needed in this project | `nix shell` / `devShell` | Isolated, no global pollution, gone on exit |

#### Docker enable — detailed steps

Docker is disabled by default (~200MB of extra dependencies; the demo slim host explicitly turns it off). **Do NOT** edit `modules/services/virtualisation.nix` — its `mkDefault false` exists so that hosts can override it. Edit your own host configuration instead:

```nix
# hosts/<your-host>/configuration.nix
{ ... }:

{
  virtualisation.docker.enable = true;

  # User group: only docker-group users can operate the daemon
  users.users.yourname.extraGroups = [ "wheel" "docker" "networkmanager" "video" "audio" ];
}
```

The demo host (`hosts/demo/configuration.nix`) already sets `virtualisation.docker.enable = false;` — change it to `true`.

**After enabling Docker**: log out and back in (`exec su -l yourname`) or reboot for the `docker` group membership to take effect.

#### Package addition — code examples

**System-level** (`modules/system/default.nix`):

```nix
system.packages = with pkgs; [
  git wget curl tmux zsh vim nano
  # New:
  fzf fd ripgrep
];
```

**User-level** (`home/common/cli.nix` / `apps.nix`):

```nix
home.packages = with pkgs; [
  fastfetch btop eza bat
  # New:
  tokei procs hyperfine
];
```

> [!TIP]
> Prefer user-level packages in `home/common/cli.nix` / `apps.nix` over the system level: rebuilds are faster and the scope is narrower.

### How do I add custom fonts?

Fonts are managed centrally at the system level in `modules/system/fonts.nix`:

```nix
fonts.packages = with pkgs; [
  noto-fonts-cjk-sans
  noto-fonts-cjk-serif
  noto-fonts-color-emoji
  source-han-sans-sc
  source-han-serif-sc
  wqy_microhei
  wqy_zenhei
  nerd-fonts.jetbrains-mono
  # Add your fonts here:
  # fira-code
  # material-design-icons
];

# FontConfig fallback order
fonts.fontconfig.defaultFonts = {
  monospace = [ "JetBrainsMono Nerd Font" ];
  sans-serif = [ "Noto Sans CJK SC" ];
  serif = [ "Noto Serif CJK SC" ];
};
```

Apply the change with `sudo nixos-rebuild switch --flake .#<hostname>`.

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

Lix is a high-performance alternative implementation of the Nix package manager:

- **Advantages**: Faster than upstream Nix — up to 2-3x faster evaluation and fetching
- **Compatibility**: Fully compatible with every Nix feature (flakes, nix-command, nix-shell, etc.)
- **Configuration**: Auto-configured through an overlay in `modules/system/default.nix`

Verify installation:
```bash
nix --version
# Output: nix (Lix, like Nix) 2.x.x
```

### How do I configure Hyprland / Niri?

**Hyprland**: System-level enablement lives in `modules/desktops/hyprland.nix`; keybindings, window rules, gaps, animations and other details live in `home/common/hyprland.nix` and use Lua syntax (`configType = "lua"`; Home Manager generates `~/.config/hypr/hyprland.lua`). The mapping is: section config goes in `settings.config` (rendered as `hl.config({...})`), keybindings in `settings.bind` (`hl.bind(...)` + `hl.dsp.*`), window rules in `settings.window_rule` (`hl.window_rule(...)`), and colors in `home/common/theme-hyprland.nix` (`settings.config.decoration` etc., deep-merged with the former).

**Niri**: System-level enablement lives in `modules/desktops/niri.nix`; keybindings and other details live in `home/common/niri.nix`.

The complete shortcut list is in `docs/shortcuts.md`.

### How do I configure DMS Shell / Noctalia Shell?

Both are enabled via official NixOS modules:

**DMS Shell**: `modules/desktops/shell-dms.nix` uses `programs.dms-shell.enable = true`. The module ships its own dependencies plus the `dms.service` systemd user unit, so no manual service or dependency declarations are needed.

**Noctalia Shell**: `modules/desktops/shell-noctalia.nix` uses `programs.noctalia-shell.enable = true`; also make sure `services.upower.enable = true` (required by Noctalia v4).

Specify which shell to use in the host configuration (required, no default):

```nix
# hosts/<hostname>/configuration.nix
desktop.shell = "dms";       # or "noctalia"
```

### How do I configure input method (Chinese)?

Two engine tiers exist: **WowType** (the default tier — sentence pinyin, an fcitx5 addon from the flake input `wowtype`) and **pinyin** (the minimal tier — only the pinyin engine shipped with `fcitx5-chinese-addons`; the demo host uses this tier). The default engine and the input method list are fully declarative — everything works after a rebuild, with **zero manual commands**.

#### Two-layer responsibility split

| Layer | File | What it does |
|---|---|---|
| **System** | `modules/input-method/default.nix` | Installs the fcitx5 framework and the pinyin engine; `enableInputMethod` (on by default) + `inputMethodEngine` (`wowtype` / `pinyin`). The wowtype tier additionally installs the WowType addon and the catppuccin-fcitx5 theme. The fcitx5 core, GTK/Qt IM modules and fcitx5-configtool all come from nixpkgs' `fcitx5-with-addons` wrapper |
| **User (HM)** | `home/common/input-method.nix` | Writes `~/.config/fcitx5/profile` (WowType as default) and `~/.config/fcitx5/conf/classicui.conf` (Catppuccin theme); imported for the wowtype tier only — the pinyin tier writes its profile to the system-wide `/etc/xdg/fcitx5/profile` |

#### Host toggle

- On by default, using the full tier (`desktop.enableInputMethod = true`, `desktop.inputMethodEngine = "wowtype"`)
- Demo host: on, but uses the minimal tier (`inputMethodEngine = "pinyin"` — no WowType model / theme / configtool)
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

This configuration includes a wallpaper-based auto-color system built on `pywal`:

```bash
# Set specified wallpaper and apply colors (-s requires a name or path)
wp-color -s my-wallpaper.png

# Pick a random wallpaper from ~/Pictures/Wallpapers (same as wp-color -d)
wp-random

# Apply the current color scheme only (no wallpaper change, no re-extraction)
wp-color -a

# List available wallpapers / show current colors
wp-color -l
wp-color -c
```

Colors are extracted from the wallpaper and applied to the terminals (alacritty, kitty, foot), the Starship prompt and Neovim. (DMS Shell / Noctalia Shell derive colors from the wallpaper themselves and never read `~/.cache/wal`.)

**Auto Watcher**: a `wallpaper-watcher` systemd user service re-extracts colors whenever the wallpaper in `~/Pictures/Wallpapers` changes. Check its status with `systemctl --user status wallpaper-watcher`.

### Wallpaper colors not applying?

Checklist:
- `pywal` is installed (declared in `modules/desktops/unified-theme.nix`)
- Wallpaper directory exists: `~/Pictures/Wallpapers` (auto-created on first login)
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

The unified theme supports automatic day/night switching based on the time of day:

```bash
# Auto-switch based on time (light: 6:00-18:00, dark: other times)
theme-auto

# Manually switch to dark theme
theme-dark

# Manually switch to light theme
theme-light
```

**Switching time configuration** (`hosts/<hostname>/configuration.nix`):

```nix
desktop.unified-theme = {
  themeMode = "auto";    // dark / light / auto
  dayStart = 6;          // Day start hour
  nightStart = 18;       // Night start hour
};
```

### How do I configure Chinese mirrors?

Mirrors are configured in both `flake.nix` (nixConfig) and `modules/system/default.nix` (nix.settings):

```nix
substituters = [
  "https://mirrors.ustc.edu.cn/nix-channels/store"  // USTC (recommended)
  "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"  // Tsinghua
  "https://mirrors.bfsu.edu.cn/nix-channels/store"  // BFSU
  "https://cache.nixos.org"  // Official (fallback)
];
```

### How to speed up Live ISO first rebuild?

On the first rebuild, the system pulls binaries from the substituters defined in `nixConfig.substituters`, in priority order:

```nix
substituters = [
  "https://mirrors.ustc.edu.cn/nix-channels/store"  // USTC (recommended)
  "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"  // Tsinghua
  "https://mirrors.bfsu.edu.cn/nix-channels/store"  // BFSU
  "https://cache.nixos.org"  // Official (fallback)
];
trusted-public-keys = [
  "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
  "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
];
```

On the Live ISO before the first rebuild, `/etc/nix/nix.conf` does not exist yet, so the daemon reads `substituters` and `experimental-features` from the flake's `nixConfig` (not restricted, so these can be passed down). After deployment, `nix.settings` in `modules/system/default.nix` declares the final configuration and overrides those daemon-level temporary values.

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
// Correct
qt6Packages.qtwayland
kdePackages.polkit-kde-agent-1
qt6Packages.fcitx5-configtool
qt6Packages.fcitx5-chinese-addons

// Wrong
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
echo $GTK_IM_MODULE   // should be fcitx
echo $QT_IM_MODULE    // should be fcitx
```

### Binary download is slow

Make sure Chinese mirrors are configured in `flake.nix` and `modules/system/default.nix`. Verify with:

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
