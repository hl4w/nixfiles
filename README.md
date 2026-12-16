<div align="center">
  <img src="./.gite/assets/logo.svg" width="128px" />
  <h1>HL4W - Hack Linux for Work</h1>
  <p><b>面向 NixOS 的桌面配置，支持 Hyprland / Niri 与 Noctalia / DMS Shell，模块化、可复现、可定制。</b></p>
  <div align="center" style="margin-top:8px">
    <a href="https://github.com/hl4w/nixfiles/stargazers"><img src="https://img.shields.io/github/stars/hl4w/nixfiles?style=flat-square&color=3584e4&labelColor=1e1e1e&logoColor=3584e4&logo=starship" /></a>
    <a href="https://github.com/hl4w/nixfiles/"><img src="https://img.shields.io/github/repo-size/hl4w/nixfiles?style=flat-square&color=ff7800&labelColor=1e1e1e&logoColor=ff7800&logo=github" /></a>
    <a href="https://nixos.org"><img src="https://img.shields.io/badge/NixOS-26.05-blue.svg?style=flat-square&labelColor=1e1e1e&logo=NixOS&logoColor=7eb8c9&color=7eb8c9" /></a>
    <a href="https://github.com/hl4w/nixfiles/releases"><img src="https://img.shields.io/github/v/release/hl4w/nixfiles?include_prereleases&label=release&style=flat-square&color=3584e4&labelColor=1e1e1e" /></a>
    <a href="./LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-1e1e1e?style=flat-square&color=3d3d3d&labelColor=1e1e1e&logo=gnu&logoColor=ff7800" /></a>
  </div>
  <p style="margin-top: 16px">
    <a href="#核心特性">核心特性</a> ·
    <a href="#项目结构">项目结构</a> ·
    <a href="#桌面环境">桌面环境</a> ·
    <a href="#主机列表">主机列表</a> ·
    <a href="#快速安装">快速安装</a> ·
    <a href="#组件">组件</a> ·
    <a href="#文档导航">文档导航</a> ·
    <a href="#参与贡献">参与贡献</a>
  </p>
</div>

> [!TIP]
> **最快上手**：从 NixOS ISO 启动，一键完成分区 + 配置部署。常见虚机都能跑，详见 [Demo 完整步骤](docs/demo.md)。

```bash
# 先确认目标磁盘（看 SIZE 和模型，千万别选错！）
lsblk -o NAME,SIZE,MODEL,TYPE

# 一键装机（会清空目标磁盘，如 /dev/sda）
curl -fsSL -o setup-disk.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh
chmod +x setup-disk.sh && sudo ./setup-disk.sh /dev/sda demo demo
```

---

## 核心特性

基于 NixOS 的模块化配置仓库，Hyprland / Niri 与 Noctalia / DMS Shell 正交解耦，支持四种组合自由搭配。

- **双窗口管理器** — Hyprland / Niri，窗口管理快捷键完全一致。
- **双桌面 Shell** — Noctalia / DMS Shell，与窗口管理器自由组合。
- **一键装机** — `setup-disk.sh` 进行分区、格式化挂载，调用 install.sh 生成配置。
- **新增主机** — 零 `flake.nix` 改动，使用 `builtins.readDir` 自动发现主机配置，生成 `nixosConfigurations`。
- **中文开箱即用** — 内置 Fcitx5 + WowType 输入法，并配置 Noto CJK / 思源等字体。
- **主题统一** — 可覆盖。

[(完整特性列表)](docs/architecture.md)

## 项目结构

