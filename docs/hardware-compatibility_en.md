# Hardware Compatibility Table

> Last updated: 2026-12-01 | NixOS 26.05 / Home Manager release-26.05

This table is derived **exclusively from hardware modules that actually exist in this repository**; unsupported items are not fabricated. Entries marked "Verified" have booted Hyprland + dms + rebuilt via NixOS on silas's physical machine or VMware VM. Entries marked "Theoretical" have matching detection logic in install.sh and module declarations but have not been tested on real hardware.

## Architectures

| Architecture | Status | Notes |
|---|---|---|
| **x86_64-linux** | ✅ Verified | The sole target; all modules compile for x86_64 |
| aarch64-linux | ❌ Not supported | No ARM builds, no ARM kernel parameters, no ARM hardware tests |

## GPUs

| Vendor / Model | Status | Driver | Module | Notes |
|---|---|---|---|---|
| **Intel integrated (Gen11+, Ice Lake and newer)** | ✅ Theoretical | `i915` (built-in) | None | install.sh detects Intel and adds no extra parameters; uses kernel defaults. Older Haswell/Broadwell/Skylake IGPs also use i915 — theoretically functional but untested |
| **AMD integrated (RDNA 2+, Ryzen 5000 APU and newer)** | ✅ Theoretical | `amdgpu` (built-in) | None | install.sh detects AMD and appends `amdgpu.si_support=1` / `amdgpu.cik_support=1` (for legacy GCN1/2 compatibility) |
| **AMD discrete (RDNA 1/2/3/4)** | ✅ Theoretical | `amdgpu` | Same as above | GCN 3+ uses native amdgpu; GCN 1/2 need the kernel parameters above |
| **NVIDIA RTX 40 series** | ✅ Theoretical | open-kernel-module | `modules/hardware/nvidia.nix` | `hardware.nvidia.open = true`; install.sh auto-enables when NVIDIA detected |
| **NVIDIA RTX 30 series and older** | ⚠️ Theoretical (proprietary driver) | proprietary | `modules/hardware/nvidia.nix` | `hardware.nvidia.open = false`; more stable than open-kernel-module but lacks Wayland DMA-BUF zero-copy |
| **VMware virtual GPU** | ✅ Verified | `vmwgfx` (Mesa svga Gallium) | `hosts/common/hardware-common.nix` | Hyprland 3D acceleration works; host must have "Accelerate 3D graphics" enabled |
| **QEMU/KVM virtual GPU** | ✅ Theoretical | `virtio` (Mesa virgl) | `hosts/common/hardware-common.nix` | VirtIO-GPU + VirGL 3D acceleration; requires QEMU 4.2+ |
| **modesetting (generic fallback)** | ✅ Verified | Kernel built-in | `hosts/common/hardware-common.nix` | No 3D acceleration, pure software rendering (llvmpipe); Hyprland boots but performance is poor |
| **NVIDIA RTX 50 series** | ❌ Not yet supported | — | — | Blackwell architecture needs NixOS 26.11+ (Linux 6.12+); 26.05's 6.6 kernel cannot recognize it |

## Audio

| Type | Status | Module | Notes |
|---|---|---|---|
| **On-board ALC Codecs (Intel HDA / AMD ACP)** | ✅ Verified | `modules/hardware/sound.nix` | snd_hda_intel / snd_hda_acp3x kernel drivers + PipeWire + rtkit |
| **USB headsets / microphones** | ✅ Theoretical | Same as above | snd-usb-audio kernel driver; PipeWire handles hot-plug automatically |
| **HDMI / DisplayPort audio output** | ✅ Theoretical | Same as above | Enabled with GPU drivers (i915 / amdgpu hdmi-audio) |
| **Bluetooth audio (A2DP / HFP)** | ✅ Theoretical | `modules/hardware/bluetooth.nix` + sound.nix | PipeWire has native Bluetooth codec support |
| **Professional audio interfaces (Focusrite / MOTU etc.)** | ⚠️ Theoretical | Same as above | Most USB class-compliant devices should work, but untested |

## Network

