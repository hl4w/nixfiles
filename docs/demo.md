# Demo Slim Host Test Guide

The repo ships a **demo** slim preset (SDDM + Niri + Noctalia Shell; Chinese input uses the minimal fcitx5 pinyin tier, with no development toolchain, Docker, wallpaper color-extraction chain, system firmware, full font set, local documentation, boot splash, or graphical file manager — ideal for a quick VM trial). `modules/hardware/disk-auto.nix` **auto-detects the hypervisor at evaluation time**: it reads the DMI data and `/dev` device paths, then selects the matching disk module.

## Supported Hypervisors

| Hypervisor | Disk Controller | Auto-selected module | Device path | Notes |
|------------|-----------------|----------------------|-------------|-------|
| **VMware Workstation/ESXi** | SATA (vmw_pvscsi) | `disk-sata.nix` | `/dev/sda*` | VMware default; requires "Accelerate 3D graphics" |
| **VMware NVMe** | NVMe (vmware-nvme) | `disk-vmware-nvme.nix` | `/dev/nvme0n1p*` | Requires manually adding an NVMe controller in the VM settings |
| **VirtualBox** | SATA (AHCI) | `disk-sata.nix` | `/dev/sda*` | SATA by default; Guest Additions included, providing time sync, clipboard sharing, and automatic resolution adjustment |
| **QEMU / KVM** | virtio-blk (default) | `disk-qemu.nix` | `/dev/vda*` | qemu-system-x86_64 uses virtio by default |
| **Proxmox VE** | virtio-blk | `disk-qemu.nix` | `/dev/vda*` | Same as QEMU / KVM |

## Unsupported Scenarios

Do **not** deploy the demo preset directly in the following cases — run `sudo nixos-generate-config --show-hardware-config` first to generate a machine-specific `hardware-configuration.nix` (this overrides the `fileSystems` set by disk-auto.nix):

- **Hyper-V / Xen / bhyve** (disk controller outside the detection matrix)
- **Bare metal** (even when detection happens to hit the right device path, use nixos-generate-config to obtain the correct UUIDs and partition table)
- **LVM / LUKS / custom partition tables** (demo is fixed to GPT + EFI + root + swap)
- **ARM / aarch64 / RISC-V** (demo compiles for x86_64 only)

---

## Install Script Behavior Matrix

demo is a repo-prebuilt host: `hosts/demo/configuration.nix` already sets `desktop.windowManager = "niri"`, `desktop.shell = "noctalia"`, and `password = "demo"`. It writes no `time.timeZone`, so the demo machine runs in **UTC** — the module only sets `lib.mkDefault "UTC"`; add the option to your own host config for local time. `setup-disk.sh` and `install.sh` both handle prebuilt hosts specially, and their behavior depends on the flags you pass:

| Command example | Interactive prompts | Final desktop combo | Other demo slimming (enableInputMethod=false / docker=false, etc.) |
|----------------|--------------------|---------------------|---|
| `setup-disk.sh ... demo demo` (no extra flags) | Disk encryption only | Repo preset: niri + noctalia | ✅ Preserved |
| `setup-disk.sh ... demo demo -W hyprland -S dms` | Disk encryption only | User-specified: hyprland + dms | ✅ Preserved (patches desktop fields only) |
| `setup-disk.sh ... demo demo -W hyprland` | Disk encryption only | hyprland + repo shell (noctalia) | ✅ Preserved |
| `setup-disk.sh ... demo demo -f -W hyprland -S dms` | Full interaction (desktop + password) | User-specified: hyprland + dms | ❌ Lost (full rewrite, uses the combination given on the command line instead of the demo preset) |
| `install.sh -y -H demo -U demo` (non-interactive, no desktop flags) | None | Repo preset: niri + noctalia | ✅ Preserved |
| `install.sh -y -H demo -U demo -W hyprland -S dms` | None | Patched: hyprland + dms | ✅ Preserved |
| `install.sh -H demo -U demo` (interactive mode) | Skips host type / WM / Shell / polkit prompts; password only (or inherits repo preset) | Repo preset: niri + noctalia | ✅ Preserved |
| `setup-disk.sh ... alice alice -W hyprland -S dms` (new host) | Full interaction | User-specified: hyprland + dms | — (new host, no preset slimming) |

### Core Logic

1. **setup-disk.sh**: after cloning the repo it checks whether `hosts/$TARGET_HOSTNAME/configuration.nix` exists; if it does and the user did not pass `-T`, `-W`, or `-S`, the desktop prompts are skipped
2. **install.sh**: when a prebuilt host is detected and the user explicitly passed `-W/-S/-P`, it calls `patch_desktop_options()` to sed-patch the desktop fields in `configuration.nix` instead of performing a full rewrite
3. **Safety escape hatch**: `-f / --force` takes the full rewrite path and drops the demo slimming (intentional: force means you explicitly opt into a rewrite)

### Both Nix styles supported

The patch function handles both the per-line style demo uses and the block style install.sh generates:

```nix
# Style A (demo uses this)
nixfiles.locale = "zh_CN";   # demo writes Chinese explicitly: the option defaults to en_US and also decides fonts / IME / SDDM date format
desktop.windowManager = "niri";
desktop.shell = "noctalia";

# Style B (install.sh generates this; enableInputMethod follows --locale)
desktop = {
  windowManager = "niri";
  shell = "noctalia";
  enableInputMethod = true;
  polkitAgent = "kde";
};
```

---

## VirtualBox — Fastest path, works on Windows/macOS/Linux

Create the VM on the host (VirtualBox 7.x):

