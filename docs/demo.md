# Demo 精简版主机测试指南

仓库预置了 **demo** 精简版主机（Hyprland + SDDM，砍掉输入法/Docker 约 400MB，适合 VM 快速体验）。磁盘布局由 `modules/hardware/disk-auto.nix` **在求值期自动探测 hypervisor**：读 DMI + `/dev` 设备路径，自动选对的磁盘模块。

## 可直接运行的 Hypervisor

| Hypervisor | 磁盘控制器 | 自动选择的模块 | 设备路径 | 备注 |
|------------|-----------|---------------|---------|------|
| **VMware Workstation/ESXi** | SATA (vmw_pvscsi) | `disk-sata.nix` | `/dev/sda*` | VMware 默认；需开启 "Accelerate 3D graphics" |
| **VMware (NVMe 模式)** | NVMe (vmware-nvme) | `disk-vmware-nvme.nix` | `/dev/nvme0n1p*` | 需在 VM 设置里手动添加 NVMe 控制器 |
| **VirtualBox** | SATA (AHCI) | `disk-sata.nix` | `/dev/sda*` | 默认 SATA；已包含 Guest Additions，提供时间同步、剪贴板共享、分辨率自适应 |
| **QEMU / KVM** | virtio-blk（默认） | `disk-qemu.nix` | `/dev/vda*` | qemu-system-x86_64 默认就是 virtio |
| **Proxmox VE** | virtio-blk | `disk-qemu.nix` | `/dev/vda*` | 同 QEMU/KVM |

## 不适用的场景

以下场景请不要直接用 demo 部署 —— 跑 `sudo nixos-generate-config --show-hardware-config` 生成那台机器专属的 `hardware-configuration.nix`（会覆盖 disk-auto.nix 的 fileSystems）：

- **Hyper-V / Xen / bhyve**（磁盘控制器不在探测范围内）
- **真实物理机**（即使探测碰巧猜对了设备路径，也建议用 nixos-generate-config 拿正确 UUID 和分区表）
- **LVM / LUKS / 自定义分区表**（demo 固定 GPT + EFI + root + swap 三分区）
- **ARM / aarch64 / RISC-V**（demo 按 x86_64 编译）

---

## VirtualBox — Windows/macOS/Linux 都能跑，最快体验路径

宿主机创建 VM（VirtualBox 7.x）：

1. 新建虚拟机 → 类型 `Linux`，版本 `Other Linux (64-bit)`，内存 ≥ 4G，CPU ≥ 2 核
2. **磁盘控制器保持默认 SATA (AHCI)** —— 不要手动切换到 virtio-scsi 或 NVMe
3. 创建 VDI 磁盘 ≥ 20G（动态分配即可）
4. 系统 → 固件类型选 **EFI**（demo 用 systemd-boot EFI loader，BIOS 不行）
5. 显示 → 显卡控制器选 **VMSVGA**，显存 64M 以上，勾 **启用 3D 加速**（Hyprland 需要）
6. 存储 → 给 SATA 控制器挂上 NixOS ISO，启动安装

```bash
# 1. 登录 root，联网（VirtualBox NAT 网卡自动 DHCP）
lsblk    # 确认: VirtualBox SATA → /dev/sda

# 2. 一键装机
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh -c /dev/sda demo demo

# 3. 重启后验证 disk-auto.nix 选对了模块（→ /dev/sda1）
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 4. 验证 DMI 探测（应该看到 "VirtualBox" 或 "Oracle"）
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. 验证 Guest Additions 内核模块已加载
lsmod | grep vbox        # vboxvideo / vboxguest / vboxsf

# 6. 部署
sudo nixos-rebuild switch --flake .#demo
```

**已知限制：** 双向剪贴板需在 VirtualBox 菜单 → 输入 → 手动启用"共享剪贴板"；VMSVGA GPU 加速弱于 VMware vmwgfx。

---

## VMware Workstation / ESXi — 默认 SATA，性能最佳，Hyprland GPU 加速完整

