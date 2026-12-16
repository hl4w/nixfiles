# Demo Slim Host Test Guide

The repo ships a **demo** slim preset (Niri + SDDM + Noctalia Shell; Chinese input via the minimal fcitx5 pinyin tier, no dev toolchain / Docker / wallpaper-color chain — ideal for quick VM test drives). Disk layout is auto-detected at Nix eval time by `modules/hardware/disk-auto.nix` — reads DMI + `/dev` paths and picks the right disk module.

## Supported Hypervisors

| Hypervisor | Disk Controller | Auto-selected module | Device path | Notes |
|------------|-----------------|----------------------|-------------|-------|
| **VMware Workstation/ESXi** | SATA (vmw_pvscsi) | `disk-sata.nix` | `/dev/sda*` | VMware default; enable "Accelerate 3D graphics" |
| **VMware NVMe** | NVMe (vmware-nvme) | `disk-vmware-nvme.nix` | `/dev/nvme0n1p*` | Manually add NVMe controller in VM settings |
| **VirtualBox** | SATA (AHCI) | `disk-sata.nix` | `/dev/sda*` | Default SATA; Guest Additions included (time sync, clipboard, auto-resize) |
| **QEMU / KVM** | virtio-blk (default) | `disk-qemu.nix` | `/dev/vda*` | qemu-system-x86_64 defaults to virtio |
| **Proxmox VE** | virtio-blk | `disk-qemu.nix` | `/dev/vda*` | Same as QEMU/KVM |

## Unsupported Scenarios

Do **not** use the demo preset directly for these — run `sudo nixos-generate-config --show-hardware-config` to generate a machine-specific `hardware-configuration.nix`:

- **Hyper-V / Xen / bhyve** (disk controller not in the detection matrix)
- **Bare metal** (even if detection happens to guess correctly, use nixos-generate-config for proper UUIDs and partition tables)
- **LVM / LUKS / custom partition tables** (demo is fixed GPT + EFI + root + swap)
- **ARM / aarch64 / RISC-V** (demo compiles for x86_64 only)

---

## Install Script Behavior Matrix

demo is a repo-prebuilt host — `hosts/demo/configuration.nix` already sets `desktop.windowManager = "niri"`, `desktop.shell = "noctalia"`, and `password = "demo"`. Both `setup-disk.sh` and `install.sh` have special handling for prebuilt hosts; behavior varies by CLI flags:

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

