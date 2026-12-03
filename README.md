# HL4W（Hack Linux for Workflow） - Nixfiles for NixOS

**Version: v0.1.0**

一套基于 NixOS 26.05 的现代化配置仓库，内置深度优化的 Hyprland & Niri 桌面套件，原生兼容 DMS Shell 与 Noctalia Shell 桌面组件。使用 Nix Flakes + Home Manager 统一管理多台设备的系统与用户环境。仓库通过 `builtins.readDir` 自动发现 `hosts/` 下所有子目录，新建 `hosts/<host>/configuration.nix` 即自动出现在 `nixosConfigurations`，无需编辑 flake.nix。

## 特性

### 桌面与外观

- **Hyprland** / **Niri**: Wayland 窗口管理器（Hyprland 0.55 起使用 Lua 配置格式）[(详细说明)](docs/architecture.md) [(快捷键)](docs/shortcuts.md)
- **桌面 Shell 可选**: 原生兼容 DMS Shell 与 Noctalia Shell，配合 KDE / Hyprland polkit 代理自由组合 [(架构文档)](docs/architecture.md)
- **主题统一**: GTK / Qt / Hyprland / Niri / Shell / SDDM / Fcitx5 统一为 Catppuccin 配色 [(架构文档)](docs/architecture.md)
- **壁纸自动取色**: 使用 pywal 从壁纸提取颜色，监听服务在壁纸变化时自动跟随 [(架构文档)](docs/architecture.md)
- **日夜主题切换**: 根据时间自动切换深浅风格 [(架构文档)](docs/architecture.md)

### 安装与系统

