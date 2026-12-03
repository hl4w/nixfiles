# HL4W (Hack Linux for Workflow) - Nixfiles for NixOS

**Version: v0.1.0**

A modern configuration repository built on NixOS 26.05, featuring a deeply tuned Hyprland & Niri desktop suite with native support for DMS Shell and Noctalia Shell. Nix Flakes + Home Manager manage system and user environments across multiple machines. The flake auto-discovers every subdirectory under `hosts/` via `builtins.readDir` — create `hosts/<host>/configuration.nix` and it appears in `nixosConfigurations` automatically, no flake.nix edits needed.

## Features

### Desktop & Appearance

- **Hyprland** / **Niri**: Wayland window managers (Hyprland uses the Lua config format since 0.55) [(details)](docs/architecture_en.md) [(shortcuts)](docs/shortcuts_en.md)
- **Selectable desktop shell**: native support for DMS Shell and Noctalia Shell, freely combined with KDE / Hyprland polkit agents [(architecture)](docs/architecture_en.md)
- **Unified theming**: GTK / Qt / Hyprland / Niri / Shell / SDDM / Fcitx5 all themed with Catppuccin [(architecture)](docs/architecture_en.md)
- **Wallpaper auto-coloring**: pywal extracts colors from the wallpaper and a watcher service follows wallpaper changes [(architecture)](docs/architecture_en.md)
- **Day/night theme switching**: automatically switches between light and dark styles by time of day [(architecture)](docs/architecture_en.md)

### Installation & System

