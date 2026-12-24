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

全新机器（从 NixOS ISO 启动）推荐直接运行磁盘安装脚本。`setup-disk.sh` 挂载目标磁盘后把仓库克隆到 `/mnt/etc/nixos`（该目录已有 `.git` 时改为 `git pull --ff-only`），再以 `-y` 模式调用 `install.sh` 生成主机配置与 `hardware-configuration.nix`（`nixos-generate-config --root /mnt`），并对单主机做一次 `nix eval …toplevel.drvPath` 求值验证（120s 超时，失败/超时只告警、不阻断）。`nix flake check --no-build` 只在 `install.sh` 交互确认后才执行，不是必过步骤。仓库中的 `flake.lock` 已入库（对应 v0.1.0 固定版本），无需额外锁定。只需检查生成结果，然后执行 `nixos-install`：

```bash
# 脚本入库权限是 644（无执行位），必须用 bash 调用
sudo bash ./scripts/setup-disk.sh <disk> <hostname> <username>

# 脚本完成后，cd 到 /mnt/etc/nixos 执行安装
cd /mnt/etc/nixos
sudo nixos-install --flake .#<hostname>
```

未指定 `-T/-W/-S` 时，脚本会在交互终端中依次询问主机类型、窗口管理器与桌面 Shell（直接回车即采用默认值 `desktop`/`niri`/`noctalia`）；传入 `-y` 或 stdin 不是终端时直接采用默认值，不会阻塞等待。

已有 NixOS 系统时，可用 `install.sh` 生成主机配置：

**方法 1：使用 install.sh（推荐）**

```bash
# 克隆仓库
# 国内用户推荐使用 Gitee 镜像：
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git
# 国外用户使用 GitHub：
# git clone --depth 1 https://github.com/hl4w/nixfiles.git
cd nixfiles

# flake.lock 已入库（对应 v0.1.0 固定版本），无需刷新

# 运行安装脚本（交互模式下依次询问各配置项）
sudo bash ./scripts/install.sh
```

脚本的交互顺序是：用户名 → 主机名 → 初始登录密码（新建主机必填）→ flake 配置名称 → Git 用户名 → Git 邮箱 → 主机类型 → 窗口管理器 → 桌面 Shell → polkit 代理 → 配置摘要与 GPU 检测。脚本只写配置、**不部署**，最后要自己执行 `sudo nixos-rebuild switch --flake .#<hostname>`。

非交互模式必须把必需参数给全，例如 `sudo bash ./scripts/install.sh -y -U john -H my-desktop -Q 'your-password' -T desktop -W niri -S noctalia -P kde`（`-y` 只关闭提问：新建主机仍强制要求 `-Q`，缺 `-U/-H/-Q/-T/-W/-S` 任一个就报错退出；`-N` 可单独指定 flake 配置名称；完整选项见 `./scripts/install.sh -h`）。

**方法 2：手动安装**

1. 从 NixOS 安装介质启动
2. 分区磁盘
3. 挂载分区
4. 克隆此仓库
5. 生成硬件配置：`nixos-generate-config --show-hardware-config > hosts/your-host/hardware-configuration.nix`
6. 把新文件加入索引（flake 只读取已跟踪文件）：`git add hosts/your-host home/hosts/your-host.nix`
7. 运行：`sudo nixos-install --flake .#your-host`

### 如何添加新主机？

请参阅 `docs/architecture.md` 获取详细说明，或直接运行 `sudo bash ./scripts/install.sh`。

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

## 配置

### 添加 / 修改功能入口速查

想新增或修改某个功能？按下表查找对应的入口文件与选项：

