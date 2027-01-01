# 术语对照表

本文档定义 HL4W 项目文档使用的规范术语。所有中文文档（`README_cn.md`、`docs/*_cn.md`）应遵循本表，英文文档（`README.md`、`docs/*.md`）使用对应的「英文规范术语」列。

> 变更日志（`docs/CHANGELOG_cn.md`、`docs/CHANGELOG.md`）记录历史事实，保留当时表述，不做术语回改。
>
> 命名规则：全库成对文件统一为「裸名 = 英文、`_cn` = 中文」—— 根目录 README、`docs/` 下 9 对文档、变更日志一致（托管端首页固定渲染 `README.md`，故英文占裸名）。

## 产品与版本

| 规范术语（中） | 英文规范术语 | 代码 / 标识符 | 说明 | 避免写法 |
|---------------|-------------|--------------|------|----------|
| HL4W（Hack Linux for Work） | HL4W (Hack Linux for Work) | — | 项目名称，首次出现给出全称 | `Hack Linux`、`hl4w 项目` |
| 配置仓库 | configuration repository | — | 本仓库的定位 | 配置库、dotfiles 仓库 |
| NixOS | NixOS | `nixos-26.05` | 目标系统版本，首次出现写全称 | `26.05 系统`、`NixOS 26` |
| Nix Flakes | Nix Flakes | `flake.nix`、`flake.lock` | 依赖锁定与配置入口 | `Flakes`、`flake 文件`（指代入口时） |
| flake 输入 | flake input | `inputs.*` | flake 的依赖项（如 nixpkgs、wowtype） | flake 依赖项、inputs |
| flake 配置名称 | flake configuration name | `-N/--name`、`nixosConfigurations.<name>` | 安装脚本中的配置名，默认取主机名 | Flake 名称、flake 名称 |

## 配置层级

| 规范术语（中） | 英文规范术语 | 代码 / 标识符 | 说明 | 避免写法 |
|---------------|-------------|--------------|------|----------|
| 系统级 | system-level | `hosts/`、`modules/`、`nixosConfigurations` | 由 root 管理的 NixOS 配置 | 系统层配置（混用）、root 配置 |
| 用户级 | user-level | `home/`、`homeConfigurations` | 由普通用户管理的 Home Manager 配置 | 用户层配置（混用）、普通配置 |
| Home Manager | Home Manager | `home-manager`（命令） | 用户环境管理工具；中文正文不使用「HM」缩写 | HM、home manager（首字母小写） |
| 主机 | host | `hosts/<hostname>` | 一台被管理的设备 | 宿主机、节点、机器 |
| 主机类型 | host type | `desktop`、`laptop`、`server` | 主机分类，决定装配哪些模块 | 设备类型、机器类型 |

## 桌面组件

| 规范术语（中） | 英文规范术语 | 代码 / 标识符 | 说明 | 避免写法 |
|---------------|-------------|--------------|------|----------|
| 窗口管理器 | window manager | `programs.hyprland`、`programs.niri` | Hyprland / Niri | WM、窗口管理 |
| Lua 配置 | Lua config | `configType = "lua"`、`~/.config/hypr/hyprland.lua` | Hyprland 0.55+ 的官方配置格式；该文件存在时忽略 `hyprland.conf` | lua 配置文件、Lua 脚本（指配置时） |
| 调度器 | dispatcher | `hl.dsp.*`（如 `hl.dsp.window.close()`） | Hyprland Lua 中执行动作的函数对象 | 命令、动作命令 |
| 工作区 | workspace | `hl.dsp.focus({ workspace = N })` | Hyprland / Niri 的虚拟桌面单元 | 桌面（指虚拟桌面时）、虚拟屏 |
| 桌面 Shell | desktop shell | 选项值 `dms`、`noctalia` | 桌面面板 / 壳层组件的类别；在标题与表头里首字母大写的 `Desktop Shell` 也可用 | Shell 组件 |
| DMS Shell | DMS Shell | `dms-shell`（包/命令）、`programs.dms-shell`（模块）、`shell-dms.nix` | DankMaterialShell，轻量级桌面 Shell；全称出现过一次后可用简称 `DMS` | DMS-Shell、dms shell |
| Noctalia Shell | Noctalia Shell | `noctalia-shell`（包，v4）、`shell-noctalia.nix` | Noctalia 桌面 Shell（当前采用 v4） | Noctalia-Shell、Noctalia、noctalia shell |
| polkit 代理 | polkit agent | `-P/--polkit-agent`、`kde`、`hyprland` | 权限提权代理，即 `desktop.polkitAgent`；仅 Desktop/Laptop —— `server` 不 import `modules/desktops/desktop.nix`，`-P` 在它上面会被忽略；标识符统一写作 `--polkit-agent` | polkit 代理程序 |
| 输入法 | input method | `fcitx5`、`wowtype` | Fcitx5 + WowType 组合 | 输入法框架（泛指整体时）、IME |
| 配色 / 主题 | color scheme / theme | `adwaita-dark` | 「主题」指整体风格，「配色」指颜色方案 | 皮肤、颜色主题（混用） |
| 锁屏 | lock screen | `desktop.lockCommand` | 由桌面 Shell 自带的锁屏接管（通过 IPC 触发），不安装 hyprlock / swaylock | 屏保、锁屏界面（指动作时） |
| 锁屏命令 | lock command | `desktop.lockCommand`、`niri.apps.lock`、`hyprland.apps.lock` | 锁屏快捷键与启动器里的「锁屏」项共用的命令，默认按 `desktop.shell` 派生 | 锁屏脚本、hyprlock |
| 鼠标跟随聚焦 | focus follows mouse | `niri.focusFollowsMouse`、`hyprland.followMouse` | 鼠标悬停即聚焦；默认关闭，需主机显式打开 | 焦点跟随、悬停焦点 |