- **一键装机**: `setup-disk.sh` 完成 GPT 分区、LUKS2 + LVM 加密、格式化、挂载与配置部署；`install.sh` 完成主机初始化 [(脚本说明)](#脚本说明)
- **GPU 自动检测**: 安装时自动识别 NVIDIA / AMD / Intel 显卡，智能配置驱动与内核参数 [(架构文档)](docs/architecture.md)
- **模块化架构**: 清晰的目录结构与严格的系统层 / 用户层边界，易于扩展与维护 [(架构文档)](docs/architecture.md)
- **多主机支持**: 桌面、笔记本、服务器统一管理，按主机类型自动装配模块 [(架构文档)](docs/architecture.md)
- **主机自动发现**: flake.nix 通过 `builtins.readDir` 扫描 `hosts/` 子目录，新建 `hosts/<host>/configuration.nix` 自动进入 `nixosConfigurations`，无需编辑 flake.nix
- **NixOS 26.05 兼容**: 使用 `kdePackages` 保证 KDE 包版本一致，以 `hardware.graphics`（NixOS 24.11+）替代 `hardware.opengl`
- **Lix 高性能 Nix**: 使用 Lix 替代原生 Nix，求值与拉取性能更优
- **优化启动配置**: systemd-boot + Plymouth 静默启动，减少启动日志输出
- **模块化音频配置**: 统一音频模块（rtkit + PipeWire + PulseAudio 兼容层）
- **中国镜像加速**: 默认配置中科大、清华、北外镜像，加速二进制包下载
- **flake.lock 已入库**: 仓库根目录的 flake.lock 锁定 v0.1.0 固定版本，新 clone 用户无需刷新

### 中文与办公

- **中文输入法**: Fcitx5 + WowType（整句拼音、容错纠错、中英混打），附带 Catppuccin 主题 [(架构文档)](docs/architecture.md)
- **中文字体**: Noto CJK、思源、文泉驿等字体完整支持 [(架构文档)](docs/architecture.md)
- **拼写检查**: 系统级安装 nuspell 引擎，支持英文拼写检查
- **WPS Office CN**: 中国版办公套件，中文支持更好
- **Nextcloud 客户端**: 云端文件同步支持 [(架构文档)](docs/architecture.md)

### 终端与开发

- **默认终端 foot**: 轻量级高性能终端，同时提供 kitty、alacritty 备选 [(架构文档)](docs/architecture.md)
- **现代化 CLI 工具集**: eza、bat、fd、ripgrep、fzf、yazi（终端文件管理器）、zoxide（智能导航）、fastfetch、btop、dust、duf、tokei、hyperfine、procs 替代传统工具
- **多语言开发支持**: Go、Python、Rust、C/C++ 完整开发环境，含 LSP 支持 [(架构文档)](docs/architecture.md)
- **鼠标侧键支持**: 在 Nemo、Firefox 等应用中用侧键后退 / 前进 [(架构文档)](docs/architecture.md)
- **壁纸仓库**: 完整壁纸集合见 `https://github.com/hl4w/wallpaper.git`

## 环境要求

| 项目 | 要求 |
|------|------|
| 系统 | 全新安装推荐使用 NixOS 26.05 安装介质（ISO） |
| Nix | 已启用 flakes（`experimental-features = nix-command flakes`） |
| 权限 | `setup-disk.sh` 需 root；`install.sh` 需能执行 `sudo nixos-generate-config` |
| 磁盘 | 目标磁盘数据会被**完全清空**，请提前备份 |

## 快速体验（无需 install.sh）

仓库预置了 **demo** 主机（Hyprland + SDDM + Fcitx5 + WowType），磁盘布局由 `modules/hardware/disk-auto.nix` **在求值期自动探测 hypervisor**：读 DMI + `/dev` 设备路径，自动选对的 `/dev/vda*`（QEMU/KVM）或 `/dev/sda*` / `/dev/nvme0n1p*`（VMware）。

### Demo 主机可直接运行的场景

| Hypervisor | 磁盘控制器 | 自动选择的模块 | 设备路径 | 备注 |
|------------|-----------|---------------|---------|------|
| **VMware Workstation/ESXi** | SATA (vmw_pvscsi) | `disk-sata.nix` | `/dev/sda*` | VMware 默认；需开启 "Accelerate 3D graphics" |
| **VMware (NVMe 模式)** | NVMe (vmware-nvme) | `disk-vmware-nvme.nix` | `/dev/nvme0n1p*` | 需在 VM 设置里手动添加 NVMe 控制器 |
| **VirtualBox** | SATA (AHCI) | `disk-sata.nix` | `/dev/sda*` | 默认 SATA；已包含 Guest Additions (`virtualisation.virtualbox.guest.enable`)，提供时间同步、剪贴板共享、分辨率自适应 |
| **QEMU / KVM** | virtio-blk（默认） | `disk-qemu.nix` | `/dev/vda*` | qemu-system-x86_64 默认就是 virtio |
| **Proxmox VE** | virtio-blk | `disk-qemu.nix` | `/dev/vda*` | 同 QEMU/KVM |

### Demo 主机不适用的场景

以下场景请不要直接用 demo 部署——跑 `sudo nixos-generate-config --show-hardware-config` 生成那台机器专属的 `hardware-configuration.nix`（会覆盖 disk-auto.nix 的 fileSystems）：

- **Hyper-V / Xen / bhyve**（磁盘控制器不在探测范围内）
- **真实物理机**（即使探测碰巧猜对了设备路径，也建议用 nixos-generate-config 拿正确 UUID 和分区表）
- **LVM / LUKS / 自定义分区表**（demo 固定 GPT + EFI 1G + root / swap 三分区）
- **ARM / aarch64 / RISC-V**（demo 按 x86_64 编译）

### Demo 测试步骤（点击展开）

<details>
<summary><strong>🟦 VirtualBox</strong> — Windows/macOS/Linux 都能跑，最快体验路径</summary>

宿主机创建 VM（VirtualBox 7.x）：

1. 新建虚拟机 → 类型 `Linux`，版本 `Other Linux (64-bit)`，内存 ≥ 4G，CPU ≥ 2 核
2. **磁盘控制器保持默认 SATA (AHCI)** —— 不要手动切换到 virtio-scsi 或 NVMe（demo 未覆盖）
3. 创建 VDI 磁盘 ≥ 20G（动态分配即可）
4. 系统 → 固件类型选 **EFI**（demo 用 systemd-boot EFI loader，BIOS 不行）
5. 显示 → 显卡控制器选 **VMSVGA**，显存 64M 以上，勾 **启用 3D 加速**（Hyprland 需要）
6. 存储 → 给 SATA 控制器挂上 NixOS ISO，启动安装

```bash
# 1. 登录 root，联网（VirtualBox NAT 网卡自动 DHCP）
lsblk    # 确认: VirtualBox SATA → /dev/sda

# 2. 一键装机（-c = 跳过加密，测试用）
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

</details>

<details>
<summary><strong>🟧 VMware Workstation / ESXi</strong> — 默认 SATA，性能最佳，Hyprland GPU 加速完整</summary>

宿主机创建 VM（VMware Workstation 17.x）：

1. 新建虚拟机 → 典型配置 → 安装程序光盘映像文件选 NixOS ISO
2. 虚拟机硬件兼容性保持默认（Workstation 17.x），类型选 **UEFI**（demo 不用 BIOS）
3. 处理器 ≥ 2 核，内存 ≥ 4G，**勾选 "虚拟化 Intel VT-x/EPT 或 AMD-V/RVI"**
4. 网络适配器选 **NAT**（最省事），磁盘保持默认 **SCSI (vmw_pvscsi)** → /dev/sda
5. **显示 → 勾选 "加速 3D 图形"**（Hyprland 必需，否则 GPU 全部 llvmpipe 软渲染）
6. 磁盘 ≥ 20G（拆分成多个文件即可）

```bash
# 1. 登录 root，联网（VMware NAT 网卡自动 DHCP）
lsblk    # 确认: VMware 默认 SCSI → /dev/sda
#        如果手动切了 NVMe 控制器 → /dev/nvme0n1（disk-auto 会自动识别）

# 2. 一键装机（-c = 跳过加密，测试用）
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

# 6. 验证 vmwgfx GPU 驱动（Hyprland 用 VMware 原生加速）
lspci | grep -i vga                 # VMware SVGA II
# Hyprland 启动后可验证:
# hyprctl info | grep renderer      # 应该是 VMware SVGA II，不是 llvmpipe

# 7. 部署
sudo nixos-rebuild switch --flake .#demo
```

**已知限制：** VMware NVMe 控制器需在 VM 设置 → 硬件 → 添加设备里手动加（默认没有）；部分企业 IT 环境限制 VT-x 嵌套虚拟化，VMware ESXi 需在 BIOS 里开启 VT-x/EPT。

</details>

<details>
<summary><strong>🐧 QEMU / KVM / Proxmox</strong> — 默认 virtio-blk → /dev/vda*，最轻量</summary>

宿主机创建 VM（qemu-system-x86_64 / libvirt / Proxmox）：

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
2. 配置 内存 ≥ 4G，CPU ≥ 2
3. **磁盘总线选 VirtIO**（默认就是，demo 依赖这个探测 virtio-blk → /dev/vda*）
4. 显卡选 **virtio-gpu-pci**（Hyprland 在 QEMU/KVM 下走 Virgl GPU 加速）
5. 网卡选 **virtio-net-pci**，启用 EFI（OVMF）

```bash
# 1. 登录 root，联网（virtio-net 自动 DHCP）
lsblk    # 确认: QEMU/KVM virtio-blk → /dev/vda

# 2. 一键装机（-c = 跳过加密，测试用）
curl -fsSL https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh -o setup-disk.sh
chmod +x setup-disk.sh
sudo ./setup-disk.sh -c /dev/vda demo demo

# 3. 重启后验证 disk-auto.nix 选对了模块（→ /dev/vda1）
nix eval --raw .#nixosConfigurations.demo.config.fileSystems."/".device

# 4. 验证 DMI 探测（KVM 宿主机模拟 QEMU → 应该看到 "QEMU"）
cat /sys/class/dmi/id/product_name
cat /sys/class/dmi/id/sys_vendor

# 5. 验证 qemu-guest-agent 服务已就绪（demo 内置 mkDefault）
systemctl status qemu-guest-agent   # active (running)

# 6. 部署
sudo nixos-rebuild switch --flake .#demo
```

**已知限制：** QEMU 命令行需自己指定 EFI 固件（`-bios edk2-x86_64-code.fd`），否则 demo 的 systemd-boot 无法启动；Proxmox VE 需在 VM 设置 → BIOS 选 **OVMF (UEFI)**，SCSI 控制器选 **VirtIO SCSI single**。

</details>

## 快速开始

按场景选择一种方式：全新机器用方式一，已有 NixOS 用方式二，需要完全掌控细节用方式三。

### 方式一：全新安装（从 NixOS ISO 启动）

ISO 环境无需预先 clone 仓库，`setup-disk.sh` 会在挂载目标磁盘后自动把配置仓库克隆到 `/mnt/etc/nixos`，再以非交互方式调用 `install.sh` 生成主机配置、`nix flake check` 验证语法、`nixos-generate-config --root /mnt` 生成硬件配置。用户只需检查生成的配置后执行 `nixos-install`。

```bash
# 1. 从 Gitee 或 GitHub 下载 setup-disk.sh
curl -fsSL -o setup-disk.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh
# curl -fsSL -o setup-disk.sh https://raw.githubusercontent.com/hl4w/nixfiles/master/scripts/setup-disk.sh
chmod +x setup-disk.sh

# 2. 一键分区 + 加密 + 部署配置（会清空目标磁盘）
#    <disk>      目标磁盘设备（如 /dev/nvme0n1、/dev/sda），分区名自动推导
#    <hostname>  主机名（同时作为 flake 配置名称）
#    <username>  用户名
sudo ./setup-disk.sh <disk> <hostname> <username>

# 组件未指定时进入交互选择；也可显式指定主机类型 / 窗口管理器 / 桌面 Shell
# sudo ./setup-disk.sh -T desktop -W hyprland -S dms <disk> <hostname> <username>

# 如需跳过磁盘加密（不推荐）：在设备参数前加 -c
# sudo ./setup-disk.sh -c <disk> <hostname> <username>

# 3. 脚本完成后，配置仓库已在 /mnt/etc/nixos；检查硬件配置，然后安装系统
cd /mnt/etc/nixos
# flake.lock 已入库，首次构建无需 nix flake update
sudo nixos-install --flake .#<hostname>

# 4. 重启并进入系统
reboot
```

`setup-disk.sh` 依次完成：GPT 分区表 → EFI 分区 → 数据分区（启用加密时为 LUKS2 容器）→ LVM（swap/root 逻辑卷）→ 格式化 → 挂载 → 克隆配置仓库到 `/mnt/etc/nixos` → 以 `-y` 模式调用 `install.sh` 生成主机配置与硬件配置。无论是否加密都使用 LVM：磁盘只划分 EFI 与数据两个分区，`/` 与 swap 均为逻辑卷，`/home` 位于 `/` 下；swap 大小取磁盘容量的 10%（限制 2–16 GiB）。

`-T`（`desktop`/`laptop`/`server`）、`-W`（`hyprland`/`niri`）、`-S`（`dms`/`noctalia`）用于指定组件；省略时脚本在交互终端中依次提示选择（回车使用默认 `desktop`/`hyprland`/`dms`），`-y` 或 stdin 非终端时直接采用默认值，不会阻塞自动化流程；选择 `server` 会跳过窗口管理器与桌面 Shell 的询问。非法取值会直接报错。

> 已 clone 仓库的场景也可直接在仓库根目录执行 `sudo ./scripts/setup-disk.sh`，行为完全相同——脚本内部始终会克隆到 `/mnt/etc/nixos` 并从那里继续安装流程。

### 方式二：已有 NixOS 系统，仅初始化主机配置

```bash
# 1. 克隆仓库并 cd 进去
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git
# git clone --depth 1 https://github.com/hl4w/nixfiles.git
cd nixfiles

# flake.lock 已入库，无需 nix flake update

# 2. 运行 install.sh 生成主机配置（交互模式下依次询问各组件）
chmod +x scripts/install.sh
./scripts/install.sh

# 也可一次性传入所有参数
# ./scripts/install.sh -y -U myuser -H my-hostname -T desktop -W hyprland -S dms

# 3. install.sh 完成后，确认硬件配置已生成
ls hosts/<hostname>/hardware-configuration.nix || sudo nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix

# 4. 部署系统配置（含 Home Manager 用户配置，首次构建较慢）
sudo nixos-rebuild switch --flake .#<hostname>
```

install.sh 只生成 `hosts/<hostname>/configuration.nix` 和 `home/hosts/<hostname>.nix`，不再 sed 修改任何已跟踪文件。flake.nix 的 `builtins.readDir` 自动发现新主机，主机创建后直接出现在 `nixosConfigurations` 中。install.sh 在完成后自动 `git add hosts/<hostname> home/hosts/<hostname>.nix`（Nix 对 git 类型的 flake 只读取已跟踪文件），最后 `nix flake check` 验证语法。

### 方式三：手动部署

```bash
# 1. 克隆仓库
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git
cd nixfiles

# flake.lock 已入库，无需 nix flake update

# 2. 创建主机配置目录
mkdir -p hosts/<hostname>

# 3. 编辑 hosts/<hostname>/configuration.nix
#    —— 声明 users.users.<username> 和 home-manager.users.<username>
#    —— flake.nix 自动发现，无需修改

# 4. 创建 Home Manager 用户配置
touch home/hosts/<hostname>.nix

# 5. 生成硬件配置（安装介质中目标系统根目录挂载于 /mnt 时需加 --root /mnt）
nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix

# 6. 把新建文件加入 Git 索引（Nix 对 git 仓库只读取已跟踪文件，否则报 not tracked by Git）
git add hosts/<hostname> home/hosts/<hostname>.nix

# 7. 测试构建并部署系统（用户配置随系统重建一并激活）
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
sudo nixos-rebuild switch --flake .#<hostname>
```

[(详细安装指南)](docs/migration.md)

### 部署前验证

```bash
# 查看所有自动发现的主机
nix eval --apply builtins.attrNames .#nixosConfigurations

# 求值检查（不编译，对所有主机做语法 + 求值验证）
nix flake check

# 测试构建（不部署）
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
```

> 本仓库通过自动发现暴露主机到 `nixosConfigurations`，务必使用完整属性路径；`nix build .#<hostname>` 仅在 flake 额外暴露 `packages.<system>.<hostname>` 时可用。
> 预置的 Demo 主机确保 `nix flake check` 永远能通过；如果 `nix eval --apply builtins.attrNames .#nixosConfigurations` 输出为空，说明仓库结构不完整或 `common` 子目录缺失。

## 项目结构

```
.
├── hosts/                    # 主机配置（系统级，NixOS 原生选项）
│   ├── common/               # 通用系统配置（default / desktop-common / hardware-common）
│   ├── demo/                 # 预置 Demo 主机（Hyprland + SDDM + Fcitx5 + WowType，全新 clone 可直接构建）
│   └── <host>/               # 新主机目录（install.sh 生成或手动创建）
├── modules/                  # 系统模块
│   ├── boot/                 # 启动配置（systemd-boot、Plymouth）
│   ├── desktops/             # 桌面环境（hyprland、niri、sddm、shell-dms、shell-noctalia、unified-theme）
│   ├── hardware/             # 硬件配置（nvidia、sound、bluetooth、firmware、mouse、qemu-guest-agent）
│   ├── input-method/         # 输入法（Fcitx5 + WowType + Catppuccin 主题）
│   ├── services/             # 服务（network、security、virtualisation）
│   └── system/               # 系统基础（fonts、Lix 等）
├── home/                     # Home Manager 用户配置（用户级，Home Manager 专属选项）
│   ├── common/               # 通用用户模块（apps、cli、dev-lsp、editor、git、shell、fastfetch、rofi、
│   │                         #   input、hyprland、niri、theme-gtk、theme-hyprland、pywal、wallpaper-watcher）
│   └── hosts/                # 主机特定用户配置（每个主机一个 .nix 文件，install.sh 生成）
├── scripts/                  # 安装与维护脚本（中英文各一套）
├── templates/                # 纯参考模板（install.sh 不依赖，仅手写主机时参考）
│   └── host-template/        # configuration.nix 完整示例（desktop/laptop/server 差异、GPU 参数都有注释）
├── wallpapers/               # 桌面壁纸（自动同步到 ~/.wallpapers）
├── docs/                     # 文档
├── secrets/                  # 敏感配置（不纳入版本控制）
├── flake.nix                 # 入口配置 —— 自动发现 hosts/* 子目录（builtins.readDir），
│                             #   新主机零改动 flake.nix 即可构建
└── flake.lock                # 已入库的依赖锁定文件（对应 v0.1.0 固定版本）
```

### 配置层级

| 目录 | 级别 | 说明 |
|------|------|------|
| `hosts/` | 系统级 | NixOS 系统配置，由 root 管理，仅使用 NixOS 原生选项 |
| `modules/` | 系统级 | 可复用的 NixOS 模块，可被多个主机导入 |
| `home/` | 用户级 | Home Manager 用户配置，由普通用户管理，仅使用 Home Manager 专属选项 |

> 系统层与用户层严格分离：`gtk.*`、`xdg.*`、`wayland.windowManager.*` 等 Home Manager 选项不得出现在 `modules/` 中；反之 `environment.systemPackages`、`services.*` 等系统选项也不应写入 `home/`。

## 用户声明下沉

v0.1.0 起，用户名不再硬编码在 flake.nix 或 hosts/common/default.nix。每台主机的 `configuration.nix` 自己声明：

```nix
# hosts/<hostname>/configuration.nix
users.users.<username> = {
  isNormalUser = true;
  extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
  shell = pkgs.zsh;
};

home-manager.users.<username> = import ../../home/hosts/<hostname>.nix;
```

`home/common/git.nix` 的 `userName` / `email` 等占位符已改用 `lib.mkDefault`，`install.sh` 在生成 `home/hosts/<hostname>.nix` 时追加覆盖，不再 sed 修改已跟踪文件。

## 脚本说明

全部脚本均提供中英文两个版本（`*.sh` 为中文，`*_en.sh` 为英文）。

| 脚本 | 用途 | 常用参数 |
|------|------|----------|
| `setup-disk.sh <disk> <host> <user>` | 全新安装：分区、LUKS2 + LVM 加密、格式化挂载并部署配置 | `-y` 非交互执行、`-c` 关闭加密、`-r` 指定仓库、`-T/-W/-S` 指定主机类型 / 窗口管理器 / 桌面 Shell（省略时交互选择） |
| `install.sh` | 初始化主机配置：生成 `hosts/<host>/configuration.nix` 和 `home/hosts/<host>.nix`，完成后自动 git add 这两个路径，不触碰任何已跟踪文件 | `-y` 非交互、`-U` 用户名、`-H` 主机名、`-G/-E` Git 用户名 / 邮箱、`-T/-W/-S/-P` 组件选择、`-N` flake 配置名称 |
| `update.sh` | 更新 flake 输入并重建系统 | `-H` 指定主机名（默认自动探测） |
| `clean.sh` | 清理 Nix store 与旧系统代 | `-s` 仅清理 store、`-g` 仅清理旧系统代、`-a` 全部（默认）、`-y` 自动确认 |
| `setup-direnv.sh` | 配置 direnv 自动加载开发环境 | `-y` 非交互 |
| `wallpaper-color.sh` | 壁纸取色与配色应用 | `-w` 指定壁纸、`-s` 按名称设置、`-d` 随机、`-l` 列表、`-c` 当前配色、`-a` 仅应用配色 |
| `wallpaper-watcher.sh` | 监听壁纸变化并自动更新配色（由 systemd 用户服务调用） | 环境变量 `WATCH_INTERVAL` 控制轮询间隔（秒，默认 5） |

> 全部脚本使用 `set -euo pipefail` 与显式参数校验；`setup-disk.sh` 在执行任何破坏性操作前会校验 root 权限与块设备是否存在。

## 日常管理

```bash
# 部署（系统 + 用户配置一条命令全搞定）
sudo nixos-rebuild switch --flake .#<hostname>

# 只构建不部署
sudo nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel

# 回滚
sudo nixos-rebuild switch --rollback
sudo nixos-rebuild switch --generation <number>

# 查看 Home Manager 代（只读，不建议单独操作——HM 代随系统重建自动切换）
home-manager generations
home-manager news

# 更新全部 flake 输入（nixpkgs、home-manager、wowtype 等）
nix flake update

# ⚠️ 如果拉取后跑了 nix flake update 导致 flake.lock 变了，请不要提交
# ——仓库 flake.lock 对应 v0.1.0 固定版本

# 一键更新（flake update + 系统重建）
./scripts/update.sh

# 清理旧系统代与 Nix store
./scripts/clean.sh

# 求值检查
nix flake check
```

## 文档

详细文档位于 `docs/` 目录：

| 文档 | 说明 |
|------|------|
| `docs/architecture.md` / `docs/architecture_en.md` | 架构说明、模块结构、配置流程与构建验证 |
| `docs/hardware-compatibility.md` / `docs/hardware-compatibility_en.md` | 硬件兼容性表（GPU / 音频 / 网络 / 蓝牙 / 存储 / 虚拟机 Guest Agent） |
| `docs/migration.md` / `docs/migration_en.md` | 迁移与安装指南 |
| `docs/faq.md` / `docs/faq_en.md` | 常见问题与故障排除 |
| `docs/shortcuts.md` / `docs/shortcuts_en.md` | 快捷键速查（Hyprland / Niri） |
| `docs/glossary.md` / `docs/glossary_en.md` | 术语对照表与书写规范 |
| `docs/CHANGELOG.md` / `docs/CHANGELOG_EN.md` | 变更日志 |

## 常见问题

遇到问题请先查阅 [(FAQ)](docs/faq.md)。

## 许可证

GNU General Public License v3.0