- **One-command install**: `setup-disk.sh` handles GPT partitioning, LUKS2 + LVM encryption, formatting, mounting and config deployment; `install.sh` initializes the host configuration [(scripts)](#scripts)
- **GPU auto-detection**: detects NVIDIA / AMD / Intel GPUs during installation and configures drivers and kernel parameters accordingly [(architecture)](docs/architecture_en.md)
- **Modular architecture**: clear directory layout with a strict system/user boundary, easy to extend and maintain [(architecture)](docs/architecture_en.md)
- **Multi-host support**: desktops, laptops and servers managed together, with modules assembled by host type [(architecture)](docs/architecture_en.md)
- **Auto-discovered hosts**: flake.nix scans `hosts/` subdirectories with `builtins.readDir` — creating `hosts/<host>/configuration.nix` adds it to `nixosConfigurations` without touching flake.nix
- **NixOS 26.05 compatible**: uses `kdePackages` for consistent KDE package versions and `hardware.graphics` (NixOS 24.11+) instead of `hardware.opengl`
- **Lix-powered Nix**: uses Lix instead of vanilla Nix for faster evaluation and fetching
- **Optimized boot**: systemd-boot + Plymouth quiet boot with reduced boot logs
- **Modular audio**: unified audio module (rtkit + PipeWire + PulseAudio compatibility layer)
- **China mirror acceleration**: USTC, Tsinghua and BFSU mirrors configured by default to speed up binary downloads
- **flake.lock committed**: the pinned lock file ships in the repo root (v0.1.0), no `nix flake update` needed after cloning

### Chinese & Office

- **Chinese input method**: Fcitx5 + WowType (sentence-based pinyin, error-tolerant, hybrid input), plus a Catppuccin theme [(architecture)](docs/architecture_en.md)
- **Chinese fonts**: full coverage with Noto CJK, Source Han and WenQuanYi fonts [(architecture)](docs/architecture_en.md)
- **Spell checking**: system-level nuspell engine for English spell checking
- **WPS Office CN**: the Chinese edition of the office suite with better Chinese support
- **Nextcloud client**: cloud file synchronization support [(architecture)](docs/architecture_en.md)

### Terminal & Development

- **Default terminal foot**: lightweight high-performance terminal, with kitty and alacritty as alternatives [(architecture)](docs/architecture_en.md)
- **Modern CLI toolset**: eza, bat, fd, ripgrep, fzf, yazi (terminal file manager), zoxide (smart navigation), fastfetch, btop, dust, duf, tokei, hyperfine and procs replace classic tools
- **Polyglot development**: complete Go, Python, Rust and C/C++ environments with LSP support [(architecture)](docs/architecture_en.md)
- **Mouse side buttons**: back/forward bindings in Nemo, Firefox and other applications [(architecture)](docs/architecture_en.md)
- **Wallpaper repository**: full wallpaper collection at `https://github.com/hl4w/wallpaper.git`

## Requirements

| Item | Requirement |
|------|-------------|
| System | NixOS 26.05 installation media (ISO) recommended for fresh installs |
| Nix | Flakes enabled (`experimental-features = nix-command flakes`) |
| Privileges | `setup-disk.sh` requires root; `install.sh` needs permission to run `sudo nixos-generate-config` |
| Disk | The target disk is **completely wiped**; back up your data first |

## Quick Try (no install.sh required)

The repository ships a pre-built **demo** host (Hyprland + SDDM + Fcitx5 + WowType). Disk layout is auto-detected at Nix eval time by `modules/hardware/disk-auto.nix` — reads DMI (`/sys/class/dmi/id/*`) + `/dev` paths, picks the correct `/dev/vda*` (QEMU/KVM) or `/dev/sda*` / `/dev/nvme0n1p*` (VMware).

### Supported hypervisors for direct Demo deploy

| Hypervisor | Disk controller | Auto-picked module | Device path | Notes |
|------------|----------------|--------------------|-------------|-------|
| **VMware Workstation/ESXi** | SATA (vmw_pvscsi) | `disk-sata.nix` | `/dev/sda*` | VMware default; enable "Accelerate 3D graphics" |
| **VMware (NVMe mode)** | NVMe (vmware-nvme) | `disk-vmware-nvme.nix` | `/dev/nvme0n1p*` | Add NVMe controller in VM settings manually |
| **VirtualBox** | SATA (AHCI) | `disk-sata.nix` | `/dev/sda*` | Default SATA; Guest Additions included (`virtualisation.virtualbox.guest.enable`) for time sync, clipboard, auto-resize |
| **QEMU / KVM** | virtio-blk (default) | `disk-qemu.nix` | `/dev/vda*` | `qemu-system-x86_64` defaults to virtio |
| **Proxmox VE** | virtio-blk | `disk-qemu.nix` | `/dev/vda*` | Same as QEMU/KVM |

### Scenarios where demo is NOT recommended

Run `sudo nixos-generate-config --show-hardware-config` on those machines (its output overrides disk-auto.nix's `fileSystems`):

- **Hyper-V / Xen / bhyve** (disk controller not covered)
- **Bare-metal physical machines** (even if auto-detection happens to guess right, use nixos-generate-config for proper UUIDs and partition tables)
- **LVM / LUKS / custom partitioning** (demo assumes GPT + EFI 1G + root/swap 3 partitions)
- **ARM / aarch64 / RISC-V** (demo targets x86_64)

### Demo test walkthroughs (click to expand)

<details>
<summary><strong>🟦 VirtualBox</strong> — Works on Windows/macOS/Linux, fastest path to try the demo</summary>

Host-side VM creation (VirtualBox 7.x):

1. New VM → Type `Linux`, Version `Other Linux (64-bit)`, RAM ≥ 4G, CPUs ≥ 2
2. **Disk controller: keep default SATA (AHCI)** — don't switch to virtio-scsi or NVMe
3. Create VDI disk ≥ 20G (dynamically expanding is fine)
4. System → Firmware type: **EFI** (demo uses systemd-boot EFI loader, BIOS won't boot)
5. Display → Graphics controller: **VMSVGA**, VRAM 64M+, tick **Enable 3D acceleration** (Hyprland needs it)
6. Storage → Attach NixOS ISO to the SATA controller, boot it

```bash
# 1. Login as root, get online (VirtualBox NAT auto-DHCP)
lsblk    # confirm: VirtualBox SATA → /dev/sda

# 2. One-command install (-c = skip encryption, test-only)
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh -c /dev/sda demo demo

# 3. After reboot, verify disk-auto picked the right module (→ /dev/sda1)
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 4. Verify DMI detection (should see "VirtualBox" or "Oracle")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. Verify Guest Additions kernel modules loaded
lsmod | grep vbox        # vboxvideo / vboxguest / vboxsf

# 6. Deploy
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** Bidirectional clipboard must be enabled manually in VirtualBox → Input → Shared Clipboard; VMSVGA GPU acceleration is weaker than VMware vmwgfx.

</details>

<details>
<summary><strong>🟧 VMware Workstation / ESXi</strong> — Default SATA, best performance, full Hyprland GPU acceleration</summary>

Host-side VM creation (VMware Workstation 17.x):

1. New VM → Typical → Pick NixOS ISO as installer
2. Hardware compatibility keep default, firmware type **UEFI** (demo doesn't use BIOS)
3. CPUs ≥ 2, RAM ≥ 4G, **tick "Virtualize Intel VT-x/EPT or AMD-V/RVI"**
4. Network: **NAT** (simplest); Disk keep default **SCSI (vmw_pvscsi)** → /dev/sda
5. **Display → tick "Accelerate 3D graphics"** (Hyprland requires it — otherwise llvmpipe soft-rendering)
6. Disk ≥ 20G (split into multiple files is fine)

```bash
# 1. Login as root, get online (VMware NAT auto-DHCP)
lsblk    # confirm: VMware default SCSI → /dev/sda
#        if you manually added NVMe controller → /dev/nvme0n1 (disk-auto detects both)

# 2. One-command install (-c = skip encryption, test-only)
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh -c /dev/sda demo demo      # or /dev/nvme0n1

# 3. After reboot, verify disk-auto picked the right module
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device
# VMware SATA  → /dev/sda1  (disk-sata.nix)
# VMware NVMe  → /dev/nvme0n1p1  (disk-vmware-nvme.nix)

# 4. Verify DMI detection (should see "VMware" or "VMware, Inc.")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. Verify open-vm-tools service is up
systemctl status vmtoolsd          # active (running)

# 6. Verify vmwgfx GPU driver (Hyprland uses native VMware acceleration)
lspci | grep -i vga                 # VMware SVGA II
# After Hyprland starts:
# hyprctl info | grep renderer      # should be VMware SVGA II, not llvmpipe

# 7. Deploy
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** VMware NVMe controller must be manually added in VM settings → Hardware → Add Device (not present by default); some corporate IT environments block nested VT-x, ESXi requires BIOS-level VT-x/EPT enable.

</details>

<details>
<summary><strong>🐧 QEMU / KVM / Proxmox</strong> — Default virtio-blk → /dev/vda*, lightest weight</summary>

Host-side VM creation (qemu-system-x86_64 / libvirt / Proxmox):

**QEMU command-line (minimal):**

```bash
qemu-system-x86_64 \
  -enable-kvm -m 4G -smp 2 \
  -bios /usr/share/qemu/edk2-x86_64-code.fd \
  -drive if=virtio,file=nixos.qcow2,format=qcow2 \
  -netdev user,id=net0 -device virtio-net,netdev=net0 \
  -cdrom nixos-minimal-26.05.iso -boot d
```

**libvirt/virt-manager:**

1. New VM → Local install media → NixOS ISO
2. Configure RAM ≥ 4G, CPUs ≥ 2
3. **Disk bus: VirtIO** (default — demo relies on this to detect virtio-blk → /dev/vda*)
4. Graphics device: **virtio-gpu-pci** (Hyprland uses Virgl GPU acceleration under QEMU/KVM)
5. NIC: **virtio-net-pci**, enable EFI (OVMF)

```bash
# 1. Login as root, get online (virtio-net auto-DHCP)
lsblk    # confirm: QEMU/KVM virtio-blk → /dev/vda

# 2. One-command install (-c = skip encryption, test-only)
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh -c /dev/vda demo demo

# 3. After reboot, verify disk-auto picked the right module (→ /dev/vda1)
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 4. Verify DMI detection (KVM hosts emulate QEMU → should see "QEMU")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. Verify qemu-guest-agent service (demo includes it via mkDefault)
systemctl status qemu-guest-agent   # active (running)

# 6. Deploy
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** QEMU CLI requires explicit EFI firmware (`-bios edk2-x86_64-code.fd`) — systemd-boot won't boot otherwise; Proxmox VE needs VM → BIOS → **OVMF (UEFI)**, SCSI controller → **VirtIO SCSI single**.

</details>

## Quick Start

Pick the path that matches your situation: option 1 for a fresh machine, option 2 for an existing NixOS system, option 3 for full manual control.

### Option 1: Fresh install (boot from NixOS ISO)

No repository needs to be pre-cloned inside the ISO environment—`setup-disk.sh` clones the configuration repository to `/mnt/etc/nixos` after mounting the target disk, then calls `install.sh` non-interactively to generate the host configuration, `nix flake check` to validate syntax, and `nixos-generate-config --root /mnt` to write the hardware configuration. The user only needs to review the generated files and run `nixos-install`.

```bash
# 1. Download setup-disk.sh from Gitee or GitHub
curl -fsSL -o setup-disk.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh
# curl -fsSL -o setup-disk.sh https://raw.githubusercontent.com/hl4w/nixfiles/master/scripts/setup-disk.sh
chmod +x setup-disk.sh

# 2. Partition + encrypt + deploy config in one command (wipes the target disk)
#    <disk>      target disk device (e.g. /dev/nvme0n1, /dev/sda); partition names are derived
#    <hostname>  host name (also used as the flake configuration name)
#    <username>  user name
sudo ./setup-disk.sh <disk> <hostname> <username>

# Components are chosen interactively when omitted; they can also be passed explicitly
# sudo ./setup-disk.sh -T desktop -W hyprland -S dms <disk> <hostname> <username>

# To skip disk encryption (not recommended): add -c before the positional arguments
# sudo ./setup-disk.sh -c <disk> <hostname> <username>

# 3. When the script finishes, the repository is already at /mnt/etc/nixos;
#    review the hardware configuration, then install the system
cd /mnt/etc/nixos
# flake.lock is committed, no nix flake update needed on first build
sudo nixos-install --flake .#<hostname>

# 4. Reboot into the new system
reboot
```

`setup-disk.sh` runs: GPT partition table → EFI partition → data partition (a LUKS2 container when encryption is enabled) → LVM (swap/root logical volumes) → formatting → mounting → clone the repository to `/mnt/etc/nixos` → call `install.sh` with `-y` to generate host configuration and hardware configuration. LVM is used with or without encryption: the disk has only an EFI and a data partition, `/` and swap are logical volumes, and `/home` lives under `/`; swap takes 10% of the disk capacity (clamped to 2–16 GiB).

`-T` (`desktop`/`laptop`/`server`), `-W` (`hyprland`/`niri`) and `-S` (`dms`/`noctalia`) select the components. When omitted, an interactive terminal prompts for them (Enter keeps the defaults `desktop`/`hyprland`/`dms`); with `-y` or non-TTY stdin the defaults are used and automation never blocks; choosing `server` skips the window manager and desktop shell prompts. Invalid values fail fast.

> If you have already cloned the repository you can run `sudo ./scripts/setup-disk.sh` directly from the repo root—behavior is identical; the script always clones into `/mnt/etc/nixos` and continues the install flow from there.

### Option 2: Existing NixOS system, host configuration only

```bash
# 1. Clone the repository and cd into it
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git
# git clone --depth 1 https://github.com/hl4w/nixfiles.git
cd nixfiles

# flake.lock is committed, no nix flake update needed

# 2. Run install.sh to generate the host configuration (prompts interactively)
chmod +x scripts/install.sh
./scripts/install.sh

# Or pass every argument in one go
# ./scripts/install.sh -y -U myuser -H my-hostname -T desktop -W hyprland -S dms

# 3. After install.sh finishes, confirm the hardware configuration exists
ls hosts/<hostname>/hardware-configuration.nix || sudo nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix

# 4. Deploy the system configuration (includes the Home Manager user configuration; the first build is slower)
sudo nixos-rebuild switch --flake .#<hostname>
```

`install.sh` only creates `hosts/<hostname>/configuration.nix` and `home/hosts/<hostname>.nix` — no sed, no edits to tracked files. `builtins.readDir` in flake.nix auto-discovers the new host, so it immediately appears in `nixosConfigurations`. `install.sh` runs `git add hosts/<hostname> home/hosts/<hostname>.nix` at the end (Nix only reads tracked files in a git-backed flake, otherwise "not tracked by Git"), then finishes with `nix flake check` to validate syntax.

### Option 3: Manual deployment

```bash
# 1. Clone repository
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git
cd nixfiles

# flake.lock is committed, no nix flake update needed

# 2. Create the host configuration directory
mkdir -p hosts/<hostname>

# 3. Write hosts/<hostname>/configuration.nix
#    — declare users.users.<username> and home-manager.users.<username>
#    — flake.nix auto-discovers it, no flake.nix edit needed

# 4. Create the Home Manager user configuration
touch home/hosts/<hostname>.nix

# 5. Generate the hardware configuration (add --root /mnt when the target root is mounted there)
nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix

# 6. Stage the new files (Nix only reads tracked files in a git repo, otherwise "not tracked by Git")
git add hosts/<hostname> home/hosts/<hostname>.nix

# 7. Test build and deploy the system (the user profile is activated with the system rebuild)
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
sudo nixos-rebuild switch --flake .#<hostname>
```

[(Detailed installation guide)](docs/migration_en.md)

### Pre-deployment verification

```bash
# list all auto-discovered hosts
nix eval --apply builtins.attrNames .#nixosConfigurations

# evaluation check (no compilation, covers syntax + evaluation for every host)
nix flake check

# test build (no deployment)
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
```

> This repository exposes hosts via auto-discovery into `nixosConfigurations`, so always use the full attribute path; `nix build .#<hostname>` only works when the flake additionally exposes `packages.<system>.<hostname>`.
> The pre-built Demo host guarantees that `nix flake check` always succeeds. If `nix eval --apply builtins.attrNames .#nixosConfigurations` returns an empty list, the repository structure is incomplete or the `common` subdirectory is missing.

## Project Structure

```
.
├── hosts/                    # Host configurations (system level, native NixOS options)
│   ├── common/               # Shared system config (default / desktop-common / hardware-common)
│   ├── demo/                 # Preset Demo host (Hyprland + SDDM + Fcitx5 + WowType, buildable out of a fresh clone)
│   └── <host>/               # New host dir (install.sh-generated or hand-crafted)
├── modules/                  # System modules
│   ├── boot/                 # Boot configuration (systemd-boot, Plymouth)
│   ├── desktops/             # Desktop environments (hyprland, niri, sddm, shell-dms, shell-noctalia, unified-theme)
│   ├── hardware/             # Hardware config (nvidia, sound, bluetooth, firmware, mouse, qemu-guest-agent)
│   ├── input-method/         # Input method (Fcitx5 + WowType + Catppuccin theme)
│   ├── services/             # Services (network, security, virtualisation)
│   └── system/               # System basics (fonts, Lix, ...)
├── home/                     # Home Manager user config (user level, Home Manager-only options)
│   ├── common/               # Shared user modules (apps, cli, dev-lsp, editor, git, shell, fastfetch, rofi,
│   │                         #   input, hyprland, niri, theme-gtk, theme-hyprland, pywal, wallpaper-watcher)
│   └── hosts/                # Host-specific user config (one .nix file per host, generated by install.sh)
├── scripts/                  # Install and maintenance scripts (Chinese and English variants)
├── templates/                # Pure reference templates (install.sh does NOT depend on these; only for hand-crafting hosts)
│   └── host-template/        # Full configuration.nix example (desktop/laptop/server diffs + GPU params all commented)
├── wallpapers/               # Desktop wallpapers (auto-synced to ~/.wallpapers)
├── docs/                     # Documentation
├── secrets/                  # Sensitive configuration (not tracked)
├── flake.nix                 # Entry point — auto-discovers hosts/* subdirectories (builtins.readDir);
│                             #   zero edits to flake.nix are required to build a new host
└── flake.lock                # Pinned dependency lock file (v0.1.0, committed)
```

### Configuration Layers

| Directory | Level | Description |
|-----------|-------|-------------|
| `hosts/` | System | NixOS system configuration, managed by root, native NixOS options only |
| `modules/` | System | Reusable NixOS modules imported by multiple hosts |
| `home/` | User | Home Manager user configuration, managed by a regular user, Home Manager-only options |

> The two layers stay strictly separated: Home Manager options such as `gtk.*`, `xdg.*` and `wayland.windowManager.*` must not appear under `modules/`; conversely, system options such as `environment.systemPackages` and `services.*` must not be written into `home/`.

## User Declaration Sink

Since v0.1.0 the username is no longer hard-coded in flake.nix or hosts/common/default.nix. Each host's `configuration.nix` declares it directly:

```nix
# hosts/<hostname>/configuration.nix
users.users.<username> = {
  isNormalUser = true;
  extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
  shell = pkgs.zsh;
};

home-manager.users.<username> = import ../../home/hosts/<hostname>.nix;
```

The placeholder `userName` / `email` fields in `home/common/git.nix` now use `lib.mkDefault`. `install.sh` appends an override into the generated `home/hosts/<hostname>.nix` instead of sed-modifying any tracked file.

## Scripts

Every script ships in two variants (`*.sh` in Chinese, `*_en.sh` in English).

| Script | Purpose | Common options |
|--------|---------|----------------|
| `setup-disk.sh <disk> <host> <user>` | Fresh install: partitioning, LUKS2 + LVM encryption, format/mount, config deployment | `-y` non-interactive, `-c` disable encryption, `-r` repository URL, `-T/-W/-S` host type / window manager / desktop shell (interactive when omitted) |
| `install.sh` | Initialize host config: generate `hosts/<host>/configuration.nix` and `home/hosts/<host>.nix`, auto-git-add both paths when done, never touches tracked files | `-y` non-interactive, `-U` username, `-H` hostname, `-G/-E` Git user/email, `-T/-W/-S/-P` component selection, `-N` flake configuration name |
| `update.sh` | Update flake inputs and rebuild the system | `-H` hostname (auto-detected by default) |
| `clean.sh` | Clean the Nix store and old generations | `-s` store only, `-g` generations only, `-a` all (default), `-y` auto-confirm |
| `setup-direnv.sh` | Configure direnv automatic environment loading | `-y` non-interactive |
| `wallpaper-color.sh` | Wallpaper color extraction and palette application | `-w` explicit wallpaper, `-s` set by name, `-d` random, `-l` list, `-c` current palette, `-a` apply palette only |
| `wallpaper-watcher.sh` | Watch wallpaper changes and refresh colors (invoked by a systemd user service) | `WATCH_INTERVAL` environment variable for the polling interval (seconds, default 5) |

> All scripts use `set -euo pipefail` with explicit argument validation; `setup-disk.sh` verifies root privileges and block-device existence before any destructive operation.

## Daily Operations

```bash
# Deploy (system + user config in one command)
sudo nixos-rebuild switch --flake .#<hostname>

# Build only, no deployment
sudo nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel

# Rollback
sudo nixos-rebuild switch --rollback
sudo nixos-rebuild switch --generation <number>

# Inspect Home Manager generations (read-only; do not switch HM independently — generations roll over together with system rebuilds)
home-manager generations
home-manager news

# Update all flake inputs (nixpkgs, home-manager, wowtype, ...)
nix flake update

# ⚠️  If you ran nix flake update after pulling and flake.lock changed, DO NOT commit —
# the repository flake.lock corresponds to the pinned v0.1.0 baseline

# One-click update (flake update + system rebuild)
./scripts/update.sh

# Clean old generations and the Nix store
./scripts/clean.sh

# Evaluation check
nix flake check
```

## Documentation

Full documentation lives in `docs/`:

| Document | Description |
|----------|-------------|
| `docs/architecture.md` / `docs/architecture_en.md` | Architecture, module layout, configuration flow and CI |
| `docs/hardware-compatibility.md` / `docs/hardware-compatibility_en.md` | Hardware compatibility table (GPUs / audio / networking / Bluetooth / storage / VM guest agents) |
| `docs/migration.md` / `docs/migration_en.md` | Migration and installation guide |
| `docs/faq.md` / `docs/faq_en.md` | Common questions and troubleshooting |
| `docs/shortcuts.md` / `docs/shortcuts_en.md` | Shortcut reference (Hyprland / Niri) |
| `docs/glossary.md` / `docs/glossary_en.md` | Terminology glossary and style rules |
| `docs/CHANGELOG.md` / `docs/CHANGELOG_EN.md` | Changelog |

## FAQ

See the [(FAQ)](docs/faq_en.md) first.

## License

GNU General Public License v3.0