## 运维与安装

| 规范术语（中） | 英文规范术语 | 代码 / 标识符 | 说明 | 避免写法 |
|---------------|-------------|--------------|------|----------|
| 安装脚本 | installation script | `scripts/install_cn.sh` | 生成主机与用户配置 | 部署脚本（指本脚本时） |
| 磁盘安装脚本 | disk setup script | `scripts/setup-disk_cn.sh` | 分区、格式化、挂载（加密可选） | 装机脚本、格式化脚本 |
| 安装介质 | installer image | NixOS ISO | 用于全新安装的 NixOS 镜像 | 安装盘、安装 U 盘 |
| 壁纸取色 | wallpaper color extraction | `wal`（pywal） | 从壁纸提取颜色 | 抽色、抓取壁纸颜色 |
| 应用配色 | apply color scheme | `wal -R`、`wallpaper-color_cn.sh` | 将已有配色写入各应用 | 更新配色（混用） |
| 系统代 | generation | `nixos-rebuild` 代、`home-manager` 代 | 系统 / 用户配置的一代快照 | 旧版本、版本号（指代 generation 时） |
| 旧系统代 | old generation | `clean_cn.sh -g` | 非当前代的系统快照 | 旧代、历史版本 |
| 占位符 | placeholder | `youruser`、`Your Name` | 待替换的模板值 | 变量、占位字段 |
| 磁盘加密 | disk encryption | LUKS2、`cryptsetup` | 本项目使用 LUKS2 容器 | 硬盘加密（混用）、加密盘 |
| 逻辑卷 | logical volume (LV) | `lvcreate`、`root`/`swap` | LVM 逻辑卷（本项目磁盘只划分 EFI 与数据两个分区；数据分区先创建 LVM VG，再划分为 root / swap 两个 LV，`/home` 位于 `/` 下） | 分区（指 LV 时） |

## 书写规范

- 代码、命令、路径与选项名一律使用反引号，如 `scripts/install_cn.sh`、`programs.dms-shell`、`home.stateVersion`。
- 中文文档使用全角标点；英文文档使用半角标点，并以单个空格分隔句子。
- 组合表述统一为固定顺序：**DMS Shell / Noctalia Shell**、**Hyprland / Niri**、**GTK / Qt**。
- 版本号统一写作小写 `v` + 三段式，前两段是 NixOS 发布代、末两位是代内发布序号（占位形式 `vX.Y.Z`）。
- 仓库版本号与 NixOS 发布代绑定：`v26.05.NN` —— 前两段就是所锁定的发布代（当前 `26.05`），末两位是项目在这一代内的发布序号、补零两位。当前 `v26.05.05` ⇔ `nixos-26.05`，下一个版本是 `v26.05.06`；同一代内每打一个 tag 序号加一，切到 26.11 时代时从 `v26.11.01` 重新开始，改动按日期记入变更日志。
- 版本号不会指向空代：NixOS 按 5 月 / 11 月双轨发布，26.04 与 26.10 都不是发布代，因此第二段只会是 `26.05` / `26.11` 这类真实发布代 —— 旧规则时代的 `v0.1.4` / `v0.1.10` 空缺正是这条理由，而 `v0.1.1`–`v0.1.5` 是旧规则时代的 tag，按原样保留、不代表任何发布代。
- 上述规则的唯一事实来源是 [flake.nix](../flake.nix) 头部注释；各文档头通常只引用。若某个文档头确实把规则写全，中英两版的措辞与数字必须完全一致。
- 同义词只保留一个：指代本仓库提供的组件组合时使用「桌面套件」（desktop suite）；描述系统的桌面会话或环境本身时仍用「桌面环境」。
