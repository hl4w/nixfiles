# Glossary

This glossary defines the canonical terminology used throughout HL4W documentation. All English documents (README, `docs/*.md`) must follow this table; Chinese documents (`README_cn.md`, `docs/*_cn.md`) use the matching terms from [`glossary_cn.md`](glossary_cn.md).

> `docs/CHANGELOG_cn.md` (Chinese) and `docs/CHANGELOG.md` (English) record historical facts and keep their original wording; they are not retrofitted.
>
> Naming: every paired page in the repository - the root README, the nine docs under `docs/` and the change log - uses the bare name for English and `_cn` for Chinese (the forge always renders `README.md` as the landing page, so English takes the bare name).

## Product and versioning

| Canonical term | Code / identifier | Notes | Avoid |
|----------------|-------------------|-------|-------|
| HL4W (Hack Linux for Work) | — | Project name; spell out on first use | `Hack Linux`, `hl4w project` |
| configuration repository | — | What this repository is for | config repo, dotfiles repo |
| NixOS | `nixos-26.05` | Target release; spell out on first use | `26.05 system`, `NixOS 26` |
| Nix Flakes | `flake.nix`, `flake.lock` | Dependency locking and configuration entry point | `Flakes`, `flake file` (when meaning the entry point) |
| flake input | `inputs.*` | Flake dependency (nixpkgs, wowtype) | flake dependency, inputs |
| flake configuration name | `-N/--name`, `nixosConfigurations.<name>` | Configuration name used by the installer, defaults to the hostname | flake name |

## Configuration layers

| Canonical term | Code / identifier | Notes | Avoid |
|----------------|-------------------|-------|-------|
| system-level | `hosts/`, `modules/`, `nixosConfigurations` | NixOS configuration managed by root | system layer, root config |
| user-level | `home/`, `homeConfigurations` | Home Manager configuration managed by a regular user | user layer, normal config |
| Home Manager | `home-manager` (command) | User environment manager; do not abbreviate as "HM" in prose | HM, home manager |
| host | `hosts/<hostname>` | A managed device | machine, node, box |
| host type | `desktop`, `laptop`, `server` | Determines which modules are assembled | device type, machine type |

## Desktop components

| Canonical term | Code / identifier | Notes | Avoid |
|----------------|-------------------|-------|-------|
| window manager | `programs.hyprland`, `programs.niri` | Hyprland / Niri | WM |
| Lua config | `configType = "lua"`, `~/.config/hypr/hyprland.lua` | Hyprland 0.55+ official config format; when present `hyprland.conf` is ignored | lua config file, Lua script (when referring to config) |
| dispatcher | `hl.dsp.*` (e.g. `hl.dsp.window.close()`) | Function object that performs actions in Hyprland Lua | command, action command |
| workspace | `hl.dsp.focus({ workspace = N })` | Virtual desktop unit in Hyprland / Niri | desktop (when meaning virtual desktop) |
| desktop shell | option values `dms`, `noctalia` | Category of panel / shell components; the capitalized form `Desktop Shell` is fine in headings and table labels | shell component |
| DMS Shell | `dms-shell` (package/command), `programs.dms-shell` (module), `shell-dms.nix` | DankMaterialShell, lightweight desktop shell; `DMS` is the accepted short form once the full name has appeared | DMS-Shell, dms shell |
| Noctalia Shell | `noctalia-shell` (v4 package), `shell-noctalia.nix` | Noctalia desktop shell (v4 currently used) | Noctalia-Shell, Noctalia, noctalia shell |
| polkit agent | `-P/--polkit-agent`, `kde`, `hyprland` | Privilege escalation agent, i.e. `desktop.polkitAgent`; Desktop/Laptop only — a `server` does not import `modules/desktops/desktop.nix`, so `-P` is ignored there; the flag spelling `--polkit-agent` is the canonical identifier | polkit helper |
| input method | `fcitx5`, `wowtype` | Fcitx5 + WowType combination | IME, input framework |
| color scheme / theme | `adwaita-dark` | "theme" is the overall style, "color scheme" is the palette | skin, color theme |
| lock screen | `desktop.lockCommand` | Handled by the desktop shell's built-in lock (triggered over IPC); no hyprlock / swaylock is installed | screensaver, lock screen UI (when meaning the action) |
| lock command | `desktop.lockCommand`, `niri.apps.lock`, `hyprland.apps.lock` | The command shared by the lock shortcut and the launcher's lock entry, derived from `desktop.shell` by default | lock script, hyprlock |
| focus follows mouse | `niri.focusFollowsMouse`, `hyprland.followMouse` | Hovering focuses a window; off by default and must be enabled per host | hover focus, focus following |

## Installation and maintenance

| Canonical term | Code / identifier | Notes | Avoid |
|----------------|-------------------|-------|-------|
| installation script | `scripts/install.sh` | Generates host and user configuration | deploy script (when meaning this script) |
| disk setup script | `scripts/setup-disk.sh` | Partitioning, formatting, mounting (encryption optional) | install script, formatting script |
| installer image | NixOS ISO | NixOS image used for a fresh install | install disk, USB installer |
| wallpaper color extraction | `wal` (pywal) | Extracting colors from a wallpaper | auto-color (generic), color grabbing |
| apply color scheme | `wal -R`, `wallpaper-color.sh` | Writing the palette into applications | update colors |
| generation | NixOS / Home Manager generations | Snapshot of a system or user configuration | version, release (when meaning generation) |
| old generation | `clean.sh -g` | Non-current generation snapshot | old version |
| placeholder | `youruser`, `Your Name` | Template value awaiting replacement | variable, placeholder field |
| disk encryption | LUKS2, `cryptsetup` | This project uses a LUKS2 container | hard drive encryption, encrypted disk |
| logical volume (LV) | `lvcreate`, `root`/`swap` | LVM logical volume (this project creates only an EFI and a data partition; the data partition first becomes an LVM VG, which is then split into root and swap LVs, and `/home` lives under `/`) | partition (when meaning an LV) |

## Style rules

- Wrap code, commands, paths, and option names in backticks, e.g. `scripts/install.sh`, `programs.dms-shell`, `home.stateVersion`.
- Chinese documents use full-width punctuation; English documents use half-width punctuation with a single space between sentences.
- Keep paired ordering consistent: **DMS Shell / Noctalia Shell**, **Hyprland / Niri**, **GTK / Qt**.
- Always write version numbers as a lowercase `v` plus three segments, where the first two are the NixOS generation and the last two digits the release sequence within it (placeholder form `vX.Y.Z`).
- The repository version is bound to the NixOS release generation: `v26.05.NN` — the first two segments are the pinned generation (currently `26.05`) and the last two digits are this project's release sequence within that generation, zero-padded. The current `v26.05.05` ⇔ `nixos-26.05` and the next release is `v26.05.06`; within a generation the sequence increments with every tag, and a switch to 26.11 restarts it at `v26.11.01`. Changes are logged by date.
- A version number never points at a generation that does not exist: NixOS ships on a May / November cadence, so neither 26.04 nor 26.10 is a release generation and the second segment is always a real one such as `26.05` / `26.11` — the same reason the old-scheme `v0.1.4` / `v0.1.10` were absent. `v0.1.1`–`v0.1.5` are tags from the previous scheme, kept as-is and mapping to no generation.
- The single source of truth for this rule is the header comment in [flake.nix](../flake.nix); document headers normally reference it. A header that does spell the rule out must keep both language versions identical in wording and numbers.
- Use "desktop suite" for the component bundle this repository provides; keep "desktop environment" for the desktop session or environment itself.
