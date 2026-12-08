<div align="center">
  <img src="./.github/assets/logo.svg" width="128px" />
  <h1>HL4W - Hack Linux for Work</h1>
  <p><b>一套现代化 NixOS 26.05 配置 — Hyprland / Niri 双窗口管理器，原生兼容 Noctalia 与 DMS Shell。</b></p>
  <div align="center" style="margin-top:8px">
    <a href="https://github.com/hl4w/nixfiles/stargazers"><img src="https://img.shields.io/github/stars/hl4w/nixfiles?style=flat-square&color=3584e4&labelColor=1e1e1e&logoColor=3584e4&logo=starship" /></a>
    <a href="https://github.com/hl4w/nixfiles/"><img src="https://img.shields.io/github/repo-size/hl4w/nixfiles?style=flat-square&color=ff7800&labelColor=1e1e1e&logoColor=ff7800&logo=github" /></a>
    <a href="https://nixos.org"><img src="https://img.shields.io/badge/NixOS-26.05-blue.svg?style=flat-square&labelColor=1e1e1e&logo=NixOS&logoColor=7eb8c9&color=7eb8c9" /></a>
    <a href="https://github.com/hl4w/nixfiles/releases"><img src="https://img.shields.io/github/v/release/hl4w/nixfiles?include_prereleases&label=release&style=flat-square&color=3584e4&labelColor=1e1e1e" /></a>
    <a href="./LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-1e1e1e?style=flat-square&color=3d3d3d&labelColor=1e1e1e&logo=gnu&logoColor=ff7800" /></a>
  </div>
  <p style="margin-top: 12px">
    <a href="#快速安装">快速安装</a> ·
    <a href="#主机列表">主机列表</a> ·
    <a href="#项目结构">项目结构</a> ·
    <a href="#文档导航">文档导航</a> ·
    <a href="#roadmap">Roadmap</a> ·
    <a href="#参与贡献">参与贡献</a>
  </p>
</div>

> [!TIP]
> **最快上手**：从 NixOS ISO 启动，一键完成分区 + 配置部署，重启后进 Hyprland。VMware / VirtualBox / QEMU 都能跑，详见 [Demo 完整步骤](docs/demo.md)。
> ```bash
> curl -fsSL -o setup-disk.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh
> chmod +x setup-disk.sh && sudo ./setup-disk.sh <disk> demo demo
> ```

---

## 仓库定位

一套基于 **NixOS 26.05** 的现代化配置仓库。核心卖点：

- **双窗口管理器** — Hyprland（Lua 配置）/ Niri（KDL 配置），Super+H/J/K/L 聚焦方向、Super+1-5 切换工作区、Super+Space 启动器 — 物理键位完全对齐
- **双桌面 Shell** — DMS Shell / Noctalia Shell，与 WM 自由组合（XDG autostart 自动加载）
- **Hypervisor 自动探测** — `disk-auto.nix` 求值期读 DMI + `/dev`：`DMI.product_name = "VMware, Inc."` + `/dev/sda*` → 自动选 `disk-sata.nix`；`DMI.product_name = "QEMU"` + `/dev/vda*` → 自动选 `disk-qemu.nix`
- **一键装机** — `setup-disk.sh` parted 分区、LUKS2 加密（`-e` flag）、格式化挂载、调用 install.sh 生成配置；install.sh 零 sed、只写新文件
- **零 flake.nix 改动新增主机** — `builtins.readDir` 扫描 `hosts/*`，新建 `hosts/<host>/configuration.nix` 自动进入 `nixosConfigurations`
- **主题统一（可覆盖）** — Adwaita-dark：GTK（Adwaita-dark）、Qt（qt.style = "adwaita-dark"）、Hyprland/Niri 边框 `#3584e4`（可在 `desktop.unified-theme.colors` 一处覆盖）、SDDM sddm-astronaut
- **中文开箱即用** — Fcitx5 + WowType（整句拼音、容错纠错）、Noto CJK / 思源字体、WPS Office CN

[(完整特性列表)](docs/architecture.md)

## 主机列表