| 你想做什么 | 改哪个文件 | 写什么 |
|-----------|-----------|--------|
| **加一个系统级包**（git、wget、curl 等所有用户共享的 CLI） | `modules/system/default.nix` | `system.packages = with pkgs; [ ... ];` |
| **加一个用户级 CLI**（btop、eza、ripgrep 等个人常用工具） | `home/common/cli.nix` | `home.packages = with pkgs; [ ... ];` |
| **加一个桌面 GUI 应用**（vlc、keepassxc、firefox 等） | `home/common/apps.nix` | `home.packages = with pkgs; [ ... ];` |
| **加一个开发工具 / LSP**（clangd、gopls、pyright 等） | `home/common/dev-lsp.nix` | `home.packages = with pkgs; [ ... ];` |
| **临时试用某个包**（不想改配置） | 直接在命令行运行 | `nix profile install nixpkgs#<包名>`，卸载用 `nix profile remove <index>` |
| **仅当前项目临时可用** | 直接在命令行运行 | `nix shell nixpkgs#<包>` —— 退出 shell 即消失 |
| **启用 Docker daemon** | 你的主机 `configuration.nix`（不是 `virtualisation.nix`） | `virtualisation.docker.enable = true;`，并把 `"docker"` 加入 `extraGroups` |
| **启用 Libvirt / 虚拟机管理器** | 你的主机 `configuration.nix` | `virtualisation.libvirtd.enable = true;` |
| **切换窗口管理器**（Hyprland ↔ Niri） | 你的主机 `configuration.nix` | `desktop.windowManager = "hyprland"` 或 `"niri"` |
| **切换桌面 Shell**（Noctalia ↔ DMS） | 你的主机 `configuration.nix` | `desktop.shell = "noctalia"` 或 `"dms"` |
| **加自定义字体** | `modules/system/fonts.nix` | `fonts.packages = with pkgs; [ ... ];` |
| **启用 Fcitx5 中文输入法** | 系统自动（默认已配好） | 在主机上设置 `desktop.enableInputMethod = true`（demo 也为 true，只是引擎采用最小档 `pinyin`） |
| **启用 NVIDIA 驱动** | 你的主机 `configuration.nix` | `hardware.nvidia.enable = true;`（默认 `mkDefault false`） |
| **启用蓝牙** | 系统自动（默认已配好） | `hardware/bluetooth.nix` 已 import，`services.bluetooth.enable = true` |
| **启用 WiFi** | 系统自动 | NetworkManager 默认已启用，插入 USB WiFi 网卡即可自动识别 |
| **启用打印机** | 你的主机 `configuration.nix` | `services.printing.enable = true;` |

> [!IMPORTANT]
> 任何配置改动完成后，都要执行：`sudo nixos-rebuild switch --flake .#<主机名>`

#### 包层级怎么选？

| 场景 | 层级 | 为什么 |
|------|------|--------|
| 所有用户都要用、随系统一起存续 | 系统级 `system.packages` | 跟随系统重建自动更新，不会丢失 |
| 只给自己用、换主机时不带走 | 用户级 `home.packages` | 轻量，由 `home-manager switch` 单独控制 |
| 快速试用，看是否合用 | `nix profile` | 无需提交 Git，用 `nix profile remove` 即可干净卸载 |
| 只有当前项目需要 | `nix shell` / `devShell` | 隔离不污染全局，退出 shell 即消失 |

#### Docker 启用详细步骤

Docker 默认关闭（会带来 ~200MB 额外依赖，Demo 精简版明确禁用）。**不要**修改 `modules/services/virtualisation.nix`——该文件里的 `mkDefault false` 就是给主机配置预留的覆盖点，应改你自己的主机配置：

```nix
# hosts/<你的主机>/configuration.nix
{ ... }:

{
  virtualisation.docker.enable = true;

  # 用户组：只有 docker 组的用户能操作 daemon
  users.users.yourname.extraGroups = [ "wheel" "docker" "networkmanager" "video" "audio" ];
}
```

Demo 主机（`hosts/demo/configuration.nix`）已经显式写了 `virtualisation.docker.enable = false;`，改成 `true` 即可。

**启用 Docker 后**：需重新登录（`exec su -l yourname`）或重启，`docker` 组成员身份才会生效。

#### 添加包代码示例

**系统级**（`modules/system/default.nix`）：

```nix
system.packages = with pkgs; [
  git wget curl tmux zsh vim nano
  # 新增：
  fzf fd ripgrep
];
```

**用户级**（`home/common/cli.nix` / `apps.nix`）：

```nix
home.packages = with pkgs; [
  fastfetch btop eza bat
  # 新增：
  tokei procs hyperfine
];
```

> [!TIP]
> 用户级包优先放在 `home/common/cli.nix` / `apps.nix`，不要放进系统级：重建更快、影响范围更小。

### 如何添加自定义字体？

字体由 `modules/system/fonts.nix` 在系统层统一管理：

