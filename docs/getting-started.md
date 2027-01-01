# Getting Started (Installation Guide)

Turn this repo into a machine you can log into: which path to take, what each step does, how to verify success, where to look when it fails. Module internals live in [Architecture](architecture.md), day-to-day upkeep in the [FAQ](faq.md).

## How to use this page

- Bare machine + NixOS installation media → [Path A](#path-a-fresh-install-booted-from-a-nixos-iso)
- The machine already runs NixOS → [Path B](#path-b-existing-nixos)
- Just want to see the desktop first → [Quick VM trial](#quick-vm-trial)
- Installed, but cannot log in → jump to [triage](#where-to-look-when-it-fails-triage-by-stage)

## Before you start

| Item | Requirement |
|:---|:---|
| Media | NixOS 26.05 ISO ([download](https://nixos.org/download/#nixos-iso), or the [Tsinghua mirror](https://mirrors.tuna.tsinghua.edu.cn/nixos-images/nixos-26.05/) in China), architecture `x86_64-linux` |
| Firmware | **UEFI**. The script only creates GPT + one ESP and the config pins `systemd-boot.enable = true` / `grub.enable = false`, so legacy BIOS cannot produce a bootable system |
| Disk | ≥ 20 GiB (40 GiB is safer): the ESP gets 512 MiB on disks ≥10 GiB, swap takes 10% clamped to 2–16 GiB, the rest goes to root. **The target disk is wiped** |
| Network / privilege | Online throughout (`nixos-install` downloads and builds the whole desktop closure); wired NICs get DHCP, wireless connects with `nmtui` in the installer. The media drops you into a root shell, on an existing system use `sudo` |
| Memory | ≥ 4 GiB — the first build compiles many packages in parallel and gets OOM-killed on small machines |

## Abroad or on a corporate network: check the mirrors first

The default list is USTC + Tsinghua + the official cache ([`lib/cache.nix`](../lib/cache.nix)) and is tuned for networks in China. From abroad or behind a corporate egress, those mirrors may be a detour or unreachable, and `nixos-install` downloads every package from whichever source answers first. Measure before committing:

```bash
for s in https://mirrors.ustc.edu.cn/nix-channels/store \
         https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store \
         https://cache.nixos.org; do
  curl -sS -o /dev/null -m 5 -w "%{url_effective} ip=%{remote_ip} connect=%{time_connect}s ttfb=%{time_starttransfer}s\n" \
    "$s/nix-cache-info"
  curl -sSI -m 5 "$s/nix-cache-info" | grep -iE '^(server|via|cf-ray|x-cache|age):'
done
```

How to read it: a cross-border `connect` (say 150 ms or more), a `remote_ip` inside China, and headers with only `server: nginx` and no `cf-ray` / `via` mean that mirror has no nearby node and is pure detour. `nix-cache-info` is a few hundred bytes, so it **cannot measure bandwidth** — it only tells you reachability and detour.

There are two places to act, depending on whether the change is for one host or for all of them:

1. **This host only (recommended)**: pass the tier when generating the config, or add one option line.

   ```bash
   # New host: --cache-region=global writes
   #   nixfiles.cache.region = "global";
   # into the generated configuration.nix
   ./scripts/install.sh -y -U john -H my-pc -T desktop -W niri -S noctalia --cache-region=global
   ```

   An existing host config is never rewritten (the script does not touch tracked files), so add the same line by hand; switch back by deleting it or setting `"cn"`.

2. **All hosts**: edit `substitutersCN` in [`lib/cache.nix`](../lib/cache.nix) (definitely abroad: keep only `[ "https://cache.nixos.org" ]`; mixed: put the official cache first).

`nixfiles.cache.region` only switches the list; the public keys are shared (the mirrors serve the official signatures). `"cn"` is the default, so domestic hosts need no line at all. The install-time probe (`scripts/lib/nix-cache.sh`) only reorders `/etc/nix/nix.conf` on the **Live ISO**; after installation the order comes from the two mechanisms above — the host tier first, then `lib/cache.nix`.

## Which path to choose

- **Path A · `setup-disk.sh`**: fresh install from the media, the script partitions; the last command is `nixos-install --flake .#<hostname>`; on failure wipe the disk and rerun.
- **Path B · `install.sh`**: existing NixOS, config rebuild only; the last command is `nixos-rebuild switch --flake .#<hostname>`; on failure use `nixos-rebuild switch --rollback`.

Both paths share the same `hosts/<hostname>/configuration.nix`, so switching paths needs no config edits; `fileSystems` always come from the generated `hosts/<hostname>/hardware-configuration.nix`.

Both paths ask you to pick a window manager (`niri` / `hyprland`) and a desktop shell (`noctalia` / `dms`). Of the four combinations, **Niri + Noctalia** and **Niri + DMS** have been verified on real hardware; **Hyprland + Noctalia** and **Hyprland + DMS** are usable but have no on-hardware run on record yet — reports are welcome. Note that the `hyprland-config` / `niri-config` checks under `lib/checks` are static validation only (`Hyprland --verify-config`, falling back to `luac -p` for Lua syntax inside the sandbox), not a runtime verification.

## Path A: fresh install (booted from a NixOS ISO)

### 1. Identify the target disk

```bash
lsblk -o NAME,SIZE,MODEL,TYPE
```

Pick the `TYPE=disk` entry whose size matches your target; `RM=1` or `TRAN=usb` is usually your USB stick. Partition names are derived by the script (NVMe / mmcblk / loop use `p1`/`p2`, `sdX` / `vdX` use `1`/`2`) — do not type them yourself.

### 2. Fetch and run the script

```bash
curl -fsSL -o setup-disk.sh https://raw.githubusercontent.com/hl4w/nixfiles/master/scripts/setup-disk.sh
sudo bash setup-disk.sh /dev/nvme0n1 myhost myuser   # curl saves it as 644, no exec bit
```

Three positional arguments, fixed order: `<disk> <hostname> <username>`; a missing one prints usage and exits. The prompts, in order: wipe confirmation (`-f` / `-y` skips) → enable LUKS2 encryption (asked only when neither `-y` nor `-e` is passed; Enter means no — with a non-terminal stdin `read` hits EOF immediately, `REPLY` stays empty and the script treats it as "no", continuing unencrypted) → encryption password twice (only when encrypting; never empty, a mismatch aborts before the partition table is touched) → host type / window manager / desktop shell (skipped entirely when `hosts/<hostname>/configuration.nix` exists; a matching `-T`/`-W`/`-S` suppresses its prompt) → target system language and time zone (see the next two rows; the time-zone question offers a short city list plus keyword search over `timedatectl list-timezones`) → login password twice (**required**; skipped for preset hosts that ship `password`, and `INITIAL_PASSWORD` works too).

#### Flags

| Flag | Purpose | Value / default |
|:---|:---|:---|
| `-T, --host-type` | Host type | `desktop` (default) / `laptop` (adds Bluetooth and power management) / `server` (no desktop) |
| `-W, --wm` | Window manager | `niri` (default) / `hyprland`; ignored with `-T server` |
| `-S, --shell` | Desktop shell | `noctalia` (default) / `dms`; ignored with `-T server` |
| `-e, --crypto` | Enable LUKS2 disk encryption | Boolean, off by default (plain storage) |
| `-f, --force-reformat` | Skip the wipe confirmation and additionally clear leftover GPT (backup header included) with `sgdisk --zap-all` | Boolean; does **not** skip the post-cleanup recheck |
| `-y, --yes` | Non-interactive: answer every prompt | Boolean; unset `-T`/`-W`/`-S` fall back to `desktop`/`niri`/`noctalia` |
| `-r, --repo-url` | Config repo URL | Defaults to `https://github.com/hl4w/nixfiles.git`; inside mainland China use the Gitee mirror `https://gitee.com/hl4w/nixfiles.git` |
| `-R, --cache-region` | Binary cache tier (forwarded to `install.sh`) | `cn` (default) / `global` (official cache only) |
| `-L, --locale` | Target system language (forwarded to `install.sh`) | `en_US` (default) / `zh_CN` (Chinese locale + CJK fonts + fcitx5). Does **not** change this script's own prompt language |
| `-Z, --timezone` | Target system time zone (forwarded to `install.sh`) | Any name from `timedatectl list-timezones`; default = the current environment's zone (usually `UTC` on the Live ISO) |
| `-h, --help` | Print usage | — |

Easy to trip over:
- `-e` is on/off only — there is **no** non-interactive password flag; the encryption password is always typed twice.
- `-y` only decides *whether to ask*, `-f` only decides *whether to re-confirm the wipe / scrub harder*; they are independent, and the disk is **rechecked either way** — with mounts, swap or filesystem signatures still present the script lists the culprits and exits.
- `-y` does **not** skip the password: it still prompts while stdin is a terminal; without a terminal (CI, pipes) you must pass `INITIAL_PASSWORD` or the script aborts (empty passwords are refused): `sudo env INITIAL_PASSWORD='your-password' bash setup-disk.sh -y /dev/nvme0n1 myhost myuser`.

#### Partitions the script creates

`p1` is the ESP (fat32, label `BOOT`) → `/mnt/boot`; on `p2` it builds LVM volume group `vg` with a swap LV (10% of capacity, clamped to 2–16 GiB) and a root LV (ext4, the remaining space) → `/mnt`. With `-e`, `p2` is first wrapped in LUKS2 (`/dev/mapper/cryptroot`); without it `p2` becomes the physical volume directly and the rest of the layout is identical. `/home` is not a separate partition — it lives under `/`.

### 3. Review the generated config

The script clones the repo to `/mnt/etc/nixos` and then calls `install.sh -y -H <hostname> -U <username> [-T … -W … -S … -L … -Z … -Q <password>]` to generate the host config:

```bash
cd /mnt/etc/nixos
ls hosts/myhost/                                   # expect two files
grep -nE 'hostName|password|windowManager|shell|nixfiles\.locale|time\.timeZone' hosts/myhost/configuration.nix
```

You must at least see `networking.hostName = "myhost";`, the plaintext `password = "<what you just typed>";` (see [misconceptions](#common-misconceptions)), the `windowManager` / `shell` pair matching your choices, `nixfiles.locale` / `time.timeZone` matching the language and zone you picked, and a `hardware-configuration.nix` with real UUIDs (produced by `nixos-generate-config --root /mnt` — do not hand-edit partition names). Path A never asks for a Git identity: with `-y` the name defaults to the username and the email to `<username>@example.com`; edit the two `programs.git.settings.user.*` lines in `home/hosts/myhost.nix` to change them.

> **Slow or private networks**: the `wowtype` input comes from a GitHub tarball and a timeout stalls the `install.sh` eval check; prepare a WowType source tree containing `flake.nix` and override it with `sudo env WOWTYPE_SRC=/path/to/WowType bash setup-disk.sh /dev/nvme0n1 myhost myuser` — the script writes `--override-input wowtype path:…` into the final `nixos-install` command.

### 4. Install the system

`setup-disk.sh` stops at "partitioned + config ready" — **nothing is on disk yet**, so run:

```bash
cd /mnt/etc/nixos
sudo nixos-install --flake .#myhost
```

The first run downloads and builds the whole desktop closure; the install only counts once it exits cleanly — Ctrl-C or a power loss leaves you with nothing.

### 5. Reboot and log in

```bash
reboot
```

SDDM appears and you log in with the username and **login password** from step 2 (the session is already Wayland); with encryption enabled, the **encryption password** comes first at the boot loader. The first thing after logging in is to take ownership of `/etc/nixos` (root installed it), otherwise git refuses with "dubious ownership" — see [must-do after the first login](#must-do-after-the-first-login).

## Path B: existing NixOS

### 1. Clone the repo

```bash
git clone --depth 1 https://github.com/hl4w/nixfiles.git ~/nixfiles && cd ~/nixfiles
# Inside mainland China: git clone --depth 1 https://gitee.com/hl4w/nixfiles.git ~/nixfiles
```

### 2. Run the installation script

```bash
sudo bash ./scripts/install.sh
```

Prompt order (new host): username → hostname → initial login password (**required** for a new host; optional when `hosts/<hostname>/configuration.nix` exists, empty = keep the password in shadow) → flake config name (default = hostname) → Git user name (empty = username) → Git email (empty = `<username>@example.com`) → host type → **Desktop/Laptop only:** window manager → desktop shell → polkit agent (default 1 = kde) → target system language → time zone → summary confirmation + automatic GPU detection.

A `server` host stops after the host type: it does not import `modules/desktops/desktop.nix`, so the three `desktop.*` questions are not asked and no desktop option is written (`-P/--polkit-agent` is ignored for it, with a warning).

#### Flags

| Flag | Purpose | Value / default |
|:---|:---|:---|
| `-U, --username` | Username | Prompted |
| `-H, --hostname` | Hostname (also the `hosts/<hostname>/` directory) | Prompted |
| `-Q, --password` | Initial login password | Prompted |
| `-G, --git-user` / `-E, --git-email` | Git identity | Empty → username / `<username>@example.com` |
| `-T, --host-type` | Host type | `desktop` / `laptop` / `server` |
| `-W, --wm` | Window manager | `niri` / `hyprland` (unused for `server`) |
| `-S, --shell` | Desktop shell | `noctalia` / `dms` (unused for `server`) |
| `-P, --polkit-agent` | polkit agent | `kde` (default) / `hyprland` (ignored for `server`) |
| `-N, --name` | Flake config name | Default = hostname |
| `-R, --cache-region` | Binary cache tier | `cn` (default) / `global` (official cache only) |
| `-L, --locale` | Target system language, written into the config as `nixfiles.locale` | `en_US` (default for a new host) / `zh_CN` (Chinese locale + CJK fonts + fcitx5); on an existing host the default is the value already in its config. Does **not** change this script's own prompt language |
| `-Z, --timezone` | Target system time zone, written into the config as `time.timeZone` | Any name from `timedatectl list-timezones`; default = the value already in an existing config, else the current environment's zone (`UTC` on the Live ISO) |
| `-y, --yes` | Non-interactive: a missing required argument aborts instead of blocking on a prompt | Boolean |
| `-f, --force` | Overwrite an existing host config (the old directory is renamed to `hosts/<hostname>_backup_<timestamp>`; only the newest backup is kept) | Boolean |
| `--reconfigure` | Ignore the existing `hosts/<hostname>/`: ask every question again and regenerate (the old directory is backed up exactly like `-f`; unlike `-f` it also re-opens the prompts a preset host would skip) | Boolean |

Limits of `-y` / `-f` / `-Q`, and backup behaviour:
- **`-y`**: still needs `-U` and `-H`; a new host (or a `-f` overwrite) also needs `-Q`, `-T` and, unless server, `-W` and `-S` — a single missing one aborts. Without `-f` an existing host directory is **kept as is**.
- **`-f`**: only an explicit `-f` rewrites; the old config is renamed rather than deleted, and applying `-f` to a preset host (e.g. `demo`) throws away its minimal config.
- **`-Q`**: only sets the initial value `nixos-install` writes into `/etc/shadow`, later changed with `passwd`; when the config already exists and is not rewritten, a different password is refused (the script never edits tracked files) — use `-f`, edit `hosts/<hostname>/configuration.nix` by hand, or run `passwd` after the install.
- **Backups**: every rewrite (`-f`, `--reconfigure`, the interactive "overwrite" answer) moves the old directory to `hosts/<hostname>_backup_<timestamp>` and prunes older copies, so at most one backup survives. A run interrupted mid-generation leaves `hosts/<hostname>/.install-incomplete`; the next run treats that host as unfinished — it asks every question again (so under `-y` it needs `-Q`, `-T` and, unless server, `-W`/`-S`) and backs the half-written directory up first.

`install.sh` writes `hosts/<hostname>/configuration.nix` (`users.users` / `home-manager.users` / GPU import / type differences) and `home/hosts/<hostname>.nix`, probes the running system for `hardware-configuration.nix` (`--root /mnt` when `/mnt` is mounted), and `git add`s **only newly generated** files (never commits); it never touches `flake.nix` (`builtins.readDir ./hosts` discovers new hosts) nor tracked files such as `hosts/common/`, `home/common/`, `modules/`.

### 3. Review the result

```bash
ls hosts/myhost/
grep -nE 'hostName|password|windowManager|shell' hosts/myhost/configuration.nix
grep -n 'device' hosts/myhost/hardware-configuration.nix
```

`fileSystems."/".device` must point at the real root partition; if the file is missing, create it:

```bash
sudo nixos-generate-config --show-hardware-config > hosts/myhost/hardware-configuration.nix
git add hosts/myhost/hardware-configuration.nix     # flake only reads tracked files
```

### 4. Deploy

```bash
sudo nixos-rebuild switch --flake .#myhost
```

Home Manager profiles activate with the system rebuild; there is no separate `home-manager switch` entry point.

The first `nixos-rebuild switch` needs network too: every input pinned in `flake.lock` is a GitHub repository (`NixOS/nixpkgs`, `nix-community/home-manager`, `Gloridust/WowType` and others), so the first rebuild fetches them into the local store and builds the whole system closure; later rebuilds reuse the local cache as long as the inputs are unchanged.

### 5. Finish

```bash
# install.sh has no SUDO_USER awareness and never chowns: sudo leaves hosts/…, home/hosts/… and .git/index owned by root, so git add/commit fails with permission denied
sudo chown -R "$USER" ~/nixfiles
```

On real hardware prefer `/dev/disk/by-id/…` for `disk.device` (model + serial are readable); use `/dev/disk/by-path/…` for virtio disks without a serial. That option only derives the boot mode and swapfile — it plays no part in partitioning.

## Quick VM trial

The repo ships a minimal `demo` host whose `disk-auto.nix` detects the hypervisor at eval time and picks the disk module; full steps are in the [Demo guide](demo.md). Three prerequisites: **UEFI firmware**, a disk **≥ 20 GiB**, and **3D acceleration** enabled (Hyprland / Niri need it).

## Verifying the install

Run these one by one after logging in:

```bash
# 1) Boot: systemd-boot lists a NixOS entry (not grub)
bootctl status | sed -n '1,12p'
# 2) A system generation exists
sudo nixos-rebuild list-generations | head -3
# 3) The repo sits in /etc/nixos (Path A installs); confirm you already own it
readlink -f /etc/nixos && ls -ld /etc/nixos
# 4) Wayland session, and the desktop combo matches your config
echo "$XDG_SESSION_TYPE / $XDG_CURRENT_DESKTOP"
# 5) User and groups (expect wheel / networkmanager / video / audio)
id
# 6) The input method is running
pgrep -a fcitx5
```

(3) deliberately avoids git: on Path A `/etc/nixos` was cloned by root and is owned by `root:root`, so running `git -C /etc/nixos log` right after the install always fails with **"detected dubious ownership"** — git's `safe.directory` protection (git ≥ 2.35.2), not a broken repo; it works once you chown the tree back (first item of the next section). `git config --global --add safe.directory /etc/nixos` only bypasses the check while the files stay root-owned, so editor saves, `git pull` and `nix flake update` still fail — do not adopt it as the default. If (4) disagrees with `desktop.windowManager` in `hosts/<hostname>/configuration.nix`, you either picked the wrong session at the login screen or forgot `nixos-rebuild switch`.

## Must-do after the first login

1. **Take ownership of `/etc/nixos`** (Path A): a root-owned repo makes git refuse to operate ("dubious ownership") and breaks editor saves and `git pull` — `sudo chown -R "$USER" /etc/nixos`.
2. **Change the password and drop the plaintext**: run `passwd` (the initial password is stored in plaintext in `hosts/<hostname>/configuration.nix`), then set `password` there to `null;` and run `sudo nixos-rebuild switch --flake .#<hostname>` (nixos-rebuild never overwrites a password already in shadow).
3. **Check `git status` and your Git identity**: the generated `hosts/<hostname>/` and `home/hosts/<hostname>.nix` are already `git add`-ed (add ≠ commit), and `hardware-configuration.nix` holds machine-private data — think before pushing; Path A leaves the Git name/email at defaults, so edit the two `programs.git.settings.user.*` lines in `home/hosts/<hostname>.nix`.
4. **Do not rush into `nix flake update`**: it is not an install step; run it only after editing `inputs` or to upgrade nixpkgs / Home Manager.
5. **No manual input-method registration**: WowType is written declaratively into `~/.config/fcitx5/profile` by Home Manager, so `wowtype-config --add-to-group` is unnecessary; change the engine or theme in `modules/input-method/default.nix` and `home/common/input-method.nix`, then `fcitx5 -r`.

## Where to look when it fails (triage by stage)

| Stage | Symptom | Fix |
|:---|:---|:---|
| Disk leftovers (pre-wipe or mid-install) | `still has mount points or active swap`, `recheck failed`; the script died halfway (power loss, Ctrl-C, busy disk) | Free the device (a shell cwd under `/mnt` also keeps it busy), then `sudo umount -R /mnt; sudo swapoff -a; sudo vgchange -an; sudo wipefs -af /dev/xxx` and rerun; add `-f` once the disk is known to be expendable. The script also self-cleans (`vgchange -an -ff`, `pvremove -ff`, per-partition `wipefs`), but a manual scrub is the fastest way out of a weird state |
| Partitioning / LVM | `parted` says `unable to inform the kernel of the change`; `pvcreate` says `Can't initialize … without -ff` | The first is harmless (GPT is written; the script then re-reads via `partprobe` / `partx` / `blockdev --rereadpt` — if the node never appears, confirm with `lsblk` and rerun). The second means a volume group is still around: `sudo vgs` → `sudo vgremove -f <vg>` → `sudo pvremove -ff -y <partition>` |
| Encryption | The two passwords differ / empty password | The script aborts before touching the partition table, just rerun. At boot the **encryption password** comes first and is unrelated to the login password |
| Clone | `git clone` fails or crawls | The default remote is GitHub; inside mainland China switch to the Gitee mirror with `-r https://gitee.com/hl4w/nixfiles.git`. On a slow link use `WOWTYPE_SRC` as in [Path A step 3](#3-review-the-generated-config) |
| install.sh eval check | `⏱ eval timeout (120s) — skipped, continuing` | Not an error, the install continues (the first eval pulls the flake inputs from GitHub — `nixpkgs`, `home-manager` and friends, see `flake.lock` — so an unreachable or slow network hits this 120s cap). Wait longer with `EVAL_TIMEOUT=600`; non-timeout eval errors are non-fatal too |
| install.sh password | `host X config exists and was not rewritten, the password cannot be written`, `generated hosts/… has no valid password, aborted` | For the first use `-f`, edit that file by hand, or run `passwd` afterwards; the second is a guard — an empty password means nobody can log in, so pass `-Q` or answer the prompt |
| nixos-install | Build failure / appears stuck | Suspect disk space and memory first (the Nix store needs >10 GiB); the real error is in the last build log block above the prompt |
| After install · git operations | `git -C /etc/nixos …` fails with "detected dubious ownership" | `/etc/nixos` was cloned by root: `sudo chown -R "$USER" /etc/nixos`. `safe.directory` only bypasses the check while the files stay root-owned — not recommended |
| Cannot get in (login loop / black screen to tty) | The login screen loops back, or a black screen lands on tty | Switch to a tty (Ctrl+Alt+F2) and check `journalctl -b -u sddm -n 50`, `journalctl -b -p err`; in a VM confirm UEFI firmware, video memory and 3D acceleration first (see [demo.md](demo.md)). Forgot the password: recover from the media — mount the root partition (unlock and `vgchange -ay` first when encrypted) → `sudo nixos-enter --root /mnt` → `passwd <user>` |

## Common misconceptions

- **"`setup-disk.sh` finishing means it is installed"** — it only partitions, mounts, clones and generates config; without `nixos-install --flake .#<hostname>` a reboot does nothing.
- **"The encryption password is the login password"** — two values, two moments: the first unlocks the disk at the boot loader, the second logs you into the desktop.
- **"An empty password still installs"** — no. A new host needs a non-empty password and `install.sh` revalidates it; an empty one is locked to `!` and nobody can log in.
- **"The password is just a local file"** — the login password is written in plaintext into `hosts/<hostname>/configuration.nix` and `git add`-ed into the index (not committed); handle it as described in [must-do after the first login](#must-do-after-the-first-login).

## Next steps

| What you want to do | Where to go |
|:---|:---|
| Apply config changes, verify before deploying, roll back, clean old generations | FAQ: [apply changes after modifying modules](faq.md#how-do-i-apply-changes-after-modifying-modules), [verify before deployment](faq.md#how-do-i-verify-configuration-before-deployment), [rollback](faq.md#how-do-i-rollback-after-update), [clean old generations](faq.md#how-do-i-clean-old-generations) |
| After install: add software / services, change the default editor, customize one host only | [Customization Guide](customize.md) |
| Update the system / update flake inputs | [FAQ: update the system](faq.md#how-do-i-update-the-system), [Architecture: system updates](architecture.md#system-updates) |
| Switch window manager, desktop shell, input method or wallpaper | [FAQ: Configuration](faq.md#configuration) |
| Add a new host on an installed system | [FAQ: add a new host](faq.md#how-do-i-add-a-new-host), [Architecture: adding a new host](architecture.md#adding-a-new-host) |
| Look up keybindings | [Shortcuts](shortcuts.md) |
| Check whether your GPU / Wi-Fi card is supported | [Hardware compatibility](hardware-compatibility.md) |
| Understand module boundaries and call topology | [Architecture](architecture.md) |
| Move dotfiles from an old machine | [Migration guide](migration.md) |
| Review change history | [Changelog](CHANGELOG.md) |