1. Type `Linux`, version `Other Linux (64-bit)`, RAM ≥ 4G, CPU ≥ 2
2. **Keep the default SATA (AHCI) disk controller** — do not switch to virtio-scsi or NVMe
3. VDI disk ≥ 20G (dynamically allocated is fine)
4. System → Firmware → **EFI** (demo uses the systemd-boot EFI loader; BIOS will not boot)
5. Display → Graphics controller **VMSVGA**, 64MB+ VRAM, enable **3D acceleration** (Hyprland requires it)
6. Storage → Attach NixOS ISO to SATA controller, boot install

```bash
# 1. Login as root, network (VirtualBox NAT auto DHCP)
lsblk    # confirm: VirtualBox SATA → /dev/sda

# 2. One-shot installer (partitions, mounts, generates the host config — nothing is on disk yet)
curl -fsSL https://raw.githubusercontent.com/hl4w/nixfiles/master/scripts/setup-disk.sh -o setup-disk.sh
sudo bash setup-disk.sh /dev/sda demo demo

# 3. Install the system (the setup script does not do this — skip it and the reboot boots nothing)
cd /mnt/etc/nixos && sudo nixos-install --flake .#demo

# 4. Reboot, then verify from /etc/nixos that disk-auto.nix picked the right module (→ /dev/sda1)
reboot
cd /etc/nixos
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 5. Verify DMI detection (should see "VirtualBox" or "Oracle")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 6. Verify Guest Additions kernel modules loaded
lsmod | grep vbox        # vboxvideo / vboxguest / vboxsf

# 7. Redeploy after later config changes
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** Bidirectional clipboard must be enabled manually under VirtualBox menu → Input → "Shared Clipboard"; VMSVGA GPU acceleration is weaker than VMware's vmwgfx.

---

## VMware Workstation / ESXi — Best performance, full GPU acceleration for Hyprland

Create the VM on the host (VMware Workstation 17.x):

1. Typical configuration → "Installer disc image file" → NixOS ISO
2. Keep the default hardware compatibility (Workstation 17.x); firmware **UEFI** (no BIOS)
3. CPU ≥ 2 cores, RAM ≥ 4G, check **"Virtualize Intel VT-x/EPT or AMD-V/RVI"**
4. Network **NAT**, keep the default disk **SCSI (vmw_pvscsi)** → /dev/sda
5. **Display → check "Accelerate 3D graphics"** (mandatory for Hyprland, otherwise rendering falls back entirely to llvmpipe software rendering)
6. Disk ≥ 20G

```bash
# 1. Login as root, network (VMware NAT auto DHCP)
lsblk    # confirm: VMware default SCSI → /dev/sda
#        If manually switched to NVMe → /dev/nvme0n1 (disk-auto detects it)

# 2. One-shot installer (partitions, mounts, generates the host config — nothing is on disk yet)
curl -fsSL https://raw.githubusercontent.com/hl4w/nixfiles/master/scripts/setup-disk.sh -o setup-disk.sh
sudo bash setup-disk.sh /dev/sda demo demo      # or /dev/nvme0n1

# 3. Install the system (skip this and the reboot boots nothing)
cd /mnt/etc/nixos && sudo nixos-install --flake .#demo

# 4. Reboot, then verify from /etc/nixos that disk-auto.nix picked the right module
reboot
cd /etc/nixos
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device
# VMware SATA  → /dev/sda1  (disk-sata.nix)
# VMware NVMe  → /dev/nvme0n1p1  (disk-vmware-nvme.nix)

# 5. Verify DMI detection (should see "VMware" or "VMware, Inc.")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 6. Verify the open-vm-tools service is ready
systemctl status vmtoolsd          # active (running)

# 7. Verify the vmwgfx GPU driver
lspci | grep -i vga                 # VMware SVGA II
# After Hyprland starts: hyprctl info | grep renderer  # VMware SVGA II (not llvmpipe)

# 8. Redeploy after later config changes
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** The VMware NVMe controller must be added manually under VM settings → Hardware → Add Device (it is not present by default); some enterprise IT environments restrict VT-x nested virtualization, and ESXi requires VT-x/EPT enabled in the BIOS.

---

## QEMU / KVM / Proxmox — Lightest, default virtio-blk → /dev/vda*

**QEMU command line (shortest form):**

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
2. RAM ≥ 4G, CPU ≥ 2
3. **Disk bus VirtIO** (the default)
4. GPU **virtio-gpu-pci** (Virgl GPU acceleration)
5. NIC **virtio-net-pci**, enable EFI (OVMF)

```bash
# 1. Login as root, network (virtio-net auto DHCP)
lsblk    # confirm: QEMU/KVM virtio-blk → /dev/vda

# 2. One-shot installer (partitions, mounts, generates the host config — nothing is on disk yet)
curl -fsSL https://raw.githubusercontent.com/hl4w/nixfiles/master/scripts/setup-disk.sh -o setup-disk.sh
sudo bash setup-disk.sh /dev/vda demo demo

# 3. Install the system (skip this and the reboot boots nothing)
cd /mnt/etc/nixos && sudo nixos-install --flake .#demo

# 4. Reboot, then verify from /etc/nixos that disk-auto.nix picked the right module (→ /dev/vda1)
reboot
cd /etc/nixos
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 5. Verify DMI detection (KVM host emulates QEMU → should see "QEMU")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 6. Verify the qemu-guest-agent service is ready
systemctl status qemu-guest-agent   # active (running)

# 7. Redeploy after later config changes
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** The QEMU command line must specify the EFI firmware explicitly (`-bios edk2-x86_64-code.fd`), otherwise demo's systemd-boot will not boot; Proxmox VE requires VM settings → BIOS → **OVMF (UEFI)** and SCSI controller → **VirtIO SCSI single**.