```nix
fonts.packages = with pkgs; [
  noto-fonts-cjk-sans
  noto-fonts-cjk-serif
  noto-fonts-color-emoji
  source-han-sans-sc
  source-han-serif-sc
  wqy_microhei
  wqy_zenhei
  nerd-fonts.jetbrains-mono
  # 添加自定义字体：
  # fira-code
  # material-design-icons
];

# FontConfig  fallback 顺序
fonts.fontconfig.defaultFonts = {
  monospace = [ "JetBrainsMono Nerd Font" ];
  sans-serif = [ "Noto Sans CJK SC" ];
  serif = [ "Noto Serif CJK SC" ];
};
```

修改后执行 `sudo nixos-rebuild switch --flake .#<hostname>` 即可生效。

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

Lix 是 Nix 包管理器的高性能替代实现：

- **优势**：比原生 Nix 更快，尤其在求值（eval）与拉取（fetch）操作上，性能提升可达 2-3 倍
- **兼容性**：完全兼容 Nix 的所有功能（flakes、nix-command、nix-shell 等）
- **配置**：在 `modules/system/default.nix` 中通过 overlay 自动配置

验证安装：
```bash
nix --version
# 输出: nix (Lix, like Nix) 2.x.x
```

### 如何配置 Hyprland / Niri？

**Hyprland**：系统级启用位于 `modules/desktops/hyprland.nix`；按键绑定、窗口规则、gaps、动画等细节配置位于 `home/common/hyprland.nix`，采用 Lua 语法（`configType = "lua"`，由 Home Manager 生成 `~/.config/hypr/hyprland.lua`）。对应关系为：节配置写入 `settings.config`（渲染为 `hl.config({...})`）、按键写入 `settings.bind`（`hl.bind(...)` + `hl.dsp.*`）、窗口规则写入 `settings.window_rule`（`hl.window_rule(...)`）、配色写入 `home/common/theme-hyprland.nix`（`settings.config.decoration` 等，与前者深层合并）。

**Niri**：系统级启用位于 `modules/desktops/niri.nix`；按键绑定等细节配置位于 `home/common/niri.nix`。

完整快捷键列表见 `docs/shortcuts.md`。

### 如何配置 DMS Shell / Noctalia Shell？

两者都通过 NixOS 官方模块启用：

**DMS Shell**：`modules/desktops/shell-dms.nix` 使用 `programs.dms-shell.enable = true`；模块自带 `dms.service` systemd 用户单元，无需手动声明依赖或服务。

**Noctalia Shell**：`modules/desktops/shell-noctalia.nix` 使用 `programs.noctalia-shell.enable = true`；同时需确保 `services.upower.enable = true`（Noctalia v4 依赖）。

在主机配置中指定要用的 Shell（必填，无默认值）：

```nix
# hosts/<hostname>/configuration.nix
desktop.shell = "noctalia";  # 必填；也可 "dms"
```

### 如何配置输入法（中文）？

输入法引擎分两档：**WowType**（默认档，整句拼音，fcitx5 addon，来自 flake 输入 `wowtype`）和 **pinyin**（最小档，只使用 `fcitx5-chinese-addons` 自带的拼音引擎，demo 主机采用这一档）。默认引擎与输入法列表完全由声明式配置生成，rebuild 后自动生效，**无需手动执行任何命令**。

#### 两层配置分工

| 层 | 模块文件 | 负责什么 |
|---|---|---|
| **系统级** | `modules/input-method/default.nix` | 安装 fcitx5 框架与拼音引擎；`enableInputMethod`（默认开启）+ `inputMethodEngine`（`wowtype` / `pinyin`）；wowtype 档额外安装 WowType addon 与 catppuccin-fcitx5 主题。fcitx5 内核、GTK/Qt IM 模块、fcitx5-configtool 由 nixpkgs 的 `fcitx5-with-addons` 包装统一提供 |
| **用户级 (HM)** | `home/common/input-method.nix` | 写入 `~/.config/fcitx5/profile`（WowType 为默认引擎）与 `~/.config/fcitx5/conf/classicui.conf`（Catppuccin 主题）；仅为 wowtype 档导入，pinyin 档的 profile 写入系统级 `/etc/xdg/fcitx5/profile` |

#### 主机开关

