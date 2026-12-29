<div align="center">
  <img src="./.gite/assets/logo.svg" width="128px" />
  <h1>HL4W - Hack Linux for Work</h1>
  <p><b>面向 NixOS 的桌面配置，支持 Hyprland / Niri 与 Noctalia / DMS Shell，模块化、可复现、可定制。</b></p>
  <div align="center" style="margin-top:8px">
    <a href="https://github.com/hl4w/nixfiles/stargazers"><img src="https://img.shields.io/github/stars/hl4w/nixfiles?style=flat-square&color=3584e4&labelColor=1e1e1e&logoColor=3584e4&logo=starship" /></a>
    <a href="https://github.com/hl4w/nixfiles/"><img src="https://img.shields.io/github/repo-size/hl4w/nixfiles?style=flat-square&color=ff7800&labelColor=1e1e1e&logoColor=ff7800&logo=github" /></a>
    <a href="https://nixos.org"><img src="https://img.shields.io/badge/NixOS-26.05-blue.svg?style=flat-square&labelColor=1e1e1e&logo=NixOS&logoColor=7eb8c9&color=7eb8c9" /></a>
    <a href="./LICENSE"><img src="https://img.shields.io/badge/License-GPLv3-1e1e1e?style=flat-square&color=3d3d3d&labelColor=1e1e1e&logo=gnu&logoColor=ff7800" /></a>
    <a href="./README.md"><img src="https://img.shields.io/badge/README-English-3d3d3d?style=flat-square&labelColor=1e1e1e" alt="English" /></a>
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
> **最快上手**：UEFI 启动 NixOS ISO（当前 nixpkgs 稳定版）→ `setup-disk_cn.sh` 分区并生成配置 → `nixos-install` 装系统 → `reboot`。
> 完整前置条件、参数表与故障分诊见 **[快速上手](docs/getting-started_cn.md)**；只想先看桌面，见 [Demo 完整步骤](docs/demo_cn.md)。

---

## 核心特性

基于 NixOS 的模块化配置仓库：Hyprland / Niri 与 Noctalia / DMS Shell 两个维度彼此正交，四种组合均可自由搭配。

- **双窗口管理器** — Hyprland / Niri，两者快捷键完全一致。
- **双桌面 Shell** — Noctalia / DMS Shell，可与任一窗口管理器自由组合。
- **一键装机** — `setup-disk_cn.sh` 负责分区、格式化与挂载，自动注入 Live ISO 的 Nix 缓存配置（国内镜像 + 官方源），再调用 install_cn.sh 生成主机配置。
- **新增主机** — 无需改动 `flake.nix`：由 `builtins.readDir` 自动发现主机配置并生成 `nixosConfigurations`。
- **语言环境**—— 由 `nixfiles.locale` 决定语言、字体与输入法：默认仅 `en_US`；`zh_CN` 自动安装中文字体，并配置 Fcitx5 + WowType 输入法。
- **主题统一** — 可在主机层覆盖。

[(完整特性列表)](docs/architecture_cn.md)

## 项目结构

```text
.
├── hosts/               # 主机配置（系统级，NixOS 原生选项）
│   ├── demo/            # 预置精简版（SDDM + Niri + Noctalia，无开发工具/Docker）
│   └── <host>/          # 新主机（install_cn.sh 生成）
├── modules/             # 可复用系统模块
│   ├── desktops/        # hyprland / niri / sddm / unified-theme / theme-options
│   ├── hardware/        # nvidia / sound / disk-auto / qemu-guest-agent
│   ├── services/        # virtualisation / network / security
│   └── system/          # default（系统基础）/ fonts / Lix
├── home/                # Home Manager 用户配置（用户级，HM 专属选项）
│   ├── common/          # hyprland / niri / foot / theme-hyprland / gtk / anyrun / rofi / shell ...
│   └── hosts/           # 主机特定用户配置（install_cn.sh 生成）
├── scripts/             # 安装与维护脚本（中英文各一套）
├── flake.nix            # 入口：builtins.readDir 自动发现 hosts/*
└── flake.lock           # 已入库的依赖锁定
```

**配置层级**：`hosts/` 与 `modules/` 只使用 NixOS 原生选项，`home/` 只使用 Home Manager 选项，两者严格分离。

[(完整目录树 + 模块说明)](docs/architecture_cn.md)

## 桌面环境