```text
.
├── hosts/               # 主机配置（系统级，NixOS 原生选项）
│   ├── demo/            # 预置精简版（Niri + SDDM + Noctalia，无开发工具/Docker）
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

## 桌面环境

> [!NOTE]
> 欢迎贡献你的 Hyprland / Niri 桌面截图，请放在 `.gite/assets/screenshots/` 下。

| 窗口管理器 × Shell | 截图 |
|:---|:---|
| Hyprland + Noctalia | <!-- TODO --> |
| Hyprland + DMS Shell | <!-- TODO --> |
| Niri + Noctalia | <!-- TODO --> |
| Niri + DMS Shell | <!-- TODO --> |

**桌面壁纸**：<https://gitee.com/hl4w/wallpaper>

## 主机列表

| 主机 | 架构 | 类型 | 说明 |
|:---|:---|:---|:---|
| 💻 Demo | `x86_64-linux` | VM 精简版 | NixOS + Hyprland + SDDM + Noctalia |
| 🖥️ Desktop | `x86_64-linux` | 台式机 | 占位，install.sh 生成 |
| 💾 Laptop | `x86_64-linux` | 笔记本 | 占位，install.sh 生成 |
| 🗄️ Server | `x86_64-linux` | 服务器 | 占位，install.sh 生成 |

## 快速安装

> [!IMPORTANT]
> 本仓库面向 NixOS，需要基础的 Nix / NixOS 概念，建议先阅读 [NixOS 手册](https://nixos.org/manual/nixos/stable/)。

### 方式一 · 全新安装（推荐）

从 NixOS ISO 启动，一键完成分区 + 配置部署。

```bash
# 1. 确认目标磁盘（看 SIZE 和 MODEL，别把 U 盘或其他盘搞错！）
lsblk -o NAME,SIZE,MODEL,TYPE
#    NAME   SIZE MODEL                 TYPE
#    sda    64G  QEMU HARDDISK        disk   ← 选这个（你的目标盘）
#    sdb   128G  USB Flash Drive       disk   ← 这个别选！（可能是安装介质）

# 2. 下载 setup-disk.sh
curl -fsSL -o setup-disk.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh
chmod +x setup-disk.sh

# 3. 一键装机（会清空目标磁盘，如 /dev/sda）
sudo ./setup-disk.sh /dev/sda <hostname> <username>

# 4. 检查硬件配置后安装系统
cd /mnt/etc/nixos && sudo nixos-install --flake .#<hostname> && reboot
```

### 方式二 · 已有 NixOS

```bash
# 1. 克隆仓库
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git && cd nixfiles

# 2. 生成主机配置
chmod +x scripts/install.sh && sudo ./scripts/install.sh

# 3. 部署
sudo nixos-rebuild switch --flake .#<hostname>
```

### 方式三 · disko 安装（install-disk.sh）

适用于「从 ISO 全新装机」但想要**声明式分区**的场景：主机先在
`configuration.nix` 里声明 `disk.*`，再由 disko 建表 / 格式化 / 挂载。

```bash
# 1. 克隆仓库到安装目标（与方式一相同位置）
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git /mnt/etc/nixos
cd /mnt/etc/nixos

# 2. 确认 disk.device 已写在 hosts/<hostname>/configuration.nix 里
#    真实主机用 by-id；virtio 无序列号用 by-path；/dev/vda 仅限一次性 VM