宿主机创建 VM（VMware Workstation 17.x）：

1. 新建虚拟机 → 典型配置 → 安装程序光盘映像文件选 NixOS ISO
2. 虚拟机硬件兼容性保持默认（Workstation 17.x），类型选 **UEFI**（demo 不用 BIOS）
3. 处理器 ≥ 2 核，内存 ≥ 4G，**勾选 "虚拟化 Intel VT-x/EPT 或 AMD-V/RVI"**
4. 网络适配器选 **NAT**，磁盘保持默认 **SCSI (vmw_pvscsi)** → /dev/sda
5. **显示 → 勾选 "加速 3D 图形"**（Hyprland 必需，否则 GPU 全部 llvmpipe 软渲染）
6. 磁盘 ≥ 20G

```bash
# 1. 登录 root，联网（VMware NAT 网卡自动 DHCP）
lsblk    # 确认: VMware 默认 SCSI → /dev/sda
#        如果手动切了 NVMe 控制器 → /dev/nvme0n1（disk-auto 会自动识别）

# 2. 一键装机
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh -c /dev/sda demo demo      # 或 /dev/nvme0n1

# 3. 重启后验证 disk-auto.nix 选对了模块
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device
# VMware SATA  → /dev/sda1  (disk-sata.nix)
# VMware NVMe  → /dev/nvme0n1p1  (disk-vmware-nvme.nix)

# 4. 验证 DMI 探测（应该看到 "VMware" 或 "VMware, Inc."）
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. 验证 open-vm-tools 服务已就绪
systemctl status vmtoolsd          # active (running)

# 6. 验证 vmwgfx GPU 驱动
lspci | grep -i vga                 # VMware SVGA II
# Hyprland 启动后: hyprctl info | grep renderer  # VMware SVGA II（不是 llvmpipe）

# 7. 部署
sudo nixos-rebuild switch --flake .#demo
```

**已知限制：** VMware NVMe 控制器需在 VM 设置 → 硬件 → 添加设备里手动加（默认没有）；部分企业 IT 环境限制 VT-x 嵌套虚拟化，ESXi 需在 BIOS 里开启 VT-x/EPT。

---

## QEMU / KVM / Proxmox — 默认 virtio-blk → /dev/vda*，最轻量

**QEMU 命令行示例（最简洁）：**

```bash
qemu-system-x86_64 \
  -enable-kvm -m 4G -smp 2 \
  -bios /usr/share/qemu/edk2-x86_64-code.fd \
  -drive if=virtio,file=nixos.qcow2,format=qcow2 \
  -netdev user,id=net0 -device virtio-net,netdev=net0 \
  -cdrom nixos-minimal-26.05.iso -boot d
```

**libvirt/virt-manager：**

1. 新建虚拟机 → 本地安装介质 → NixOS ISO
2. 内存 ≥ 4G，CPU ≥ 2
3. **磁盘总线选 VirtIO**（默认就是）
4. 显卡选 **virtio-gpu-pci**（Virgl GPU 加速）
5. 网卡选 **virtio-net-pci**，启用 EFI（OVMF）

```bash
# 1. 登录 root，联网（virtio-net 自动 DHCP）
lsblk    # 确认: QEMU/KVM virtio-blk → /dev/vda

# 2. 一键装机
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh -c /dev/vda demo demo

# 3. 重启后验证 disk-auto.nix 选对了模块（→ /dev/vda1）
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 4. 验证 DMI 探测（KVM 宿主机模拟 QEMU → 应该看到 "QEMU"）
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. 验证 qemu-guest-agent 服务已就绪
systemctl status qemu-guest-agent   # active (running)

# 6. 部署
sudo nixos-rebuild switch --flake .#demo
```

**已知限制：** QEMU 命令行需自己指定 EFI 固件（`-bios edk2-x86_64-code.fd`），否则 demo 的 systemd-boot 无法启动；Proxmox VE 需在 VM 设置 → BIOS 选 **OVMF (UEFI)**，SCSI 控制器选 **VirtIO SCSI single**。
