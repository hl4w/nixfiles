# 硬件兼容性表

> 最后更新: 2026-12-29 | NixOS / Home Manager release-26.05

本表依据仓库中**实际存在的硬件模块**编写，不虚构支持项。标注「已验证」的条目已在 silas 的物理机或 VMware 虚拟机上跑通 Hyprland + dms + NixOS 重建；标注「理论支持」的条目在 install_cn.sh 中有对应的检测逻辑与模块声明，但未在真实硬件上实测。

## 架构

| 架构 | 状态 | 说明 |
|---|---|---|
| **x86_64-linux** | ✅ 已验证 | 唯一目标架构，所有模块均为 x86_64 编译 |
| aarch64-linux | ❌ 不支持 | 无 ARM 编译产物、无 ARM 内核参数、无 ARM 硬件测试 |

## 显卡

| 厂商 / 型号 | 状态 | 驱动 | 模块 | 备注 |
|---|---|---|---|---|
| **Intel 核显（Gen11+，Ice Lake 及更新）** | ✅ 理论支持 | `i915`（内核内置） | 无额外模块 | install_cn.sh 检测到 Intel 时不追加额外参数，沿用内核默认配置。Haswell / Broadwell / Skylake 等老核显同样使用 i915，理论可用但未实测 |
| **AMD 核显（RDNA 2+，Ryzen 5000 APU 及更新）** | ✅ 理论支持 | `amdgpu`（内核内置） | 无额外模块 | install_cn.sh 检测到 AMD 时追加 `amdgpu.si_support=1` / `amdgpu.cik_support=1`（兼容旧 GCN1/2） |
| **AMD 独显（RDNA 1/2/3/4）** | ✅ 理论支持 | `amdgpu` | 同上 | GCN 3+ 原生支持 amdgpu；GCN 1/2 需上述内核参数 |
| **NVIDIA RTX 40 系列** | ✅ 理论支持 | open-kernel-module | `modules/hardware/nvidia.nix` | `hardware.nvidia.open = true`；install_cn.sh 检测到 NVIDIA 时自动启用 |
| **NVIDIA RTX 30 系列及更老** | ⚠️ 理论支持（专有驱动） | proprietary | `modules/hardware/nvidia.nix` | `hardware.nvidia.open = false`；比 open-kernel-module 稳定，但缺少 Wayland DMA-BUF 零拷贝 |
| **VMware 虚拟显卡** | ✅ 已验证 | `vmwgfx`（Mesa svga Gallium） | `hosts/common/hardware-common.nix` | Hyprland 3D 加速可用；宿主机需勾选「Accelerate 3D graphics」 |
| **QEMU/KVM 虚拟显卡** | ✅ 理论支持 | `virtio`（Mesa virgl） | `hosts/common/hardware-common.nix` | VirtIO-GPU + VirGL 3D 加速；需 QEMU 4.2+ |
| **modesetting（通用 fallback）** | ✅ 已验证 | 内核内置 | `hosts/common/hardware-common.nix` | 无 3D 加速，仅软件渲染（llvmpipe），可启动 Hyprland 但体验较差 |
| **NVIDIA RTX 50 系列** | ❌ 暂不支持 | — | — | Blackwell 架构需 NixOS 26.11+ 的新内核（Linux 6.12+），26.05 的 6.6 内核无法识别 |

## 音频

| 类型 | 状态 | 模块 | 备注 |
|---|---|---|---|
| **板载 ALC Codec（Intel HDA / AMD ACP）** | ✅ 已验证 | `modules/hardware/sound.nix` | snd_hda_intel / snd_hda_acp3x 内核驱动 + PipeWire + rtkit |
| **USB 耳机 / 麦克风** | ✅ 理论支持 | 同上 | snd-usb-audio 内核驱动，PipeWire 自动处理热插拔 |
| **HDMI / DisplayPort 音频输出** | ✅ 理论支持 | 同上 | 随核显驱动自动启用（i915 / amdgpu hdmi-audio） |
| **蓝牙音频（A2DP / HFP）** | ✅ 理论支持 | `modules/hardware/bluetooth.nix` + sound.nix | PipeWire 原生支持蓝牙音频编解码 |
| **专业音频接口（Focusrite / MOTU 等）** | ⚠️ 理论支持 | 同上 | 多数 USB class-compliant 设备可用，但未实测 |

## 网络

