# Demo 精简版主机测试指南

仓库预置了 **demo** 精简版主机（SDDM + Niri + Noctalia Shell；英文系统，不启用输入法、不装 CJK 字体，不含开发工具包、Docker、壁纸取色链路、系统固件、完整字体集、本地文档、启动动画与图形文件管理器，适合在虚拟机中快速体验）。磁盘布局由 `modules/hardware/disk-auto.nix` **在求值期自动探测 hypervisor**：读取 DMI 与 `/dev` 设备路径，自动选择匹配的磁盘模块。

## 可直接运行的 Hypervisor

| Hypervisor | 磁盘控制器 | 自动选择的模块 | 设备路径 | 备注 |
|------------|-----------|---------------|---------|------|
| **VMware Workstation/ESXi** | SATA (vmw_pvscsi) | `disk-sata.nix` | `/dev/sda*` | VMware 默认配置；需开启「Accelerate 3D graphics」 |
| **VMware (NVMe 模式)** | NVMe (vmware-nvme) | `disk-vmware-nvme.nix` | `/dev/nvme0n1p*` | 需在虚拟机设置中手动添加 NVMe 控制器 |
| **VirtualBox** | SATA (AHCI) | `disk-sata.nix` | `/dev/sda*` | 默认使用 SATA；已包含 Guest Additions，提供时间同步、剪贴板共享与分辨率自适应 |
| **QEMU / KVM** | virtio-blk（默认） | `disk-qemu.nix` | `/dev/vda*` | qemu-system-x86_64 默认即使用 virtio |
| **Proxmox VE** | virtio-blk | `disk-qemu.nix` | `/dev/vda*` | 与 QEMU / KVM 相同 |

## 不适用的场景

以下场景不适用 demo 直接部署——请先运行 `sudo nixos-generate-config --show-hardware-config` 生成该机器专属的 `hardware-configuration.nix`（会覆盖 disk-auto.nix 的 fileSystems）：

- **Hyper-V / Xen / bhyve**（磁盘控制器不在探测范围内）
- **真实物理机**（即使探测恰好命中设备路径，也建议用 nixos-generate-config 获取正确的 UUID 与分区表）
- **LVM / LUKS / 自定义分区表**（demo 固定为 GPT + ESP，其余空间在同一个 LVM VG 里分出 root 与 swap 两个 LV）
- **ARM / aarch64 / RISC-V**（demo 按 x86_64 编译）

---

## 安装脚本行为矩阵

demo 是仓库预置主机，`hosts/demo/configuration.nix` 中已写入 `desktop.windowManager = "niri"`、`desktop.shell = "noctalia"` 与 `password = "demo"`。它没有写 `time.timeZone`，因此 **demo 机器的时区是 UTC** —— 模块只给了 `lib.mkDefault "UTC"`，要本地时间请在自己的主机配置里补这一项。`setup-disk_cn.sh` 与 `install_cn.sh` 对预置主机有专门处理，其行为随传入参数不同而变化：

| 命令示例 | 交互提示 | 最终桌面组合 | 其他 demo 精简配置（enableInputMethod=false / docker=false 等） |
|---------|---------|-------------|---|
| `setup-disk_cn.sh ... demo demo`（无额外参数） | 仅磁盘加密密码 | 仓库预置：niri + noctalia | ✅ 保留 |
| `setup-disk_cn.sh ... demo demo -W hyprland -S dms` | 仅磁盘加密密码 | 用户指定：hyprland + dms | ✅ 保留（仅 patch desktop 字段） |
| `setup-disk_cn.sh ... demo demo -W hyprland` | 仅磁盘加密密码 | hyprland + 仓库 shell (noctalia) | ✅ 保留 |
| `setup-disk_cn.sh ... demo demo -f -W hyprland -S dms` | 完整交互（桌面 + 密码） | 用户指定：hyprland + dms | ❌ 丢失（全量重写，改用参数指定的组合，不再保留 demo 预置） |
| `install_cn.sh -y -H demo -U demo`（非交互，无桌面参数） | 无 | 仓库预置：niri + noctalia | ✅ 保留 |
| `install_cn.sh -y -H demo -U demo -W hyprland -S dms` | 无 | patch 后：hyprland + dms | ✅ 保留 |
| `install_cn.sh -H demo -U demo`（交互模式，每项直接回车） | 逐项问主机类型（只展示）/ 窗口管理器 / Shell / polkit / 语言 / 时区，默认值都是现值 | 仓库预置：niri + noctalia | ✅ 保留，且 `git diff` 为空（一项都没改） |
| `install_cn.sh -H demo -U demo`（交互模式，只改窗口管理器为 hyprland） | 同上 | 用户指定：hyprland + 仓库 shell (noctalia) | ✅ 保留（只 patch `desktop.windowManager` 一行） |
| `setup-disk_cn.sh ... alice alice -W hyprland -S dms`（新主机） | 完整交互 | 用户指定：hyprland + dms | — （新主机，无预置精简配置） |