1. **setup-disk.sh**: after cloning the repo, checks whether `hosts/$TARGET_HOSTNAME/configuration.nix` exists → exists AND user did not pass `-T/-W/-S` → skip desktop prompts
2. **install.sh**: detects prebuilt host + user passed `-W/-S/-P` → calls `patch_desktop_options()` which sed-patches desktop fields in-place instead of doing a full rewrite
3. **Safety escape hatch**: `-f / --force` → full rewrite path, demo slimming lost (intentional: force = you know what you're doing)

### Both Nix styles supported

The patch function handles both the dot-style demo uses and the block-style install.sh generates:

```nix
# Style A (demo uses this)
desktop.windowManager = "niri";
desktop.shell = "noctalia";

# Style B (install.sh generates this)
desktop = {
  windowManager = "niri";
  shell = "noctalia";
  enableInputMethod = true;
  polkitAgent = "kde";
};
```

---

## VirtualBox — Fastest path, works on Windows/macOS/Linux

Create VM (VirtualBox 7.x):

1. Type `Linux`, version `Other Linux (64-bit)`, RAM ≥ 4G, CPU ≥ 2
2. **Keep default SATA (AHCI) disk controller** — do not switch to virtio-scsi or NVMe
3. VDI disk ≥ 20G (dynamically expandable)
4. System → Firmware → **EFI** (demo uses systemd-boot, BIOS won't boot)
5. Display → Graphics controller **VMSVGA**, 64MB+ VRAM, enable **3D acceleration** (Hyprland requires it)
6. Storage → Attach NixOS ISO to SATA controller, boot install

```bash
# 1. Login as root, network (VirtualBox NAT auto DHCP)
lsblk    # confirm: VirtualBox SATA → /dev/sda

# 2. One-shot installer
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh /dev/sda demo demo

# 3. Reboot, verify disk-auto.nix picked the right module (→ /dev/sda1)
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 4. Verify DMI detection (should see "VirtualBox" or "Oracle")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. Verify Guest Additions kernel modules loaded
lsmod | grep vbox        # vboxvideo / vboxguest / vboxsf

# 6. Deploy
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** Bidirectional clipboard must be manually enabled in VirtualBox menu → Input → "Shared Clipboard"; VMSVGA GPU acceleration is weaker than VMware vmwgfx.

---

## VMware Workstation / ESXi — Best performance, full GPU acceleration for Hyprland

Create VM (VMware Workstation 17.x):

1. Typical config → "Installer disc image file" → NixOS ISO
2. Keep default hardware compatibility (Workstation 17.x), firmware **UEFI** (no BIOS)
3. CPU ≥ 2 cores, RAM ≥ 4G, check **"Virtualize Intel VT-x/EPT or AMD-V/RVI"**
4. Network **NAT**, disk keep default **SCSI (vmw_pvscsi)** → /dev/sda
5. **Display → check "Accelerate 3D graphics"** (Hyprland mandatory, otherwise llvmpipe soft render)
6. Disk ≥ 20G

```bash
# 1. Login as root, network (VMware NAT auto DHCP)
lsblk    # confirm: VMware default SCSI → /dev/sda
#        If manually switched to NVMe → /dev/nvme0n1 (disk-auto detects it)

# 2. One-shot installer
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh /dev/sda demo demo      # or /dev/nvme0n1

# 3. Reboot, verify disk-auto.nix picked the right module
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device
# VMware SATA  → /dev/sda1  (disk-sata.nix)
# VMware NVMe  → /dev/nvme0n1p1  (disk-vmware-nvme.nix)

# 4. Verify DMI detection (should see "VMware" or "VMware, Inc.")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. Verify open-vm-tools service ready
systemctl status vmtoolsd          # active (running)

# 6. Verify vmwgfx GPU driver
lspci | grep -i vga                 # VMware SVGA II
# After Hyprland starts: hyprctl info | grep renderer  # VMware SVGA II (not llvmpipe)

# 7. Deploy
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** VMware NVMe controller requires manually adding a device in VM settings → Hardware → Add Device (not present by default); some enterprise IT environments restrict nested virtualization — ESXi requires VT-x/EPT enabled in BIOS.

---

## QEMU / KVM / Proxmox — Lightest, default virtio-blk → /dev/vda*

**QEMU command line (most concise):**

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
3. **Disk bus VirtIO** (default is fine)
4. GPU **virtio-gpu-pci** (Virgl GPU acceleration)
5. NIC **virtio-net-pci**, enable EFI (OVMF)

```bash
# 1. Login as root, network (virtio-net auto DHCP)
lsblk    # confirm: QEMU/KVM virtio-blk → /dev/vda

# 2. One-shot installer
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh /dev/vda demo demo

# 3. Reboot, verify disk-auto.nix picked the right module (→ /dev/vda1)
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 4. Verify DMI detection (KVM host emulates QEMU → should see "QEMU")
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. Verify qemu-guest-agent service ready
systemctl status qemu-guest-agent   # active (running)

# 6. Deploy
sudo nixos-rebuild switch --flake .#demo
```

**Known limitations:** QEMU command line must specify EFI firmware (`-bios edk2-x86_64-code.fd`), otherwise demo's systemd-boot won't boot; Proxmox VE needs VM settings → BIOS → **OVMF (UEFI)**, SCSI controller → **VirtIO SCSI single**.