> [!NOTE]
> `Demo` 是仓库预置精简版主机，可直接 clone 部署。`Desktop` / `Laptop` / `Server` 占位待创建，详见 [快速安装](#快速安装)。

| <div align="center">主机</div> | <div align="center">架构</div> | <div align="center">类型</div> | <div align="center">说明</div> |
|------|------|------|------|
| 💻 Demo | <div align="center">`x86_64-linux`</div> | <div align="center">VM 精简版</div> | NixOS + Hyprland + SDDM + Noctalia |
| 🖥️ Desktop | <div align="center">`x86_64-linux`</div> | <div align="center">台式机</div> | install.sh 生成，默认完整环境 |
| 💾 Laptop | <div align="center">`x86_64-linux`</div> | <div align="center">笔记本</div> | install.sh 生成，默认完整环境 |
| 🗄️ Server | <div align="center">`x86_64-linux`</div> | <div align="center">服务器</div> | install.sh 生成，默认无头环境 |

## 桌面环境

支持 **Hyprland**（主流动态平铺 Wayland compositor）和 **Niri**（可滚动平铺）两种窗口管理器，物理键位完全对齐（Super+H/J/K/L 聚焦方向、Super+1-5 切换工作区等）。

主题统一为 Adwaita-dark：GTK（Adwaita-dark）、Qt（qt.style = "adwaita-dark"）、Hyprland/Niri 边框跟随 `desktop.unified-theme.colors`（默认 accent `#3584e4`、inactive `#3d3d3d`），SDDM 使用 sddm-astronaut。

> [!NOTE]
> 仓库暂无桌面截图。欢迎贡献你的 Hyprland / Niri 桌面截图！

[(Hyprland 快捷键)](docs/shortcuts.md) · [(Niri 快捷键)](docs/shortcuts.md)

## 快速安装

> [!IMPORTANT]
> 本仓库面向 NixOS 26.05。需要基础的 Nix / NixOS 概念。建议先阅读 [NixOS 手册](https://nixos.org/manual/nixos/stable/)。

### 方式一 · 全新安装（推荐）

从 NixOS ISO 启动，一键完成分区 + 加密 + 配置部署。详见 [迁移指南](docs/migration.md)。

```bash
# 1. 下载 setup-disk.sh
curl -fsSL -o setup-disk.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh
chmod +x setup-disk.sh

# 2. 一键装机（会清空目标磁盘）
sudo ./setup-disk.sh <disk> <hostname> <username>

# 3. 检查硬件配置后安装系统
cd /mnt/etc/nixos && sudo nixos-install --flake .#<hostname> && reboot
```

### 方式二 · 已有 NixOS

```bash
# 1. 克隆仓库
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git && cd nixfiles

# 2. 生成主机配置
./scripts/install.sh

# 3. 部署
sudo nixos-rebuild switch --flake .#<hostname>
```

[(方式三 · 手动部署 & Demo hypervisor 详细步骤)](docs/migration.md)

## 文档导航

| 文档 | 说明 |
|------|------|
| `docs/architecture.md` / `docs/architecture_en.md` | 架构、模块结构、配置层级 |
| `docs/migration.md` / `docs/migration_en.md` | 迁移与安装指南 |
| `docs/demo.md` / `docs/demo_en.md` | Demo 精简版主机测试指南（三种 hypervisor 完整步骤） |
| `docs/shortcuts.md` / `docs/shortcuts_en.md` | 快捷键速查（Hyprland / Niri） |
| `docs/hardware-compatibility.md` / `docs/hardware-compatibility_en.md` | 硬件兼容性表 |
| `docs/faq.md` / `docs/faq_en.md` | 常见问题与故障排除 |
| `docs/CHANGELOG.md` / `docs/CHANGELOG_EN.md` | 变更日志 |

## 项目结构

```
.
├── hosts/               # 主机配置（系统级，NixOS 原生选项）
│   ├── demo/            # 预置精简版（Hyprland + SDDM，砍输入法/Docker）
│   └── <host>/          # 新主机（install.sh 生成）
├── modules/             # 可复用系统模块
│   ├── desktops/        # hyprland / niri / sddm / unified-theme / theme-options
│   ├── hardware/        # nvidia / sound / disk-auto / qemu-guest-agent
│   ├── services/        # virtualisation / network / security
│   └── system/          # fonts / Lix
├── home/                # Home Manager 用户配置（用户级，HM 专属选项）
│   ├── common/          # hyprland / niri / theme-hyprland / gtk / rofi / shell ...
│   └── hosts/           # 主机特定用户配置（install.sh 生成）
├── scripts/             # 安装与维护脚本（中英文各一套）
├── flake.nix            # 入口：builtins.readDir 自动发现 hosts/*
└── flake.lock           # 已入库的依赖锁定
```

**配置层级**：`hosts/` 和 `modules/` 只使用 NixOS 原生选项；`home/` 只使用 Home Manager 选项，严格分离。

[(完整目录树 + 模块说明)](docs/architecture.md)

## Roadmap

### 已完成

- [x] flake 自动发现 `hosts/*` 子目录
- [x] Home Manager 完全集成，主机无需手动配置 HM
- [x] install.sh 不再 sed 修改已跟踪文件
- [x] Demo 精简版预设（砍输入法/Docker ~400MB）
- [x] Hypervisor-aware disk-auto.nix（QEMU / VMware SATA / VMware NVMe）
- [x] setup-disk.sh 加密改为 opt-in（`-e` flag）
- [x] 主题配色抽象为 `unified-theme.colors`（Hyprland + Niri 跟随）
- [x] SDDM 改为 sddm-astronaut（breeze 根本不是 SDDM 主题）
- [x] Niri 快捷键与 Hyprland 物理键位对齐

### 待实现

- [ ] Hyper-V / Xen / bhyve disk-auto 支持
- [ ] waybar / ags 配置（Niri 当前无 workspace bar）
- [ ] Light-mode 自动切换（`unified-theme.themeMode` 已有 option 但未分支）
- [ ] Shellcheck CI（bash 语法自动验证）

## 参与贡献

欢迎提交 issue 或 PR。贡献前请先阅读项目架构文档，确保理解系统层 / 用户层的严格边界。

## 许可证

本项目基于 **GNU General Public License v3.0**。详见 [LICENSE](./LICENSE)。