- 默认开启，使用完整档（`desktop.enableInputMethod = true`、`desktop.inputMethodEngine = "wowtype"`）
- Demo 主机开启，但采用最小档（`inputMethodEngine = "pinyin"`：不安装 WowType 模型 / 主题 / 配置工具）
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

本配置包含一套基于 `pywal` 的壁纸自动取色系统：

```bash
# 设置指定壁纸并应用颜色（-s 必须带壁纸名称或路径）
wp-color -s my-wallpaper.png

# 从 ~/Pictures/Wallpapers/ 随机选择壁纸并取色（等价于 wp-color -d）
wp-random

# 应用当前配色（不更换壁纸，不重新取色）
wp-color -a

# 列出可用壁纸 / 查看当前配色
wp-color -l
wp-color -c
```

颜色会自动从壁纸中提取，并应用到终端（alacritty、kitty、foot）、Starship 提示符和 Neovim。（DMS Shell / Noctalia Shell 各自从壁纸取色，不读取 `~/.cache/wal`）

**自动监听器**：壁纸变化时自动取色（`home/common/wallpaper-watcher.nix` 中的 systemd 用户服务），可通过 `systemctl --user status wallpaper-watcher` 查看状态。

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

统一主题支持按时间自动切换日夜主题：

```bash
# 根据时间自动切换（浅色：6:00-18:00，深色：其他时间）
theme-auto

# 手动切换到深色主题
theme-dark

# 手动切换到浅色主题
theme-light
```

**切换时间配置**（`hosts/<hostname>/configuration.nix`）：

```nix
desktop.unified-theme = {
  themeMode = "auto";    // dark / light / auto
  dayStart = 6;          // 白天开始时间（小时）
  nightStart = 18;       // 夜晚开始时间（小时）
};
```

### 如何配置中国镜像？

镜像在 `flake.nix`（nixConfig）与 `modules/system/default.nix`（nix.settings）中配置：

```nix
substituters = [
  "https://mirrors.ustc.edu.cn/nix-channels/store"  // 中科大（推荐）
  "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"  // 清华
  "https://mirrors.bfsu.edu.cn/nix-channels/store"  // 北外
  "https://cache.nixos.org"  // 官方（备用）
];
```

### 如何让 Live ISO 首次 rebuild 速度更快？

首次 rebuild 时，系统会按优先级从 `nixConfig.substituters` 定义的缓存源拉取二进制包：

```nix
substituters = [
  "https://mirrors.ustc.edu.cn/nix-channels/store"  // 中科大（推荐）
  "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"  // 清华
  "https://mirrors.bfsu.edu.cn/nix-channels/store"  // 北外
  "https://cache.nixos.org"  // 官方（备用）
];
trusted-public-keys = [
  "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
  "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
];
```

在 Live ISO 上首次 rebuild 前，`/etc/nix/nix.conf` 还不存在，daemon 会从 flake 的 `nixConfig` 读取 substituters 和 experimental-features（非 restricted，可以下发）。系统部署完成后，`modules/system/default.nix` 的 `nix.settings` 会声明式写入最终配置，覆盖 daemon 级的临时值。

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

本仓库的 `scripts/install.sh` 与 `scripts/update.sh` 已在内部自动带上该参数；模块 `modules/system/default.nix` 也已为安装后的系统启用 flakes。

### 提示 Path '...' in the repository is not tracked by Git

Nix 对 **git 仓库**中的 flake 只读取「已被 Git 跟踪」的文件（`.git` 之外的未跟踪文件会被忽略），因此新建的主机配置必须加入索引：

```bash
git add hosts/<hostname> home/hosts/<hostname>.nix
git status          # 确认文件处于 staged / to be committed
```

若单独生成硬件配置，也要一并加入：`git add hosts/<hostname>/hardware-configuration.nix`。仓库中的 `scripts/install.sh` 已在生成配置后自动执行 `git add`，手动部署时需要自己执行。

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
// 正确
qt6Packages.qtwayland
kdePackages.polkit-kde-agent-1
qt6Packages.fcitx5-configtool
qt6Packages.fcitx5-chinese-addons

// 错误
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
echo $GTK_IM_MODULE   // 应为 fcitx
echo $QT_IM_MODULE    // 应为 fcitx
```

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
./scripts/update.sh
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
./scripts/update.sh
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
./scripts/clean.sh -a
```
