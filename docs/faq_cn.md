# HL4W FAQ

## 通用

### 这是什么配置？

HL4W 是一个 NixOS 配置仓库，通过 Nix Flakes 与 Home Manager 在多台机器上统一管理系统配置与用户配置。它支持 Hyprland 和 Niri 两种窗口管理器，并且只提供 Wayland 会话。

### 为什么使用 Flakes？

Flakes 提供可重现的构建、更可靠的依赖管理，以及更清晰的 Nix 配置结构。

### 支持哪些窗口管理器？

- **Hyprland**：动态平铺窗口管理器，采用 Lua 配置（Hyprland 0.55+ 官方格式，`configType = "lua"`，生成 `~/.config/hypr/hyprland.lua`）
- **Niri**：现代可滚动平铺窗口管理器，推荐用于笔记本电脑

### 有哪些桌面 Shell 可用？

- **DMS Shell**：轻量级桌面 Shell（模块 `programs.dms-shell`，配置在 `shell-dms.nix`）
- **Noctalia Shell**：现代化桌面集成 Shell（配置在 `shell-noctalia.nix`）

两者都是 Wayland Shell，需在主机配置中通过 `desktop.shell` 选项指定（必填，无默认值）：

```nix
desktop.shell = "noctalia";  # 必填；也可 "dms"
```

## 安装

### 如何使用此配置安装 NixOS？

两条路径都只**生成配置**，最后一步（装系统 / 部署）要自己敲；完整前置条件、参数表、装完自查与分诊见 [快速上手](getting-started_cn.md)。

```bash
# 全新机器（从 NixOS ISO 启动）：分区 + 挂载 + 克隆 + 生成配置，权限 644 所以用 bash
sudo bash ./scripts/setup-disk_cn.sh <disk> <hostname> <username>
cd /mnt/etc/nixos && sudo nixos-install --flake .#<hostname>

# 已有 NixOS：克隆后只生成主机配置（交互 11 项，新建主机的初始登录密码必填）
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git ~/nixfiles && cd ~/nixfiles
sudo bash ./scripts/install_cn.sh
sudo nixos-rebuild switch --flake .#<hostname>
```

要点：`-T/-W/-S` 省略时交互询问（回车即 `desktop`/`niri`/`noctalia`）；`-y` 只关闭提问，新建主机仍需 `-Q`（示例：`sudo bash ./scripts/install_cn.sh -y -U john -H my-desktop -Q 'pw' -T desktop -W niri -S noctalia -P kde`）。对**已存在**的主机重跑时会逐项重新询问（窗口管理器 / 桌面 Shell / polkit / 目标语言 / 时区），默认值取 `hosts/<主机名>/configuration.nix` 里的现值：直接回车即保留，只有改动过的项才会被 patch 写回该文件；`-y` 在更新模式下沿用现值、不修改配置。主机类型由 imports 推导，只展示不修改，要改类型请用 `--reconfigure`（或 `-T`）。`setup-disk_cn.sh` 内部以 `-y` 调 `install_cn.sh` 并做一次 `nix eval …toplevel.drvPath` 验证（120s 超时，只告警）；`nix flake check --no-build` 仅在交互确认后跑。`flake.lock` 已入库，无需刷新。

不用脚本手动新建主机：按 [主机模板](../templates/host-template/configuration.nix) 建文件，别漏 `password` 字段，并 `git add hosts/<host> home/hosts/<host>.nix`（flake 只读已跟踪文件）。

### 如何添加新主机？

请参阅 `docs/architecture_cn.md` 获取详细说明，或直接运行 `sudo bash ./scripts/install_cn.sh`。

### 如何重建 flake.lock？

flake.lock 锁定所有输入的版本（nixpkgs、home-manager、wowtype 等）。遇到以下情况时需要重建：

- 修改了 flake.nix 的 inputs 列表
- 想更新某个输入到最新版本

```bash
# 全部更新
nix flake update

# 只更新特定输入
nix flake update nixpkgs
nix flake update home-manager

# 更新后验证
nix flake check --no-build
```

### 如何定制 shell？

