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
    <a href="#桌面环境">桌面环境</a> ·
    <a href="#项目结构">项目结构</a> ·
    <a href="#文档导航">文档导航</a> ·
    <a href="#参与贡献">参与贡献</a>
  </p>
</div>

> [!TIP]
> **最快上手**：从 NixOS ISO 启动，一键完成分区 + 配置部署。常见虚机都能跑，详见 [Demo 完整步骤](docs/demo.md)。
> ```bash
> curl -fsSL -o setup-disk.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh
> chmod +x setup-disk.sh && sudo ./setup-disk.sh <disk> demo demo
> ```

---

## 核心特性

一套基于 **NixOS 26.05** 的现代化配置仓库，由窗口管理器与桌面 Shell 两个维度构成，二者正交解耦、各自独立取值：窗口管理器可选 Hyprland 或 Niri，桌面 Shell 可选 DMS Shell 或 Noctalia Shell。任一窗口管理器均可与任一桌面 Shell 搭配，四种组合均支持。

- **双窗口管理器** — Hyprland / Niri 任意选择，窗口管理快捷键完全一致。
- **双桌面 Shell** — Noctalia / DMS Shell，与 WM 自由组合。
- **一键装机** — `setup-disk.sh` 进行分区、格式化挂载，调用 install.sh 生成配置。
- **新增主机** — 零 flake.nix 改动，`builtins.readDir` 扫描主机配置，自动进入 `nixosConfigurations`。
- **中文开箱即用** — Fcitx5 + WowType、Noto CJK / 思源字体等。
- **主题统一** — 可覆盖。

[(完整特性列表)](docs/architecture.md)

## 组件

| <div align="center">分类</div> | 组件 |
|------|------|
| <div align="center">显示管理器</div> | SDDM + sddm-astronaut |
| <div align="center">窗口管理器</div> | Hyprland · Niri（可任意选择） |
| <div align="center">桌面 Shell</div> | Noctalia · DMS Shell |
| <div align="center">终端模拟器</div> | foot · kitty · alacritty |
| <div align="center">终端复用</div> | tmux |
| <div align="center">Shell</div> | zsh（oh-my-zsh）· bash |
| <div align="center">编辑器 / IDE</div> | vscodium · helix（开发类） |
| <div align="center">配色方案</div> | Adwaita-dark（可覆盖 accent） |
| <div align="center">网络管理</div> | NetworkManager · systemd-resolved |
| <div align="center">输入法</div> | Fcitx5 + WowType |
| <div align="center">系统监控</div> | btop · fastfetch |
| <div align="center">文件管理器</div> | Nemo |
| <div align="center">媒体播放器</div> | VLC |
| <div align="center">图片查看器</div> | Loupe |
| <div align="center">截图</div> | — |
| <div align="center">屏幕录制</div> | — |
| <div align="center">字体</div> | Noto Sans / Serif CJK · JetBrains Mono |
| <div align="center">文件系统 & 加密</div> | GPT + systemd-boot EFI · 加密可 `-e` 开启 |
| <div align="center">Secure Boot</div> | — |

## 主机列表

> [!NOTE]
> `Demo` 是仓库预置精简版，直接 clone 部署，真实三类主机占位待创建，详见 [快速安装](#快速安装)。

| <div align="center">主机</div> | <div align="center">架构</div> | <div align="center">类型</div> | <div align="center">说明</div> |
|------|------|------|------|
| 💻 Demo | <div align="center">`x86_64-linux`</div> | <div align="center">VM 精简版</div> | NixOS + Hyprland + SDDM + Noctalia |
| 🖥️ Desktop | <div align="center">`x86_64-linux`</div> | <div align="center">台式机</div> | install.sh 生成，默认完整环境 |
| 💾 Laptop | <div align="center">`x86_64-linux`</div> | <div align="center">笔记本</div> | install.sh 生成，默认完整环境 |
| 🗄️ Server | <div align="center">`x86_64-linux`</div> | <div align="center">服务器</div> | install.sh 生成，默认无头环境 |

## 桌面环境

> [!NOTE]
> 欢迎贡献你的 Hyprland / Niri 桌面截图！请放在 `.github/assets/screenshots/` 下（如 `hyprland-demo.png`、`niri-demo.png`）。

**Hyprland + Noctalia**
<!-- TODO: 截图补充 -->

**Hyprland + DMS Shell**
<!-- TODO: 截图补充 -->

**Niri + Noctalia**
<!-- TODO: 截图补充 -->

**Niri + DMS Shell**
<!-- TODO: 截图补充 -->

## 快速安装

> [!IMPORTANT]
> 本仓库面向 NixOS 26.05, 需要基础的 Nix / NixOS 概念，建议先阅读 [NixOS 手册](https://nixos.org/manual/nixos/stable/)。

### 方式一 · 全新安装（推荐）

从 NixOS ISO 启动，一键完成分区 + 配置部署。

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

## 文档导航

| <div align="center">文档</div> | <div align="center">说明</div> |
|------|------|
| [架构](docs/architecture.md) / [Architecture](docs/architecture_en.md) | 架构、模块结构、配置层级 |
| [迁移指南](docs/migration.md) / [Migration](docs/migration_en.md) | 迁移与安装指南 |
| [Demo](docs/demo.md) / [Demo](docs/demo_en.md) | Demo 精简版主机测试指南 |
| [快捷键参考](docs/shortcuts.md) / [Shortcuts](docs/shortcuts_en.md) | 快捷键速查（Hyprland / Niri） |
| [硬件兼容性](docs/hardware-compatibility.md) / [Compatibility](docs/hardware-compatibility_en.md) | 硬件兼容性表 |
| [FAQ](docs/faq.md) / [FAQ](docs/faq_en.md) | 常见问题与故障排除 |
| [变更日志](docs/CHANGELOG.md) / [Changelog](docs/CHANGELOG_EN.md) | 变更日志 |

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

## 参与贡献

欢迎提交 issue 或 PR。贡献前请先阅读项目架构文档，确保理解系统层 / 用户层的严格边界。

## 许可证

本项目基于 **GNU General Public License v3.0**。详见 [LICENSE](./LICENSE)。