### 核心逻辑说明

1. **setup-disk_cn.sh**：克隆仓库后检测 `hosts/$TARGET_HOSTNAME/configuration.nix` 是否存在；若存在且用户未显式传入 `-T/-W/-S`，则跳过桌面提示
2. **install_cn.sh**：更新模式（配置已存在且未加 `-f/--reconfigure`）也会逐项询问窗口管理器 / 桌面 Shell / polkit / 目标语言 / 时区，默认值取配置文件里的现值，直接回车即保留；只有用户改动过的项才通过 `patch_host_options()` 用 sed 精确写回 `configuration.nix`，整份文件不会重写。主机类型是生成期概念（没有对应 option，只能从 imports 推导），因此只展示不修改 —— 要改类型请用 `--reconfigure` 或 `-T`
3. **`-y` 的语义**：非交互，更新模式下沿用现值、不修改配置（显式传 `-W/-S/-P/-L/-Z` 时才会 patch）
4. **安全兜底**：`-f / --force` 强制覆盖 → 走完整生成路径，丢失 demo 精简配置（有意设计：force 表示确定要重写）

### 两种 Nix 写法都支持

patch 函数同时兼容 demo 的行级写法与 install_cn.sh 生成的块级写法：

```nix
# 格式 A（demo 用）
desktop.windowManager = "niri";
desktop.shell = "noctalia";

# 格式 B（install_cn.sh 生成，enableInputMethod 按 --locale 取 true/false）
desktop = {
  windowManager = "niri";
  shell = "noctalia";
  enableInputMethod = true;
  polkitAgent = "kde";
};
```

---

## VirtualBox — Windows/macOS/Linux 都能跑，最快体验路径

在宿主机创建虚拟机（VirtualBox 7.x）：

1. 新建虚拟机 → 类型 `Linux`，版本 `Other Linux (64-bit)`，内存 ≥ 4G，CPU ≥ 2 核
2. **磁盘控制器保持默认的 SATA (AHCI)** —— 不要手动切换到 virtio-scsi 或 NVMe
3. 创建 VDI 磁盘 ≥ 20G（动态分配即可）
4. 系统 → 固件类型选 **EFI**（demo 使用 systemd-boot EFI loader，BIOS 无法启动）
5. 显示 → 显卡控制器选 **VMSVGA**，显存 64M 以上，勾 **启用 3D 加速**（Hyprland 需要）
6. 存储 → 给 SATA 控制器挂上 NixOS ISO，启动安装

```bash
# 1. 登录 root，联网（VirtualBox NAT 网卡自动 DHCP）
lsblk    # 确认: VirtualBox SATA → /dev/sda

# 2. 一键装机（分区 + 挂载 + 生成主机配置；系统此时还没写入磁盘）
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk_cn.sh -o setup-disk_cn.sh
sudo bash setup-disk_cn.sh /dev/sda demo demo

# 3. 安装系统（setup-disk_cn.sh 不代劳这一步，漏了它重启后没有任何系统）
cd /mnt/etc/nixos && sudo nixos-install --flake .#demo

# 4. 重启，登录后在 /etc/nixos 里验证 disk-auto.nix 选对了模块（→ /dev/sda1）
reboot
cd /etc/nixos
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 5. 验证 DMI 探测（应该看到 "VirtualBox" 或 "Oracle"）
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 6. 验证 Guest Additions 内核模块已加载
lsmod | grep vbox        # vboxvideo / vboxguest / vboxsf

# 7. 以后改了配置再部署
sudo nixos-rebuild switch --flake .#demo
```

**已知限制：** 双向剪贴板需在 VirtualBox 菜单 → 输入中手动启用「共享剪贴板」；VMSVGA 的 GPU 加速弱于 VMware vmwgfx。

---