改所有主机共用的 Shell 设置：编辑 `home/common/shell.nix`；只改某台主机：在 `home/hosts/` 下加覆盖。

## 配置

### 添加软件、后台服务或换默认编辑器？

按任务分类的步骤（加 CLI 工具、加 GUI 应用、加后台服务、换默认编辑器、只给某台主机加）见[定制指南](customize_cn.md)，每节都标了要改的文件与行号。

- 只试一下：`nix shell nixpkgs#<包>`（退出即消失）或 `nix profile install nixpkgs#<包>`（卸载用 `nix profile remove <index>`）
- 改完生效：`sudo nixos-rebuild switch --flake .#<主机名>`——本仓库没有单独的 `home-manager switch`

### 如何添加自定义字体？

字体在系统层统一管理：往 `modules/system/fonts.nix` 的 `fonts.packages` 里加包名，改完重建即可。

完整字体清单、FontConfig fallback 与 WPS 别名映射见 [架构：字体配置](architecture_cn.md#字体配置)。精简主机可设 `fonts.minimal = true` 只装 Noto CJK + Emoji + Nerd Font——此时往 `fullPackages` 加包不会生效。

### CLI 工具速查

本项目预装的现代化 CLI 工具（均在 `home/common/cli.nix` 中配置）：

| 工具 | 用途 | 常用命令 |
|------|------|----------|
| `eza` | ls 替代品 | `eza -la`、`eza --tree=2` |
| `bat` | cat 替代品（语法高亮） | `bat file.md`、`bat --paging=never` |
| `fd` | 快速文件查找 | `fd pattern`、`fd -e rs` |
| `rg` | 快速内容搜索 | `rg keyword`、`rg -t python` |
| `fzf` | 模糊搜索 | `fzf`（Ctrl+R 历史搜索、Ctrl+T 文件搜索） |
| `yazi` | 终端文件管理器 | `yazi`（Ctrl+G 打开 shell + zoxide） |
| `zoxide` | 智能目录导航 | `z keyword`、`zi`（交互式）、`z -`（上一个） |
| `dust` | 磁盘使用分析 | `dust`、`dust -X`（按大小排序） |
| `duf` | 磁盘空间查看 | `duf`、`duf /dev/nvme0n1` |
| `tokei` | 代码统计 | `tokei`、`tokei --types Rust,Go` |
| `hyperfine` | 命令性能测试 | `hyperfine "ls" "eza"`、`hyperfine --runs 10 cmd` |
| `procs` | 增强版 ps | `procs`、`procs --tree`、`procs firefox` |
| `starship` | 跨 Shell 提示符 | 自动加载，配置在 `~/.config/starship.toml` |

### 什么是 Lix？

本仓库用 Lix 替换原生 Nix（求值与拉取更快，兼容 flakes / nix-command），通过 `nix.package` 与 overlay 接入；`nix --version` 输出含 `(Lix, like Nix)` 即为生效。

细节与验证方式见 [架构：Lix 高性能 Nix 实现](architecture_cn.md#lix-高性能-nix-实现)。

### 如何配置 Hyprland / Niri？

系统级启用分别在 `modules/desktops/{hyprland,niri}.nix`，细节配置在 `home/common/{hyprland,niri}.nix`（Hyprland 走 Lua：`settings.config` / `settings.bind` / `settings.window_rule`，配色在 `theme-hyprland.nix`）。切换用 `desktop.windowManager = "niri"` 或 `"hyprland"`；选项派生与模块边界见 [架构：桌面配置模块](architecture_cn.md#桌面配置模块)，按键见 [快捷键参考](shortcuts_cn.md)。

鼠标跟随聚焦默认关闭（`niri.focusFollowsMouse = false` / `hyprland.followMouse = 0`），`install_cn.sh` 生成的主机不会打开它；锁屏键（`Mod + Escape` / `Super + Escape`）与 rofi 电源菜单的锁屏项都取 `desktop.lockCommand`。这两项的改法见[定制指南第 6 节](customize_cn.md)。

### 如何配置 DMS Shell / Noctalia Shell？

`modules/desktops/shell-{dms,noctalia}.nix` 分别用 `programs.dms-shell.enable` / `programs.noctalia-shell.enable` 启用；Noctalia 另需 `services.upower.enable = true`。在主机配置里二选一（必填、无默认值）：`desktop.shell = "noctalia";` 或 `"dms"`。

### 如何配置输入法（中文）？

输入法引擎分两档：**WowType**（默认档，整句拼音，fcitx5 addon，来自 flake 输入 `wowtype`）和 **pinyin**（最小档，只使用 `fcitx5-chinese-addons` 自带的拼音引擎）。两档都只在输入法开启时安装，即 `nixfiles.locale = "zh_CN"` 时。默认引擎与输入法列表完全由声明式配置生成，rebuild 后自动生效，**无需手动执行任何命令**。

#### 两层配置分工

| 层 | 模块文件 | 负责什么 |
|---|---|---|
| **系统级** | `modules/input-method/default.nix` | 安装 fcitx5 框架与拼音引擎；`enableInputMethod`（默认跟随 `nixfiles.locale`：`zh_CN` 为 `true`、`en_US` 为 `false`）+ `inputMethodEngine`（`wowtype` / `pinyin`）；wowtype 档额外安装 WowType addon 与 catppuccin-fcitx5 主题。fcitx5 内核、GTK/Qt IM 模块、fcitx5-configtool 由 nixpkgs 的 `fcitx5-with-addons` 包装统一提供 |
| **用户级 (HM)** | `home/common/input-method.nix` | 写入 `~/.config/fcitx5/profile`（WowType 为默认引擎）与 `~/.config/fcitx5/conf/classicui.conf`（Catppuccin 主题）；自身用 `lib.mkIf osConfig.desktop.enableInputMethod` 跟随系统开关，系统层关闭时不落盘。pinyin 档的 profile 写入系统级 `/etc/xdg/fcitx5/profile` |

#### 主机开关

- **默认跟随系统语言**：`nixfiles.locale = "zh_CN"` → 开启并使用完整档（`desktop.enableInputMethod = true`、`desktop.inputMethodEngine = "wowtype"`）；`"en_US"` → 关闭（英文桌面机不需要 fcitx5，省掉内核 + IM 模块 + configtool 的闭包）
- 「英文界面 + 中文输入」：`nixfiles.locale = "en_US"` 同时显式写 `desktop.enableInputMethod = true`，字体模块会自动补 CJK 字体
- Demo 主机关闭 —— 它沿用 `en_US` 默认值，因此没有 fcitx5、也不装 CJK 字体（安装量最小）。想在那台机器上体验中文输入，加 `nixfiles.locale = "zh_CN";`（要最小档再补 `desktop.inputMethodEngine = "pinyin";`）
- 想彻底关闭：在 `hosts/<你的主机>/configuration.nix` 里写 `desktop.enableInputMethod = false`
- fcitx5 进程由 niri 的 `spawn-at-startup` 拉起（由 `home/common/niri-config.nix` 生成），不依赖 XDG autostart

#### 默认配置内容（已声明式写入）

```ini
# ~/.config/fcitx5/profile — WowType 为默认引擎
[GroupOrder]
0=Default

[Groups/0]
Name=Default
Default Layout=us
DefaultIM=wowtype          ← WowType 设为默认

[Groups/0/Items/0]
Name=keyboard-us

[Groups/0/Items/1]
Name=wowtype               ← 加入输入法列表
```

```ini
# ~/.config/fcitx5/conf/classicui.conf — 深色 Catppuccin
[ClassicUI]
Theme=catppuccin-mocha-mauve
```

#### 切换 Catppuccin 主题

只需修改 `home/common/input-method.nix` 中的一行：

```nix
# 格式: catppuccin-{flavor}-{accent}
# flavor: latte (浅) / frappe / macchiato / mocha (最深)
# accent: mauve / rosewater / pink / flamingo / red / peach / yellow /
#         green / teal / sky / sapphire / blue / lavender

i18n.inputMethod.fcitx5.settings.addons.classicui.globalSection.Theme =
  "catppuccin-macchiato-teal";   # ← 改这里
```

#### Wayland 下 classicui 不自动加载（设计如此）

在 Wayland 下，fcitx5 默认使用 `waylandim` 提供的合成器原生弹出层，不经过 classicui；因此 `classicui.conf` 里的主题只有在 `fcitx5-configtool` 中**手动**启用 classicui 时才会生效。主题配置已经准备好，随时可用。

#### 验证 WowType 是否生效

```bash
# 1. 确认 fcitx5 已运行
fcitx5 -v

# 2. 确认 WowType 引擎已安装
wowtype-check

# 3. 确认默认引擎是 WowType（声明式写入的 profile）
cat ~/.config/fcitx5/profile | grep DefaultIM
# 应输出: DefaultIM=wowtype

# 4. 确认 addon 文件存在
ls /nix/store/$(nix-store -q $(command -v fcitx5) | sed 's|bin/fcitx5||')/share/fcitx5/inputmethod/wowtype.conf

# 5. 快捷键
# Ctrl+Space  —— 切换中英文
# Ctrl+Shift+Space —— 切换 Fcitx5 / 英文键盘
# Ctrl+Shift+H —— 候选上翻
# Ctrl+Shift+L —— 候选下翻
```

#### 如果 fcitx5 没启动？

HM 的 `i18n.inputMethod.fcitx5` 模块自带 systemd 用户服务，rebuild 后应会自动启动：

```bash
systemctl --user status fcitx5-daemon
systemctl --user restart fcitx5-daemon
```

### 如何使用壁纸自动取色功能？

```bash
wp-color -s my-wallpaper.png   # 设置指定壁纸并取色（必须带名称或路径）
wp-random                      # 从 ~/Pictures/Wallpapers 随机选一张
wp-color -a                    # 只重新应用当前配色
wp-color -l                    # 列出可用壁纸
wp-color -c                    # 查看当前配色
```

颜色会应用到终端、Starship 与 Neovim（DMS / Noctalia 自己从壁纸取色，不读 `~/.cache/wal`）；壁纸变化时 `wallpaper-watcher` 用户服务自动重新取色。机制见 [架构：壁纸自动取色系统](architecture_cn.md#壁纸自动取色系统)。

### 壁纸颜色不生效？

请逐项确认：
- `pywal` 已安装（包含在 `modules/desktops/unified-theme.nix` 中）
- 壁纸目录存在：`~/Pictures/Wallpapers`（首次登录时自动创建）
- 颜色已在 Shell 中加载：`source ~/.cache/wal/colors.sh`
- 壁纸监听器服务正在运行：`systemctl --user status wallpaper-watcher`
- 必要时运行 `wal -R` 手动重新生成模板

### SDDM 登录背景为什么不是每次登录都换？

它**每次开机**随机选一张（需主机开启 `desktop.sddm.rotateBackground = true`）：

- 家目录保持 `0700`，sddm 用户无法遍历，因此开机时 `sddm-wallpaper-sync`（以 root 运行）先把 `~/Pictures/Wallpapers/` 里的图片同步到 `/var/lib/sddm-wallpapers/`（`0755`，greeter 可读）。同步采用暂存目录（staging）加原子替换；**源目录为空或不存在时保留旧副本**并正常退出
- 随后 `sddm-wallpaper-pick` 从副本目录中随机挑一张，原子替换符号链接 `/run/sddm-wallpaper/current`，主题的 `Background` 指向该链接（主题本身只支持单张图片，且 `theme.conf.user` 位于只读 store 中，只能替换它指向的文件）
- 边界情况：同一次启动内**注销返回登录界面不会换图**（greeter 已加载图片）；多显示器显示**同一张图**；增删图片无需 rebuild，但要到**下一次开机**才生效

排查：

```bash
systemctl status sddm-wallpaper-sync sddm-wallpaper-pick
readlink -f /run/sddm-wallpaper/current     # 本次选中的图
ls /var/lib/sddm-wallpapers                 # 同步出来的副本
```

### 如何使用日夜主题切换？

```bash
theme-auto    # 按时间自动切换（浅色 6:00-18:00，其余深色）
theme-dark    # 手动深色
theme-light   # 手动浅色
```

```nix
# hosts/<hostname>/configuration.nix
desktop.unified-theme = { themeMode = "auto"; dayStart = 6; nightStart = 18; };
```

### 如何配置中国镜像？

镜像源清单只在一处维护：Nix 侧是 `lib/cache.nix`，安装期 shell 侧是对应的 `scripts/lib/nix-cache_cn.sh`（两者必须同步）。生效条件见 [架构：中国镜像配置](architecture_cn.md#中国镜像配置)——部署后真正生效的是 `/etc/nix/nix.conf`（由 `modules/system/default.nix` 的 `nix.settings` 写入），安装期由 `scripts/setup-disk{,_cn}.sh` 在 clone 仓库之后 source `scripts/lib/nix-cache_cn.sh` 写入 Live 环境的同名文件；`flake.nix` 的 `nixConfig` 里**不再**声明缓存源（它不能引用 `import` 出来的 thunk，会报 `is a thunk`，写字面量又会多出一份需要手工同步的副本）。检查当前值：`nix show-config | grep substituters`。

### 如何让 Live ISO 首次 rebuild 速度更快？

首次 rebuild 时，系统按顺序从 `lib/cache.nix` 的 `substitutersCN` 拉取二进制包（海外档另见 `substitutersGlobal`）：

```nix
substitutersCN = [
  "https://mirrors.ustc.edu.cn/nix-channels/store"  # 中科大（推荐）
  "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"  # 清华
  "https://cache.nixos.org"  # 官方（备用）
];
trusted-public-keys = [
  "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
  "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
];
```

安装期的下载源由 `scripts/lib/nix-cache_cn.sh` 写入 Live 环境的 `/etc/nix/nix.conf`（在 clone 仓库之后、`install_cn.sh` 之前）；系统部署完成后，`modules/system/default.nix` 的 `nix.settings` 声明式接管最终配置。镜像不可达时的等待上限由 `nix.settings.connect-timeout = 10` 决定——Lix 的默认值是 `0`（无限等待），不设它时一个被墙的镜像会让 nix 长时间卡住而不是快速跳过。

如果 rebuild 非常慢（例如下载 WowType 等 GitHub 包），可以手动在 Live ISO 上写入 `/etc/nix/nix.conf`，加入自定义镜像：

```bash
sudo mkdir -p /etc/nix
sudo tee /etc/nix/nix.conf << 'EOF'
substituters = https://your-mirror.example.com https://mirrors.ustc.edu.cn/nix-channels/store https://cache.nixos.org
trusted-public-keys = your-mirror-signing-key cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
experimental-features = nix-command flakes
EOF
sudo nix daemon
```

## 故障排除

### 提示 experimental Nix feature 'nix-command' is disabled

说明当前环境（安装介质 ISO 或未启用 flakes 的旧系统）尚未开启实验性特性。有以下三种处理方式：

```bash
# 方式一：单条命令临时启用（nix 命令通用）
nix --extra-experimental-features "nix-command flakes" flake lock

# 方式二：本次会话临时启用（之后的 nix / nixos-install 都生效）
export NIX_CONFIG='experimental-features = nix-command flakes'
sudo NIX_CONFIG='experimental-features = nix-command flakes' nixos-install --flake .#<hostname>

# 方式三：系统级永久启用（安装完成后写入 configuration.nix）
nix.settings.experimental-features = [ "nix-command" "flakes" ];
```

本仓库的 `scripts/install_cn.sh` 与 `scripts/update_cn.sh` 已在内部自动带上该参数；模块 `modules/system/default.nix` 也已为安装后的系统启用 flakes。

### 提示 Path '...' in the repository is not tracked by Git

Nix 对 **git 仓库**中的 flake 只读取「已被 Git 跟踪」的文件（`.git` 之外的未跟踪文件会被忽略），因此新建的主机配置必须加入索引：

```bash
git add hosts/<hostname> home/hosts/<hostname>.nix
git status          # 确认文件处于 staged / to be committed
```

若单独生成硬件配置，也要一并加入：`git add hosts/<hostname>/hardware-configuration.nix`。仓库中的 `scripts/install_cn.sh` 已在生成配置后自动执行 `git add`，手动部署时需要自己执行。

### Flake 构建失败

请根据错误消息排查缺失的依赖或语法错误，也可用以下命令定位问题：

```bash
# 快速求值检查（不编译）
nix flake check --no-build

# 查看完整错误栈
nix flake check --no-build 2>&1 | tail -50

# 测试构建单个主机
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
```

### Home Manager 切换失败

```bash
# 查看详细错误
sudo nixos-rebuild switch --flake .#<hostname> 2>&1 | tail -30

# 启用 verbose 模式
sudo nixos-rebuild switch --flake .#<hostname> --verbose
```

### 执行 home-manager switch 报错 does not provide attribute 'homeConfigurations."user@host".activationPackage'

本项目将 Home Manager 作为 NixOS 模块集成：`flake.nix` 只导出 `nixosConfigurations`，不导出 `homeConfigurations`，因此 `home-manager switch --flake .#<username>@<hostname>` 找不到对应的输出。

正确做法是重建系统，用户配置（`home/`）会随系统一并激活：

```bash
sudo nixos-rebuild switch --flake .#<hostname>
```

在本项目中，`home-manager` 命令仅用于查询，例如 `home-manager --version`、`home-manager generations`、`home-manager news`。如需采用 Home Manager 独立管理模式，需要在 `flake.nix` 中额外导出 `homeConfigurations`，本项目未采用该方式。

### 缺少硬件驱动

检查 `hardware-configuration.nix` 里的 `kernelModules` 与固件是否齐全，并对照 [硬件兼容性](hardware-compatibility_cn.md)。换过机器就重新生成：

```bash
sudo nixos-generate-config --show-hardware-config > hosts/<host>/hardware-configuration.nix
```

### 权限被拒绝（permission denied）

先确认用户在 `wheel` 组（`id` 输出里有 `wheel`），`sudo bash ./scripts/...` 才提得动分区与安装。若报错来自 git，多半是 `sudo` 跑过安装脚本、仓库文件变成 root 属主，用 `sudo chown -R "$USER" ~/nixfiles` 修回。

### Hyprland 无法启动

请确认：
- 图形驱动已正确安装
- `xdg-desktop-portal-hyprland` 在系统包中
- SDDM 以 Wayland 模式运行
- 日志位于 `~/.local/share/hyprland/`
- 验证配置语法：`hyprctl config -h`（Hyprland 0.55+）
- Lua 配置报 `unknown config key` / `invalid color`：删除该键（0.55 已移除），或改用十六进制颜色 `rgb(rrggbb)` / `rgba(rrggbbaa)`

### Niri 无法启动

请确认：
- Wayland 会话已正确配置
- SDDM 使用正确的会话文件
- `xdg-desktop-portal-niri` 已安装

### 没有声音

请检查：
- PipeWire 状态：`systemctl --user status pipewire pipewire-pulse`
- 选择正确的音频设备：`wpctl status`
- 用户在 `audio` 组中：`id | grep -o 'audio'`

### SDDM 无法启动

请检查：
- 显示管理器已启用：`services.displayManager.sddm.enable = true`
- Wayland 模式已启用：`services.displayManager.sddm.wayland.enable = true`
- 图形驱动已正确配置
- `qt6Packages.qtwayland` 已安装

### kdePackages/qt6Packages 包未找到

在 NixOS 中，部分 Qt 包需要特定前缀：

```nix
# 正确
qt6Packages.qtwayland
kdePackages.polkit-kde-agent-1
qt6Packages.fcitx5-configtool
qt6Packages.fcitx5-chinese-addons

# 错误
qtwayland
polkit-kde-agent
fcitx5-configtool
fcitx5-chinese-addons
```

### Fcitx5 无法切换到中文

```bash
# 1. 验证 fcitx5 正在运行
fcitx5 -d

# 2. 检查 WowType 引擎
wowtype-check
fcitx5-diagnose

# 3. 确认环境变量（SDDM 启动器应自动设置）
echo $GTK_IM_MODULE   # 应为 fcitx
echo $QT_IM_MODULE    # 应为 fcitx
```

### 控制台（tty）为什么显示不了中文

Ctrl+Alt+F2 那层文本控制台里中文是空白/方块，这是**预期行为**，不是配置漏了：virtual console 用 PSF 位图字体，**没有 fontconfig 那样的按字符回落（fallback）机制**——一个 PSF 必须自带它要显示的每个字形。而 nixpkgs 没有开箱可用的中文 PSF：

- `pkgs.unifont`（GNU Unifont，覆盖 BMP 含 CJK）只安装 `share/fonts`（pcf / otf / bdf），**不提供 consolefonts**
- `pkgs/uni-vga` 确实产出 `share/consolefonts/u_vga16.psf.gz`，但它是用拉丁/西里尔字形映射（`bdf2psf -s UniCyrX.sfm`）生成的，不含 CJK 区

真要在 tty 显示中文只能自建派生（用 `unifont` 的 BDF + 自带 CJK 的 sfm 走 `bdf2psf`，再挂 `console.packages` 并把 `console.font` 指向生成的文件），上万个 16×16 字形换来的可读性并不划算，因此本仓库**有意不做**：`console.font` 固定为拉丁字体的 `Lat2-Terminus16`，与 `nixfiles.locale` 无关。中文请用图形会话（SDDM 登录后的 Wayland 桌面）。

### 二进制下载速度慢

请确认已在 `flake.nix` 和 `modules/system/default.nix` 中配置了中国镜像。可用以下命令检查：

```bash
nix show-config | grep substituters
```

## 性能

### 如何优化性能？

- 桌面机器启用 `powerManagement.cpuFreqGovernor = "performance"`
- 通过 `boot.kernelParams` 做硬件相关的优化
- 按 CPU 核心数设置 `nix.settings.max-jobs`
- 启用 `nix.settings.auto-optimise-store = true`

## 安全

### 如何管理密钥？

仓库预留了 `secrets/` 目录用于存放加密密钥，但当前默认配置尚未集成 agenix 模块。如需使用，请先按 `secrets/README.md` 将 agenix 加入 flake 输入与主机配置。

### 如何启用防火墙？

防火墙在 `modules/services/security.nix` 中默认启用，可按需添加允许的端口。

### 如何配置 UEFI 启动？

UEFI 启动与 systemd-boot 在 `modules/boot/default.nix` 中配置：
- 默认保留 3 个启动项
- 使用 systemd-boot 而非 GRUB

## 更新

### 如何更新系统？

```bash
# 更新系统配置（修改 modules/ 后使用）
sudo nixos-rebuild switch --flake .#<hostname>

# 更新 Home Manager 用户配置（修改 home/ 后使用；Home Manager 作为 NixOS 模块，随系统重建生效）
sudo nixos-rebuild switch --flake .#<hostname>

# 更新 flake 输入（升级 nixpkgs 等依赖版本）
nix flake update

# 一键完成 flake update + 系统重建
./scripts/update_cn.sh
```

### 修改模块后如何应用更改？

**修改系统模块** (`modules/` 目录)：
```bash
sudo nixos-rebuild switch --flake .#<hostname>
```

**修改用户配置** (`home/` 目录，随系统重建生效)：
```bash
sudo nixos-rebuild switch --flake .#<hostname>
```

**同时更新系统和用户配置**：
```bash
./scripts/update_cn.sh
```

### 如何在部署前验证配置？

```bash
# 检查配置语法（快速，不编译）
nix flake check --no-build

# 完整测试构建（不部署）
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel

# 预览将发生哪些变更
nixos-rebuild dry-activate --flake .#<hostname>
```

### 更新后如何回滚？

```bash
# 查看系统代
sudo nixos-rebuild list-generations

# 回滚到上一个系统代
sudo nixos-rebuild switch --rollback

# 指定回滚到某个系统代
sudo nixos-rebuild switch --generation <number>

# 用户配置（home/）随系统代一起回滚，无需单独执行 Home Manager 回滚
# 查看 Home Manager 代（只读）: home-manager generations
```

### 如何清理旧系统代？

```bash
# 清理用户代
nix-collect-garbage -d

# 清理系统代
sudo nix-collect-garbage -d

# 使用清理脚本（-a 全部、-s 仅 Nix store、-g 仅旧系统代）
./scripts/clean_cn.sh -a
```