| Type | Status | Module | Notes |
|---|---|---|---|
| **Wired NICs (Intel I219 / I211 / Realtek 8168, etc.)** | ✅ Verified | `modules/services/network.nix` | NetworkManager + systemd-resolved, kernel built-in drivers |
| **WiFi (Intel AX 200/201/211/212)** | ✅ Theoretical | firmware.nix + network.nix | iwlwifi driver + iwlwifi-*-ucode firmware |
| **WiFi (Realtek RTL8852 / 8856, etc.)** | ⚠️ Theoretical | Same as above | rtw89 driver merged in 6.6, should work but signal/power-save quality may vary |
| **WiFi (MediaTek MT7921 / MT7922)** | ⚠️ Theoretical | Same as above | mt76 driver, included in 26.05 kernel |
| **Legacy Broadcom BCM943xx** | ❌ Not supported | — | Needs proprietary broadcom-sta driver, removed from nixpkgs 26.05 |
| **Wired VPN (OpenVPN / OpenConnect / IKEv2)** | ✅ Verified (theoretical) | laptop host | `networking.networkmanager.plugins` declares openvpn / openconnect / vpnc |

## Bluetooth

| Status | Module | Notes |
|---|---|---|
| ✅ Theoretical | `modules/hardware/bluetooth.nix` | `hardware.bluetooth.enable = true` (mkDefault false); install.sh auto-enables on laptop type |

## Storage

| Type | Status | Notes |
|---|---|---|
| **SATA SSD / HDD (AHCI)** | ✅ Verified | ahci kernel driver, the baseline for all NixOS installs |
| **NVMe SSD (PCIe 3.0/4.0)** | ✅ Verified | nvme kernel driver; install.sh auto-detects as root partition |
| **USB storage (UASP / Bulk)** | ✅ Theoretical | usb-storage / uas kernel drivers |

## VM Guest Agents

| Type | Status | Module | Notes |
|---|---|---|---|
| **VMware** | ✅ Verified | `modules/services/virtualisation.nix` | open-vm-tools; resolution auto-fit, clipboard share, drag-and-drop, time sync |
| **QEMU/KVM** | ✅ Theoretical | `modules/hardware/qemu-guest-agent.nix` | qemu-guest-agent.service; host must enable guest agent channel |

## Firmware

| Type | Status | Module |
|---|---|---|
| **x86_64 common firmware (Intel CPU microcode / AMD CPU microcode)** | ✅ Verified | `modules/hardware/firmware.nix` |
| **WiFi firmware (iwlwifi / rtw89 / mt76)** | ✅ Theoretical | Same as above |
| **BT firmware (Intel / MediaTek)** | ✅ Theoretical | Same as above |

## Known Limitations

1. **NVIDIA open-kernel-module may have DMA-BUF zero-copy issues under Hyprland + Wayland**, manifesting as video playback tearing or hardware decoding not working. If this happens, switch to proprietary driver (`hardware.nvidia.open = false`)
2. **Laptop hybrid graphics (Intel + NVIDIA)** needs NVIDIA `prime` render offload, not currently configured. Add `hardware.nvidia.prime.sync.enable = true;` manually in the host's configuration.nix if needed
3. **Backlight control on ThinkPad / some high-end laptops** needs `acpi_video` or `thinkpad_acpi` kernel modules, not currently configured. If keyboard brightness keys don't work, add them to `boot.kernelModules` at the host level

## Explicitly Unsupported

- **ARM / RISC-V / PowerPC**: all modules are x86_64-only
- **Legacy NVIDIA (GeForce 700 and older, Kepler/Fermi/Maxwell gen1)**: nixpkgs 26.05 NVIDIA driver minimum support is Volta (GTX 10 series)
- **Broadcom proprietary WiFi (BCM943xx series)**: nixpkgs has removed broadcom-sta
- **Steam Deck / other Valve hardware**: needs custom jupiter kernel and Dock support, untested
- **Any device requiring external closed-source firmware (certain 4G/5G modems, HDMI capture cards, Quadro RTX Ada professional GPUs, etc.)**