## VMware Workstation / ESXi — 默认 SATA，性能最佳，Hyprland GPU 加速完整

在宿主机创建虚拟机（VMware Workstation 17.x）：

1. 新建虚拟机 → 典型配置 → 安装程序光盘映像文件选 NixOS ISO
2. 虚拟机硬件兼容性保持默认（Workstation 17.x），类型选 **UEFI**（demo 不使用 BIOS）
3. 处理器 ≥ 2 核，内存 ≥ 4G，**勾选「虚拟化 Intel VT-x/EPT 或 AMD-V/RVI」**
4. 网络适配器选 **NAT**，磁盘保持默认的 **SCSI (vmw_pvscsi)** → /dev/sda
5. **显示 → 勾选「加速 3D 图形」**（Hyprland 必需，否则全部退化为 llvmpipe 软件渲染）
6. 磁盘 ≥ 20G

```bash
# 1. 登录 root，联网（VMware NAT 网卡自动 DHCP）
lsblk    # 确认: VMware 默认 SCSI → /dev/sda
#        如果手动切了 NVMe 控制器 → /dev/nvme0n1（disk-auto 会自动识别）

# 2. 一键装机（分区 + 挂载 + 生成主机配置；系统此时还没写入磁盘）
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk_cn.sh -o setup-disk_cn.sh
sudo bash setup-disk_cn.sh /dev/sda demo demo      # 或 /dev/nvme0n1

# 3. 安装系统（漏了这步重启后什么都不会发生）
cd /mnt/etc/nixos && sudo nixos-install --flake .#demo

# 4. 重启，登录后在 /etc/nixos 里验证 disk-auto.nix 选对了模块
reboot
cd /etc/nixos
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device
# VMware SATA  → /dev/sda1  (disk-sata.nix)
# VMware NVMe  → /dev/nvme0n1p1  (disk-vmware-nvme.nix)

# 5. 验证 DMI 探测（应该看到 "VMware" 或 "VMware, Inc."）
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 6. 验证 open-vm-tools 服务已就绪
systemctl status vmtoolsd          # active (running)

# 7. 验证 vmwgfx GPU 驱动
lspci | grep -i vga                 # VMware SVGA II
# Hyprland 启动后: hyprctl info | grep renderer  # VMware SVGA II（不是 llvmpipe）

# 8. 以后改了配置再部署
sudo nixos-rebuild switch --flake .#demo
```

**已知限制：** VMware NVMe 控制器需在虚拟机设置 → 硬件 → 添加设备中手动添加（默认不存在）；部分企业 IT 环境限制 VT-x 嵌套虚拟化，ESXi 需在 BIOS 中开启 VT-x/EPT。

---

## QEMU / KVM / Proxmox — 默认 virtio-blk → /dev/vda*，最轻量

**QEMU 命令行示例（最简形式）：**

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
3. **磁盘总线选 VirtIO**（默认即为 VirtIO）
4. 显卡选 **virtio-gpu-pci**（Virgl GPU 加速）
5. 网卡选 **virtio-net-pci**，启用 EFI（OVMF）

```bash
# 1. 登录 root，联网（virtio-net 自动 DHCP）
lsblk    # 确认: QEMU/KVM virtio-blk → /dev/vda

# 2. 一键装机（分区 + 挂载 + 生成主机配置；系统此时还没写入磁盘）
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk_cn.sh -o setup-disk_cn.sh
sudo bash setup-disk_cn.sh /dev/vda demo demo

# 3. 安装系统（漏了这步重启后什么都不会发生）
cd /mnt/etc/nixos && sudo nixos-install --flake .#demo

# 4. 重启，登录后在 /etc/nixos 里验证 disk-auto.nix 选对了模块（→ /dev/vda1）
reboot
cd /etc/nixos
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 5. 验证 DMI 探测（KVM 宿主机模拟 QEMU → 应该看到 "QEMU"）
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 6. 验证 qemu-guest-agent 服务已就绪
systemctl status qemu-guest-agent   # active (running)

# 7. 以后改了配置再部署
sudo nixos-rebuild switch --flake .#demo
```

**已知限制：** QEMU 命令行需自行指定 EFI 固件（`-bios edk2-x86_64-code.fd`），否则 demo 的 systemd-boot 无法启动；Proxmox VE 需在虚拟机设置 → BIOS 中选择 **OVMF (UEFI)**，SCSI 控制器选择 **VirtIO SCSI single**。