# 3. 一键安装（内含防误清检查：容量下限 / 挂载 / swap / wipefs / 分区名冲突）
sudo ./scripts/install-disk.sh <hostname>
```

### 三种方式对照

| | 方式一 `setup-disk.sh` | 方式二 `install.sh` | 方式三 `install-disk.sh` |
|:---|:---|:---|:---|
| 使用脚本 | `scripts/setup-disk.sh` | `scripts/install.sh` | `scripts/install-disk.sh` |
| 适用场景 | ISO 全新装机 | 已有 NixOS 内重建 / 换组合 | ISO 全新装机（声明式分区） |
| 分区由谁创建 | 脚本内 `parted` + `mkfs` | 不涉及（已有系统） | `disko --mode destroy,format,mount` |
| `fileSystems` 由谁提供 | `install.sh` 生成的 `hardware-configuration.nix` | 同左 | `modules/hardware/disk-*.nix` |
| 根分区靠什么标识 | `by-uuid`（装机时探测，普通优先级） | `by-uuid` | `by-label/nixos`（disko 用 `extraArgs = [ "-L" "nixos" ]` 写入） |
| 失败回滚 | 重跑脚本（`-f` 可强制） | `nixos-rebuild switch --rollback` | `nixos-rebuild boot` + 启动菜单选旧代，或重跑脚本 |

**方式三不影响方式一 / 方式二**：

- `diskoConfigurations` 是**旁路输出**，`nixosConfigurations` 从不读它 → 部署路径不变；
- `setup-disk.sh` 仍会生成 `hardware-configuration.nix`，其 `fileSystems` 是**普通优先级**，
  压过 `disk-*.nix` 的 `mkDefault` → 方式一装出的系统仍靠 `by-uuid` 找根；
- 三种方式共用同一份 `hosts/<hostname>/configuration.nix`，切换方式只需换脚本，不必改配置。

```nix
# 方式三：真实主机请用 by-id（型号+序列号可读）；virtio 无序列号时用 by-path
disk.device = "/dev/disk/by-id/ata-<型号>_<序列号>";
```

## 组件

| 分类 | 组件 | 层级 | 配置位置 |
|:---|:---|:---|:---|
| 显示管理器 | SDDM + sddm-astronaut | 系统级 | `modules/desktops/sddm.nix` |
| 窗口管理器 | Niri · Hyprland（主机必选其一） | 系统级（主机覆盖） | `modules/desktops/hyprland.nix` / `niri.nix` · **主机** `desktop.windowManager = ...` |
| 桌面 Shell | Noctalia · DMS Shell（主机必选其一） | 系统级（主机覆盖） | `modules/desktops/shell-noctalia.nix` · **主机** `desktop.shell = ...` |
| 终端模拟器 | foot · kitty · alacritty | 用户级 | `home/common/apps.nix` |
| Shell | zsh · bash + Starship | 用户级 | `home/common/shell.nix` |
| 编辑器 / IDE | Neovim | 用户级 | `home/common/editor.nix` |
| 开发工具 | clangd · gopls · rust-analyzer · pyright | 用户级 | `home/common/dev-lsp.nix` |
| CLI 工具 | eza · bat · rg · fzf · yazi · btop · fastfetch | 用户级 | `home/common/cli.nix` |
| GUI 应用 | VLC · Loupe · Nemo · Firefox · Keepassxc | 用户级 | `home/common/apps.nix` |
| 配色方案 | Adwaita-dark（可覆盖） | 系统级（可覆盖） | `modules/desktops/theme-options.nix` · 主机 `desktop.accentHex` |
| 网络管理 | NetworkManager · systemd-resolved | 系统级 | `modules/services/network.nix` |
| 输入法 | Fcitx5（`wowtype` 完整档 / `pinyin` 最小档） | 系统级 + HM | **系统** `modules/input-method/default.nix` · **HM** `home/common/input-method.nix` |
| Docker | 默认关闭 | 主机覆盖 | `modules/services/virtualisation.nix` · **主机** `virtualisation.docker.enable = true` |
| NVIDIA | 默认关闭（open-kernel-module RTX 40+ 支持） | 主机覆盖 | `modules/hardware/nvidia.nix` · **主机** `hardware.nvidia.enable = true` |
| 字体 | Noto Sans / Serif CJK · JetBrains Mono | 系统级 | `modules/system/fonts.nix` |
| 文件系统 & 加密 | GPT + systemd-boot EFI · 加密可 `-e` 开启 | 安装时 | `setup-disk.sh -e` |

> **层级说明**：系统级包进 `modules/**.nix` 的 `system.packages`，所有用户共享；用户级包进 `home/common/*.nix` 的 `home.packages`，跟随当前用户的 Home Manager 配置。mkDefault = false 的条目（Docker、NVIDIA）不改模块文件，只在你自己主机的 `configuration.nix` 里 override。

## 文档导航

| 文档 | 说明 |
|:---|:---|
| [架构](docs/architecture.md) / [Architecture](docs/architecture_en.md) | 架构、模块结构、配置层级 |
| [迁移指南](docs/migration.md) / [Migration](docs/migration_en.md) | 迁移与安装指南 |
| [Demo](docs/demo.md) / [Demo](docs/demo_en.md) | Demo 精简版主机测试指南 |
| [快捷键参考](docs/shortcuts.md) / [Shortcuts](docs/shortcuts_en.md) | 快捷键速查（Hyprland / Niri） |
| [硬件兼容性](docs/hardware-compatibility.md) / [Compatibility](docs/hardware-compatibility_en.md) | 硬件兼容性表 |
| [FAQ](docs/faq.md) / [FAQ](docs/faq_en.md) | 常见问题与故障排除 |
| [变更日志](docs/CHANGELOG.md) / [Changelog](docs/CHANGELOG_EN.md) | 变更日志 |

## 参与贡献

欢迎提交 issue 或 PR。贡献前请先阅读项目架构文档，确保理解系统层 / 用户层的严格边界。

- **提交 Issue**：仓库内 `.gitea/ISSUE_TEMPLATE/` 提供 Bug 报告、功能请求、使用问题三种模板，Gitea 会自动弹出选择器。安装 / 配置类问题请先查阅 [FAQ](docs/faq.md) 再提 Issue
- **提交 PR**：commit 必须遵循 Conventional Commits 规范（`feat:` / `fix:` / `docs:` / `refactor:` / `test:` / `chore:`）

## 许可证

本项目基于 **GNU General Public License v3.0**。详见 [LICENSE](./LICENSE)。