> [!NOTE]
> 欢迎贡献 Hyprland / Niri 桌面截图，放到 `.gite/assets/screenshots/` 即可。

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
| 💻 Demo | `x86_64-linux` | VM 精简版 | NixOS + SDDM + Niri + Noctalia |
| 🖥️ Desktop | `x86_64-linux` | 台式机 | 占位项，由 install_cn.sh 生成 |
| 💾 Laptop | `x86_64-linux` | 笔记本 | 占位项，由 install_cn.sh 生成 |
| 🗄️ Server | `x86_64-linux` | 服务器 | 占位项，由 install_cn.sh 生成 |

## 快速安装

> [!IMPORTANT]
> 本仓库面向 NixOS，需要具备 Nix / NixOS 的基础概念；建议先阅读 [NixOS 手册](https://nixos.org/manual/nixos/stable/)。

### 路径 A · 全新装机（推荐）

从 NixOS 安装介质（UEFI）启动：

```bash
lsblk -o NAME,SIZE,MODEL,TYPE                                   # ① 确认目标盘，别选 U 盘
curl -fsSL -o setup-disk_cn.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk_cn.sh
sudo bash setup-disk_cn.sh /dev/nvme0n1 <hostname> <username>      # ② 分区 + 生成配置（会清空该盘）
cd /mnt/etc/nixos && sudo nixos-install --flake .#<hostname>    # ③ 装系统，完成后 reboot
```

> [!WARNING]
> - **必须 UEFI 启动**：脚本只建 ESP，配置固定用 systemd-boot（`grub.enable = false`），传统 BIOS 装不出可引导系统。
> - 安装过程中要设置**登录密码**（必填，空密码装完登不进），它会以明文写进 `hosts/<hostname>/configuration.nix` 并被 `git add`；首次登录后请 `passwd`，再把那行改成 `password = null`。非交互运行（`-y`）时必须用 `-Q <密码>` 或 `INITIAL_PASSWORD`，否则脚本直接报错退出。

### 路径 B · 已有 NixOS

```bash
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git ~/nixfiles && cd ~/nixfiles
sudo bash ./scripts/install_cn.sh                  # 交互生成主机配置
sudo nixos-rebuild switch --flake .#<hostname>
sudo chown -R "$USER" ~/nixfiles                # install_cn.sh 不感知 SUDO_USER，不归还属主会导致 git 操作 permission denied
```

安装只有这两条路径：`setup-disk_cn.sh`（全新装机）与 `install_cn.sh`（已有 NixOS）。**上面只是速查**，参数与交互细节以 **[快速上手](docs/getting-started_cn.md)** 为准（前置条件、两个脚本的完整参数表、装机交互顺序与故障分诊都在那里）。

## 组件

| 分类 | 组件 | 层级 | 配置位置 |
|:---|:---|:---|:---|
| 显示管理器 | SDDM + sddm-astronaut | 系统级 | `modules/desktops/sddm.nix` |
| 窗口管理器 | Niri · Hyprland（必选其一；已验证组合：Niri + Noctalia、Niri + DMS） | 系统级（主机覆盖） | `modules/desktops/hyprland.nix` / `niri.nix` · **主机** `desktop.windowManager = ...` |
| 桌面 Shell | Noctalia · DMS Shell（必选其一；与 Hyprland 的两个组合尚未验证） | 系统级（主机覆盖） | `modules/desktops/shell-noctalia.nix` · **主机** `desktop.shell = ...` |
| 终端模拟器 | foot · kitty · alacritty | 用户级 | `home/common/apps.nix` |
| Shell | zsh · bash + Starship | 用户级 | `home/common/shell.nix` |
| 编辑器 / IDE | Neovim | 用户级 | `home/common/editor.nix` |
| 开发工具 | clangd · gopls · rust-analyzer · pyright | 用户级 | `home/common/dev-lsp.nix` |
| CLI 工具 | eza · bat · rg · fzf · yazi · btop · fastfetch | 用户级 | `home/common/cli.nix` |
| 启动器 | anyrun（每个条目带一行说明）· rofi（回退后端，仅正式主机装了该包时可用，用上游默认主题） | 用户级 | `home/common/anyrun.nix` |
| GUI 应用 | VLC · Loupe · Nemo · Firefox · Keepassxc | 用户级 | `home/common/apps.nix` |
| 配色方案 | Adwaita-dark（可覆盖） | 系统级（可覆盖） | `modules/desktops/theme-options.nix` · 主机 `desktop.accentHex` |
| 网络管理 | NetworkManager · systemd-resolved | 系统级 | `modules/services/network.nix` |
| 输入法 | Fcitx5（WowType 引擎），仅在 `nixfiles.locale = "zh_CN"` 或 `desktop.enableInputMethod = true` 时安装 | 系统级 + HM | **系统** `modules/input-method/default.nix` · **HM** `home/common/input-method.nix` |
| Docker | 默认关闭 | 主机覆盖 | `modules/services/virtualisation.nix` · **主机** `virtualisation.docker.enable = true` |
| NVIDIA | 默认关闭（open-kernel-module RTX 40+ 支持） | 主机覆盖 | `modules/hardware/nvidia.nix` · **主机** `hardware.nvidia.enable = true` |
| 字体 | Noto Sans · JetBrains Mono（Noto Sans / Serif CJK 仅在 `nixfiles.locale = "zh_CN"` 时） | 系统级 | `modules/system/fonts.nix` |
| 文件系统 & 加密 | GPT + systemd-boot EFI · 加密可 `-e` 开启 | 安装时 | `setup-disk_cn.sh -e` |

> **层级说明**：系统级包写入 `modules/**.nix` 的 `system.packages`，由所有用户共享；用户级包写入 `home/common/*.nix` 的 `home.packages`，随当前用户的 Home Manager 配置生效。标记为 `mkDefault = false` 的条目（Docker、NVIDIA）无需修改模块文件，只在主机自己的 `configuration.nix` 中覆盖即可。

> **启动器与锁屏**：默认启动器是 anyrun（应用名下面带一行说明），rofi 只保留作回退后端 —— 需要该主机装了 `rofi` 包（正式主机由 `home/common/apps.nix` 安装，demo 不装），外观用 rofi 上游默认主题。电源菜单不再有独立快捷键：锁屏 / 注销 / 重启 / 关机四项可在启动器里搜到（`power-*.desktop`），其中「锁屏」与 `Mod + Escape` / `Super + Escape` 共用 `desktop.lockCommand`，命令随 `desktop.shell` 在 Noctalia / DMS 之间自动切换，不额外安装 hyprlock / swaylock。改法见[定制指南](docs/customize_cn.md)，逐键说明见[快捷键参考](docs/shortcuts_cn.md)。

## 文档导航

| 文档 | 说明 |
|:---|:---|
| [快速上手](docs/getting-started_cn.md) / [Getting Started](docs/getting-started.md) | 安装路径选择、装机步骤、装完自查与故障分诊 |
| [定制指南](docs/customize_cn.md) / [Customization Guide](docs/customize.md) | 装完之后：加 CLI / GUI / 后台服务、换默认编辑器、单机覆盖 |
| [架构](docs/architecture_cn.md) / [Architecture](docs/architecture.md) | 架构、模块结构、配置层级 |
| [迁移指南](docs/migration_cn.md) / [Migration](docs/migration.md) | 迁移与安装指南 |
| [Demo](docs/demo_cn.md) / [Demo](docs/demo.md) | Demo 精简版主机测试指南 |
| [快捷键参考](docs/shortcuts_cn.md) / [Shortcuts](docs/shortcuts.md) | 快捷键速查（Hyprland / Niri） |
| [硬件兼容性](docs/hardware-compatibility_cn.md) / [Compatibility](docs/hardware-compatibility.md) | 硬件兼容性表 |
| [FAQ](docs/faq_cn.md) / [FAQ](docs/faq.md) | 常见问题与故障排除 |
| [术语表](docs/glossary_cn.md) / [Glossary](docs/glossary.md) | 规范术语与避免写法对照 |
| [变更日志](docs/CHANGELOG_cn.md) / [Changelog](docs/CHANGELOG.md) | 变更日志 |

## 参与贡献

欢迎提交 Issue 或 PR。贡献前请先阅读架构文档，理解系统层与用户层的严格边界。

- **提交 Issue**：安装与配置类问题请先查阅 [FAQ](docs/faq_cn.md) 再提交；Bug 报告请附上 `nixos-rebuild` / `nix eval` 的完整报错与主机类型（desktop/laptop/server）
- **提交 PR**：commit 需遵循 Conventional Commits 规范（`feat:` / `fix:` / `docs:` / `refactor:` / `test:` / `chore:`）

## 许可证

本项目采用 **GNU General Public License v3.0** 许可，详见 [LICENSE](./LICENSE)。
