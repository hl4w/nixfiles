# Hardware Compatibility Table

> Last updated: 2026-12-01 | NixOS / Home Manager release-26.05

This table is compiled **only from hardware modules that actually exist in the repository**; no support claims are invented. Entries marked "Verified" have run Hyprland + dms and a NixOS rebuild on silas's physical machine or a VMware VM. Entries marked "Theoretical" have matching detection logic and module declarations in install.sh, but have not been tested on real hardware.

## Architectures

| Architecture | Status | Notes |
|---|---|---|
| **x86_64-linux** | ✅ Verified | The sole target; all modules compile for x86_64 |
| aarch64-linux | ❌ Not supported | No ARM builds, no ARM kernel parameters, no ARM hardware tests |

## GPUs

| Vendor / Model | Status | Driver | Module | Notes |
|---|---|---|---|---|
| **Intel integrated (Gen11+, Ice Lake and newer)** | ✅ Theoretical | `i915` (built-in) | None | install.sh adds no extra parameters when Intel is detected and relies on kernel defaults. Older Haswell / Broadwell / Skylake IGPs also use i915 and should work, but are untested |
| **AMD integrated (RDNA 2+, Ryzen 5000 APU and newer)** | ✅ Theoretical | `amdgpu` (built-in) | None | install.sh appends `amdgpu.si_support=1` / `amdgpu.cik_support=1` when AMD is detected (for legacy GCN1/2 compatibility) |
| **AMD discrete (RDNA 1/2/3/4)** | ✅ Theoretical | `amdgpu` | Same as above | GCN 3+ uses native amdgpu; GCN 1/2 need the kernel parameters above |
| **NVIDIA RTX 40 series** | ✅ Theoretical | open-kernel-module | `modules/hardware/nvidia.nix` | `hardware.nvidia.open = true`; install.sh auto-enables when NVIDIA detected |
| **NVIDIA RTX 30 series and older** | ⚠️ Theoretical (proprietary driver) | proprietary | `modules/hardware/nvidia.nix` | `hardware.nvidia.open = false`; more stable than open-kernel-module but lacks Wayland DMA-BUF zero-copy |
| **VMware virtual GPU** | ✅ Verified | `vmwgfx` (Mesa svga Gallium) | `hosts/common/hardware-common.nix` | Hyprland 3D acceleration works; host must have "Accelerate 3D graphics" enabled |
| **QEMU/KVM virtual GPU** | ✅ Theoretical | `virtio` (Mesa virgl) | `hosts/common/hardware-common.nix` | VirtIO-GPU + VirGL 3D acceleration; requires QEMU 4.2+ |
| **modesetting (generic fallback)** | ✅ Verified | Kernel built-in | `hosts/common/hardware-common.nix` | No 3D acceleration, software rendering only (llvmpipe); Hyprland starts but the experience is poor |
| **NVIDIA RTX 50 series** | ❌ Not yet supported | — | — | The Blackwell architecture needs a newer kernel from NixOS 26.11+ (Linux 6.12+); the 6.6 kernel in 26.05 cannot recognize it |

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
| **WiFi (Realtek RTL8852 / 8856, etc.)** | ⚠️ Theoretical | Same as above | The rtw89 driver is merged in kernel 6.6 and should work, but signal and power-save behavior may be poor |
| **WiFi (MediaTek MT7921 / MT7922)** | ⚠️ Theoretical | Same as above | mt76 driver, included in the 26.05 kernel |
| **Legacy Broadcom BCM943xx** | ❌ Not supported | — | Requires the proprietary broadcom-sta driver, which has been removed from nixpkgs |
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

1. **NVIDIA open-kernel-module may have DMA-BUF zero-copy issues under Hyprland + Wayland**, showing up as corrupted video playback or hardware decoding not working. If this happens, switch to the proprietary driver (`hardware.nvidia.open = false`)
2. **Laptop hybrid graphics (Intel + NVIDIA)** need NVIDIA's `prime` render switch, which is not configured in this repository. If required, add `hardware.nvidia.prime.sync.enable = true;` manually to the host's configuration.nix
3. **Backlight control on ThinkPads and some high-end laptops** needs the `acpi_video` or `thinkpad_acpi` kernel module, which is not configured in this repository. If the keyboard brightness keys do nothing, add the module to `boot.kernelModules` at the host level

## Explicitly Unsupported

- **ARM / RISC-V / PowerPC**: all modules are x86_64-only
- **Legacy NVIDIA (GeForce 700 and older, Kepler/Fermi/Maxwell gen1)**: nixpkgs NVIDIA driver minimum support is Volta (GTX 10 series)
- **Broadcom proprietary WiFi (BCM943xx series)**: nixpkgs has removed broadcom-sta
- **Steam Deck / other Valve hardware**: needs custom jupiter kernel and Dock support, untested
- **Any device requiring external closed-source firmware (certain 4G/5G modems, HDMI capture cards, Quadro RTX Ada professional GPUs, etc.)**