| 类型 | 状态 | 模块 | 备注 |
|---|---|---|---|
| **有线网卡（Intel I219 / I211 / Realtek 8168 等）** | ✅ 已验证 | `modules/services/network.nix` | NetworkManager + systemd-resolved，内核内置驱动 |
| **WiFi（Intel AX 系列 200/201/211/212）** | ✅ 理论支持 | firmware.nix + network.nix | iwlwifi 驱动 + iwlwifi-*-ucode 固件 |
| **WiFi（Realtek RTL8852 / 8856 等）** | ⚠️ 理论支持 | 同上 | rtw89 驱动已合入内核 6.6，理论可用，但信号与功耗表现可能不佳 |
| **WiFi（MediaTek MT7921 / MT7922）** | ⚠️ 理论支持 | 同上 | mt76 驱动，26.05 内核已包含 |
| **旧款 Broadcom BCM943xx** | ❌ 不支持 | — | 需专有的 broadcom-sta 驱动，nixpkgs 已移除 |
| **有线 VPN（OpenVPN / OpenConnect / IKEv2）** | ✅ 已验证（理论） | laptop 主机 | `networking.networkmanager.plugins` 已声明 openvpn / openconnect / vpnc |

## 蓝牙

| 状态 | 模块 | 备注 |
|---|---|---|
| ✅ 理论支持 | `modules/hardware/bluetooth.nix` | `hardware.bluetooth.enable = true`（mkDefault false）；install_cn.sh 检测到 laptop 类型时自动启用 |

## 存储

| 类型 | 状态 | 备注 |
|---|---|---|
| **SATA SSD / HDD（AHCI）** | ✅ 已验证 | ahci 内核驱动，所有 NixOS 安装的基础 |
| **NVMe SSD（PCIe 3.0/4.0）** | ✅ 已验证 | nvme 内核驱动；install_cn.sh 默认将其识别为根分区 |
| **USB 存储（UASP / Bulk）** | ✅ 理论支持 | usb-storage / uas 内核驱动 |

## 虚拟机 Guest Agent

| 类型 | 状态 | 模块 | 备注 |
|---|---|---|---|
| **VMware** | ✅ 已验证 | `modules/services/virtualisation.nix` | open-vm-tools；提供分辨率自适应、剪贴板共享、拖放与时间同步 |
| **QEMU/KVM** | ✅ 理论支持 | `modules/hardware/qemu-guest-agent.nix` | qemu-guest-agent.service；宿主机需开启对应通道 |

## 固件

| 类型 | 状态 | 模块 |
|---|---|---|
| **x86_64 通用固件（Intel CPU 微码 / AMD CPU 微码）** | ✅ 已验证 | `modules/hardware/firmware.nix` |
| **WiFi 固件（iwlwifi / rtw89 / mt76）** | ✅ 理论支持 | 同上 |
| **BT 固件（Intel / MediaTek）** | ✅ 理论支持 | 同上 |

## 已知限制

1. **NVIDIA open-kernel-module 在 Hyprland + Wayland 下可能存在 DMA-BUF 零拷贝问题**，表现为视频播放花屏或硬件解码失效。如果遇到，请切换到 proprietary 驱动（`hardware.nvidia.open = false`）
2. **笔记本 hybrid 显卡（Intel + NVIDIA）**需要 NVIDIA 的 `prime` 渲染开关，当前仓库未配置。如需使用，请在主机 configuration.nix 中手动添加 `hardware.nvidia.prime.sync.enable = true;`
3. **ThinkPad / 某些高端笔记本的背光控制**需要 `acpi_video` 或 `thinkpad_acpi` 内核模块，当前仓库未配置。若键盘亮度键不生效，请在主机级 `boot.kernelModules` 中添加对应模块

## 明确不支持

- **ARM / RISC-V / PowerPC**：所有模块 x86_64-only
- **旧款 NVIDIA（GeForce 700 及更老，Kepler/Fermi/Maxwell 一代）**：nixpkgs 的 NVIDIA 驱动最低支持 Volta（GTX 10 系列）
- **Broadcom 专有 WiFi（BCM943xx 系列）**：nixpkgs 已移除 broadcom-sta
- **Steam Deck / 其他 Valve 硬件**：需要自定义 jupiter 内核和 Dock 支持，未测
- **所有需要外部闭源固件的设备（某些 4G/5G 模块、HDMI 采集卡、专业图形卡 Quadro RTX Ada 等）**
