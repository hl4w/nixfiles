# HL4W FAQ

## 通用

### 这是什么配置？

HL4W 是一个 NixOS 配置仓库，使用 Nix Flakes 和 Home Manager 在多台机器上管理系统和用户配置。它支持 Hyprland 和 Niri 窗口管理器，仅使用 Wayland 显示。

### 为什么使用 Flakes？

Flakes 提供可重现的构建、更好的依赖管理，以及更清晰的 Nix 配置结构。

### 支持哪些窗口管理器？

- **Hyprland**: 动态平铺窗口管理器，使用 Lua 配置（Hyprland 0.55+ 官方格式，`configType = "lua"`，生成 `~/.config/hypr/hyprland.lua`）
- **Niri**: 现代可滚动平铺窗口管理器，推荐用于笔记本电脑

### 有哪些桌面 Shell 可用？

- **DMS Shell**: 轻量级桌面 Shell（模块：`programs.dms-shell`，配置在 `shell-dms.nix`）
- **Noctalia Shell**: 现代化桌面集成 Shell（模块：`shell-noctalia.nix`）

两者均为 Wayland Shell，在主机配置中通过 `desktop.shell` 选项选择：

```nix
desktop.shell = "dms";     // 或 "noctalia"
```

## 安装

### 如何使用此配置安装 NixOS？

全新机器（从 NixOS ISO 启动）推荐运行磁盘安装脚本。`setup-disk.sh` 会在挂载目标磁盘后自动克隆仓库到 `/mnt/etc/nixos`，并以 `-y` 模式调用 `install.sh` 生成主机配置、`nix flake check` 验证语法、`nixos-generate-config --root /mnt` 生成硬件配置。仓库 `flake.lock` 已入库（对应 v0.1.0 固定版本），无需额外锁定。用户只需检查后执行 `nixos-install`：

```bash
# 已 clone 仓库时直接运行（脚本内部会再克隆到 /mnt/etc/nixos，覆盖旧仓库）
sudo ./scripts/setup-disk.sh <disk> <hostname> <username>

# 脚本完成后，cd 到 /mnt/etc/nixos 执行安装
cd /mnt/etc/nixos
sudo nixos-install --flake .#<hostname>
```

省略 `-T/-W/-S` 时，脚本会在交互终端中提示选择主机类型、窗口管理器与桌面 Shell（直接回车使用默认值 `desktop`/`niri`/`noctalia`）；使用 `-y` 或 stdin 非终端时直接采用默认值，不会阻塞。

已有 NixOS 系统时使用 `install.sh` 生成主机配置：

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
chmod +x scripts/install.sh
./scripts/install.sh
```

脚本将引导您完成：
1. 输入用户名、主机名、Git 信息
2. 选择主机类型（Desktop/Laptop/Server）
3. 选择窗口管理器（Hyprland/Niri）
4. 选择桌面 Shell（DMS Shell / Noctalia Shell）
5. 选择 polkit 代理（KDE/Hyprland）
6. 生成硬件配置并部署

非交互模式可传入参数，例如 `./scripts/install.sh -y -U john -H my-desktop -T desktop -W niri -S noctalia -P kde`（`-y` 为自动确认开关，`-N` 可单独指定 flake 配置名称；完整选项见 `./scripts/install.sh -h`）。

**方法 2：手动安装**

1. 从 NixOS 安装介质启动
2. 分区磁盘
3. 挂载分区
4. 克隆此仓库
5. 生成硬件配置：`nixos-generate-config --show-hardware-config > hosts/your-host/hardware-configuration.nix`
6. 运行：`nixos-install --flake .#your-host`

### 如何添加新主机？

请参阅 `docs/architecture.md` 获取详细说明，或直接运行 `./scripts/install.sh`。

### 如何重建 flake.lock？

flake.lock 锁定所有输入的版本（nixpkgs、home-manager、wowtype 等）。以下场景需要重建：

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

想加或改某个功能？按下面查找对应的入口文件和选项：

| 你想做什么 | 改哪个文件 | 写什么 |
|-----------|-----------|--------|
| **加一个系统级包**（git、wget、curl 等全用户共享的 CLI） | `modules/system/default.nix` | `system.packages = with pkgs; [ ... ];` |
| **加一个用户级 CLI**（btop、eza、ripgrep 等个人工具） | `home/common/cli.nix` | `home.packages = with pkgs; [ ... ];` |
| **加一个桌面 GUI app**（vlc、keepassxc、vscodium 等） | `home/common/apps.nix` | `home.packages = with pkgs; [ ... ];` |
| **加一个开发工具 / LSP**（clangd、gopls、pyright 等） | `home/common/dev-lsp.nix` | `home.packages = with pkgs; [ ... ];` |
| **临时试用一个包**（不想改配置） | 命令行直接运行 | `nix profile install nixpkgs#<包名>`，卸载 `nix profile remove <index>` |
| **项目级仅临时可用** | 命令行直接运行 | `nix shell nixpkgs#<包>` —— 退出 shell 即消失 |
| **启用 Docker daemon** | 你的主机 `configuration.nix`（不是 `virtualisation.nix`） | `virtualisation.docker.enable = true;` + 把 `"docker"` 加进 `extraGroups` |
| **启用 Libvirt / 虚拟机管理器** | 你的主机 `configuration.nix` | `virtualisation.libvirtd.enable = true;` |
| **切换窗口管理器**（Hyprland ↔ Niri） | 你的主机 `configuration.nix` | `desktop.windowManager = "hyprland"` 或 `"niri"` |
| **切换桌面 Shell**（Noctalia ↔ DMS） | 你的主机 `configuration.nix` | `desktop.shell = "noctalia"` 或 `"dms"` |
| **加自定义字体** | `modules/system/fonts.nix` | `fonts.packages = with pkgs; [ ... ];` |
| **启用 Fcitx5 中文输入法** | 系统自动（已配好） | 主机上 `desktop.enableInputMethod = true`（Demo 精简版是 false，改 true 即可） |
| **启用 NVIDIA 驱动** | 你的主机 `configuration.nix` | `hardware.nvidia.enable = true;`（默认 mkDefault false） |
| **启用蓝牙** | 系统自动（已配好） | `hardware/bluetooth.nix` 已 import，`services.bluetooth.enable = true` |
| **启用 WiFi** | 系统自动 | NetworkManager 已默认启用，USB WiFi 插上去自动识别 |
| **启用打印机** | 你的主机 `configuration.nix` | `services.printing.enable = true;` |

> [!IMPORTANT]
> 应用任何配置后都要运行：`sudo nixos-rebuild switch --flake .#<主机名>`

#### 包层级怎么选？

| 场景 | 层级 | 为什么 |
|------|------|--------|
| 所有用户都能用、跟系统共存亡 | 系统级 `system.packages` | 跟随系统重建自动更新，不丢失 |
| 只给自己用、换主机不想带过去 | 用户级 `home.packages` | 轻量，`home-manager switch` 单独控制 |
| 快速试试好不好用 | `nix profile` | 无需提交 Git，用完 `nix profile remove` 干净卸载 |
| 只当前项目需要 | `nix shell` / `devShell` | 隔离不污染全局，退出 shell 即消失 |

#### Docker 启用详细步骤

Docker 默认关闭（~200MB 额外依赖，Demo 精简版明确禁用）。**不要**改 `modules/services/virtualisation.nix`（那里的 `mkDefault false` 就是给主机配置覆盖用的），改你自己的主机配置：

```nix
# hosts/<你的主机>/configuration.nix
{ ... }:

{
  virtualisation.docker.enable = true;

  # 用户组：只有 docker 组的用户能操作 daemon
  users.users.yourname.extraGroups = [ "wheel" "docker" "networkmanager" "video" "audio" ];
}
```

Demo 主机（`hosts/demo/configuration.nix`）已经显式写了 `virtualisation.docker.enable = false;`，改为 `true` 即可。

**Docker 应用后需要**：重新登录（`exec su -l yourname`）或重启，`docker` 组成员才会生效。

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
> 用户级包优先放 `home/common/cli.nix` / `apps.nix`，不要塞到系统级。重建更快、范围更小。

### 如何添加自定义字体？

字体配置在 `modules/system/fonts.nix`，系统层统一管理：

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

修改后执行 `sudo nixos-rebuild switch --flake .#<hostname>` 生效。

### CLI 工具速查

本项目预装的现代化 CLI 工具（均通过 `home/common/cli.nix` 配置）：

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

- **优势**: 比原生 Nix 更快（特别是 eval 和 fetch 操作，性能提升可达 2-3 倍）
- **兼容性**: 完全兼容 Nix 所有功能（flakes、nix-command、nix-shell 等）
- **配置**: 在 `modules/system/default.nix` 中通过 overlay 自动配置

验证安装：
```bash
nix --version
# 输出: nix (Lix, like Nix) 2.x.x
```

### 如何配置 Hyprland / Niri？

**Hyprland**：系统级启用位于 `modules/desktops/hyprland.nix`；按键绑定、窗口规则、gaps、动画等详细配置位于 `home/common/hyprland.nix`，使用 Lua 语法（`configType = "lua"`，Home Manager 生成 `~/.config/hypr/hyprland.lua`）。对应关系：节配置写 `settings.config`（渲染为 `hl.config({...})`）、按键写 `settings.bind`（`hl.bind(...)` + `hl.dsp.*`）、窗口规则写 `settings.window_rule`（`hl.window_rule(...)`）、配色写 `home/common/theme-hyprland.nix`（`settings.config.decoration` 等，与前者深层合并）。

**Niri**：系统级启用位于 `modules/desktops/niri.nix`；按键绑定等详细配置位于 `home/common/niri.nix`。

快捷键完整列表见 `docs/shortcuts.md`。

### 如何配置 DMS Shell / Noctalia Shell？

两者都通过 NixOS 官方模块启用：

**DMS Shell**：`modules/desktops/shell-dms.nix` 使用 `programs.dms-shell.enable = true`，模块自带 `dms.service` systemd 用户单元，无需手动声明依赖或服务。

**Noctalia Shell**：`modules/desktops/shell-noctalia.nix` 使用 `programs.noctalia-shell.enable = true`，需额外确保 `services.upower.enable = true`（Noctalia v4 依赖）。

选择哪个 Shell 在主机配置中设置：

```nix
# hosts/<hostname>/configuration.nix
desktop.shell = "dms";       // 或 "noctalia"
```

### 如何配置输入法（中文）？

输入法引擎为 **WowType**（整句拼音，fcitx5 addon，来自 flake input `wowtype`），默认引擎 + 输入法列表完全由 **Home Manager 声明式配置**，rebuild 后自动生效，**无需手动执行任何命令**。

#### 两层配置分工

| 层 | 模块文件 | 负责什么 |
|---|---|---|
| **系统级** | `modules/input-method/default.nix` | 装 fcitx5 框架 + wowtype addon + catppuccin-fcitx5 主题包；enableInputMethod 选项（默认开启，demo 显式关闭） |
| **用户级 (HM)** | `home/common/input-method.nix` | 写 `~/.config/fcitx5/profile`（WowType 默认引擎）+ `~/.config/fcitx5/conf/classicui.conf`（Catppuccin 主题） |

#### 主机开关

- 默认开启（`desktop.enableInputMethod = true`）
- Demo 显式关闭（`desktop.enableInputMethod = false`，精简模式省空间）
- 自己主机想关：在 `hosts/<你的主机>/configuration.nix` 里加 `desktop.enableInputMethod = false` 即可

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

只改 `home/common/input-method.nix` 里的一行：

```nix
# 格式: catppuccin-{flavor}-{accent}
# flavor: latte (浅) / frappe / macchiato / mocha (最深)
# accent: mauve / rosewater / pink / flamingo / red / peach / yellow /
#         green / teal / sky / sapphire / blue / lavender

i18n.inputMethod.fcitx5.settings.addons.classicui.globalSection.Theme =
  "catppuccin-macchiato-teal";   # ← 改这里
```

#### Wayland 下 classicui 不自动加载（设计如此）

Wayland 下 fcitx5 默认用 `waylandim` 合成器原生弹出层，不走 classicui。classicui.conf 的主题只在你**手动**在 `fcitx5-configtool` 里启用 classicui 时生效。主题配置已准备好，随时可用。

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

HM 的 `i18n.inputMethod.fcitx5` 模块自带 systemd 用户服务，rebuild 后应该自动启动：

```bash
systemctl --user status fcitx5-daemon
systemctl --user restart fcitx5-daemon
```

### 如何使用壁纸自动取色功能？

本配置包含使用 `pywal` 的壁纸自动取色系统：

```bash
# 设置指定壁纸并应用颜色（-s 必须带壁纸名称或路径）
wp-color -s my-wallpaper.png

# 从 ~/.wallpapers/ 随机选择壁纸并取色（等价于 wp-color -d）
wp-random

# 应用当前配色（不更换壁纸，不重新取色）
wp-color -a

# 列出可用壁纸 / 查看当前配色
wp-color -l
wp-color -c
```

颜色会自动从壁纸提取并应用到终端（alacritty、kitty、foot）、Starship 提示符、Neovim 以及 DMS Shell / Noctalia Shell 的配色文件。

**自动监听器**：壁纸变化时自动取色（`home/common/wallpaper-watcher.nix` systemd 用户服务），可通过 `systemctl --user status wallpaper-watcher` 查看状态。

### 壁纸颜色不生效？

确保：
- `pywal` 已安装（包含在 `modules/desktops/unified-theme.nix` 中）
- 壁纸目录存在：`~/.wallpapers`（首次登录自动创建）
- 颜色已在 Shell 中加载：`source ~/.cache/wal/colors.sh`
- 壁纸监听器服务正在运行：`systemctl --user status wallpaper-watcher`
- 运行 `wal -R` 手动重新生成模板

### 如何使用日夜主题切换？

统一主题支持自动日夜主题切换：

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

镜像在 `flake.nix`（nixConfig）和 `modules/system/default.nix`（nix.settings）中配置：

```nix
substituters = [
  "https://mirrors.ustc.edu.cn/nix-channels/store"  // 中科大（推荐）
  "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"  // 清华
  "https://mirrors.bfsu.edu.cn/nix-channels/store"  // 北外
  "https://cache.nixos.org"  // 官方（备用）
];
```

### 如何让 Live ISO 首次 rebuild 就能命中 LAN 缓存？

仓库内置 LAN 缓存 `http://10.3.2.91:5000`（内网机器秒级命中），但首次 rebuild 会遇到一个 chicken-and-egg：

1. **trusted-public-keys 是 restricted setting** —— flake 的 `nixConfig` 里写它会被 Nix 8.x+ 静默忽略，打印 `ignoring untrusted flake configuration setting`
2. **正式系统的签名 key 要 rebuild 完后才写入** —— `modules/system/default.nix` 的 `nix.settings.trusted-public-keys` 是 rebuild 之后才生成的 `/etc/nix/nix.conf`
3. **Live ISO 上没有这个 key** —— 首次 rebuild 时 daemon 不信任 LAN 缓存 → 跳过 → 回退到 cache.nixos.org → 再 fallback 到 GitHub tarball（WowType 等从 GitHub 下载，慢且可能失败）

#### 解决方案：三层下发路径（已实现）

| 层 | 位置 | 什么时候生效 |
|---|---|---|
| 第 1 层 | `flake.nix` outputs let-block → specialArgs | 构建期注入 `nixTrustedPublicKeys` |
| 第 2 层 | `modules/system/default.nix` nix.settings | **正式系统** deploy 后写入 `/etc/nix/nix.conf`（声明式） |
| **第 3 层** | `scripts/setup-disk.sh` + `install.sh` 的 `ensure_nix_conf_cache()` | **Live ISO 首次 rebuild 前**直接写 `/etc/nix/nix.conf`（daemon 级生效）|

#### 三层 key 列表必须一致！

三个地方的 key 列表必须完全相同：
- `flake.nix` outputs let-block 的 `trusted-public-keys`
- `modules/system/default.nix` 的默认值
- 两个 setup-disk + 两个 install 脚本里 `ensure_nix_conf_cache()` 硬编码的值

如果 LAN 缓存换签名 key，记得三个地方一起改。

#### 为什么 demo 没问题、新主机有问题？

- **demo 主机**: `desktop.enableInputMethod = false` → 完全不导入 `input-method/default.nix` → WowType flake input 不会被消费 → 不触发任何非官方包下载
- **新主机**: `desktop.enableInputMethod = true`（默认值）→ 导入 input-method/default.nix → 消费 inputs.wowtype → fetch GitHub tarball → 需要 LAN 缓存签名通过

所以 demo 永远不会暴露这个问题，所有 enableInputMethod=true 的主机都会。

#### 手动修复（脚本版本之前的遗留机器）

```bash
# Live ISO 上手动写入，让首次 rebuild 信任 LAN 缓存
sudo mkdir -p /etc/nix
sudo tee /etc/nix/nix.conf << 'EOF'
substituters = http://10.3.2.91:5000 https://mirrors.ustc.edu.cn/nix-channels/store https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store https://mirrors.bfsu.edu.cn/nix-channels/store https://cache.nixos.org
trusted-public-keys = lan-cache:KdwH4pFcxPsRij2QWyt6Vc4I3cjAjk0ZWg59dVdK8rA= cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=
experimental-features = nix-command flakes
EOF
# daemon 已在跑就重载
sudo nix daemon
```

### 错误：ignoring substitute — not signed by any trusted key

```
warning: ignoring substitute for '/nix/store/xxx-source'
         from 'http://10.3.2.91:5000',
         as it's not signed by any of the keys in 'trusted-public-keys'
```

这条错误说明 **daemon 已经读到 trusted-public-keys**（好消息——我们的三层下发成功了！），但缓存返回的 store path **不是用仓库里写的 lan-cache 私钥签的名**。

#### 根因分析

| 可能原因 | 说明 |
|---|---|
| ① nix-serve **没配置签名私钥** | nix-serve 默认不签名——只有 `nix-serve`（Perl 版）配了 `--secret-key-file` 或 nix-serve-ng / attic 配了 signing secret-key，push 进去的 path 才会自动生成 `.narinfo.sig` |
| ② **密钥对不匹配** | 仓库里写的公钥 `lan-cache:KdwH4pFcx...` 对应的私钥和 nix-serve 实际用的私钥不是同一对 |
| ③ **缓存里的旧 path 没签名** | 配置签名私钥之前已经 push 进缓存的 path，不会自动补签名——需要手动 sign-paths |

#### 方案 A：应急 — 信任 LAN 缓存不校验签名（内网安全）

**临时应急，适合内网场景**。在 `/etc/nix/nix.conf` 或 `nix.settings` 里加一行：

```nix
# modules/system/default.nix 的 nix.settings 里追加
trusted-substituters = [ "http://10.3.2.91:5000" ];
```

或者在 Live ISO 上手动：

```bash
# 在 ensure_nix_conf_cache() 写的 /etc/nix/nix.conf 里追加
echo "trusted-substituters = http://10.3.2.91:5000" | sudo tee -a /etc/nix/nix.conf
sudo nix daemon
```

`trusted-substituters` 告诉 daemon **这个 substituter 免签名校验**。内网信任场景完全可用，但对外暴露时必须关掉（任何人都能推恶意 narinfo）。

仓库脚本版 `ensure_nix_conf_cache()` 可以后续也写入这行——如果你的 LAN 缓存暂时还没配好签名私钥。

#### 方案 B：长期正确 — 给 nix-serve 配置签名私钥

##### 步骤 1：在 nix-serve 机器上生成密钥对

```bash
# 在 nix-serve 机器（10.3.2.91）上执行
nix-store --generate-binary-cache-key lan-cache \
  /etc/nix/lan-cache-private.key \
  /etc/nix/lan-cache-public.key

# 备份私钥！这是 LAN 缓存的根密钥
sudo chmod 600 /etc/nix/lan-cache-private.key
```

##### 步骤 2：把公钥更新到仓库

```bash
cat /etc/nix/lan-cache-public.key
# 输出形如: lan-cache:ABCDEFabcdef1234567890...
```

把这个 key 同时更新到仓库里 **三处**（`ensure_nix_conf_cache()` 写了一致性警告）：

| 文件 | 位置 |
|---|---|
| `flake.nix` | outputs let-block 的 `trusted-public-keys` |
| `modules/system/default.nix` | `nix.settings.trusted-public-keys` |
| 4 个 `ensure_nix_conf_cache()` 硬编码 | setup-disk.sh + setup-disk_en.sh + install.sh + install_en.sh |

##### 步骤 3：让 nix-serve 用这个私钥签名

如果你用的是**NixOS services.nix-serve**：

```nix
# nix-serve 主机的 configuration.nix
services.nix-serve = {
  enable = true;
  # 关键：指定签名私钥
  secretKeyFile = "/etc/nix/lan-cache-private.key";
  # 默认监听 :5000，内网可用
};

# 防火墙放行 5000 端口
```

如果你用的是 **nix-serve-ng**（Go 版，性能更好）：

```nix
services.nix-serve-ng = {
  enable = true;
  settings = {
    # ...其他配置
    secret-key-file = "/etc/nix/lan-cache-private.key";
    port = 5000;
  };
};
```

##### 步骤 4：给缓存里已有的 path 补签名

密钥配置好之后新 push 的 path 会自动签名。但配置之前已经进缓存的 path 需要手动 sign：

```bash
# 方式 1: 如果 nix-serve 用标准的 /var/lib/nix-serve/store-paths
sudo nix sign-paths \
  --key-file /etc/nix/lan-cache-private.key \
  --all

# 方式 2: 直接对 nix store 里的 path 签名（推荐）
sudo nix sign-paths \
  --key-file /etc/nix/lan-cache-private.key \
  $(nix-store --all)
```

##### 步骤 5：验证签名生效

```bash
# 在客户端（比如 Live ISO）上跑
nix path-info http://10.3.2.91:5000 /nix/store/xxx-source \
  --store http://10.3.2.91:5000
# 不再出现 warning，而是成功返回 narinfo 路径
```

#### 方案 A vs 方案 B 对比

| 维度 | 方案 A（trusted-substituters） | 方案 B（签名私钥） |
|---|---|---|
| 安全性 | ⚠️ 内网可用，**外网暴露绝对不行** | ✅ 正确做法，可对外暴露 |
| 复杂度 | 一行配置 | 5 步，密钥管理 |
| 适用场景 | 内网测试、家庭环境 | 多人协作的团队缓存 |
| 仓库改动 | 脚本里加一行 trusted-substituters | key 改了三处一起改 |

#### 如果暂时还没配好签名私钥

可以在 4 个 `ensure_nix_conf_cache()` 的硬编码里也加一行 `trusted-substituters`，配合 trusted-public-keys 双保险。等签名私钥配好之后再删掉 trusted-substituters 那行：

```nix
# 临时应急版本 —— 等签名私钥配好后删掉 trusted-substituters 那行
substituters = http://10.3.2.91:5000 ...
trusted-public-keys = lan-cache:... cache.nixos.org-1:... nix-community.cachix.org-1:...
trusted-substituters = http://10.3.2.91:5000   ← 临时，LAN 缓存配好签名后删除
experimental-features = nix-command flakes
```

## 故障排除

### 提示 experimental Nix feature 'nix-command' is disabled

说明当前环境（安装介质 ISO 或未启用 flakes 的旧系统）未开启实验性特性。三种处理方式：

```bash
# 方式一：单条命令临时启用（nix 命令通用）
nix --extra-experimental-features "nix-command flakes" flake lock

# 方式二：本次会话临时启用（之后的 nix / nixos-install 都生效）
export NIX_CONFIG='experimental-features = nix-command flakes'
sudo NIX_CONFIG='experimental-features = nix-command flakes' nixos-install --flake .#<hostname>

# 方式三：系统级永久启用（安装完成后写入 configuration.nix）
nix.settings.experimental-features = [ "nix-command" "flakes" ];
```

本仓库的 `scripts/install.sh`、`scripts/update.sh` 已在内部自动带上该参数，模块 `modules/system/default.nix` 也已为安装后的系统启用 flakes。

### 提示 Path '...' in the repository is not tracked by Git

Nix 对 **git 仓库**中的 flake 只读取「已被 Git 跟踪」的文件（.git 之外的未跟踪文件会被忽略），新建的主机配置必须加入索引：

```bash
git add hosts/<hostname> home/hosts/<hostname>.nix
git status          # 确认文件处于 staged / to be committed
```

若单独生成硬件配置，也要一并加入：`git add hosts/<hostname>/hardware-configuration.nix`。仓库中的 `scripts/install.sh` 已在生成配置后自动执行 `git add`，手动部署（方式三）时需要自己执行。

### Flake 构建失败

检查错误消息以查找缺失的依赖或语法错误。运行以下命令定位问题：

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

本项目将 Home Manager 作为 NixOS 模块集成：`flake.nix` 只导出 `nixosConfigurations`，不导出 `homeConfigurations`，因此 `home-manager switch --flake .#<username>@<hostname>` 找不到对应输出。

正确做法是重建系统，用户配置（`home/`）会随系统一并激活：

```bash
sudo nixos-rebuild switch --flake .#<hostname>
```

`home-manager` 命令在本项目中仅用于查询，例如 `home-manager --version`、`home-manager generations`、`home-manager news`。如需 Home Manager 独立管理模式，需要在 `flake.nix` 中额外导出 `homeConfigurations`，本项目未采用该方式。

### Hyprland 无法启动

确保：
- 图形驱动已正确安装
- `xdg-desktop-portal-hyprland` 在系统包中
- SDDM 以 Wayland 模式运行
- 查看日志：`~/.local/share/hyprland/`
- 验证配置语法：`hyprctl config -h`（Hyprland 0.55+）
- Lua 配置报 `unknown config key` / `invalid color`：删除该键（0.55 已移除）或改用十六进制颜色 `rgb(rrggbb)` / `rgba(rrggbbaa)`

### Niri 无法启动

确保：
- Wayland 会话已正确配置
- SDDM 使用正确的会话文件
- `xdg-desktop-portal-niri` 已安装

### 没有声音

检查：
- PipeWire 状态：`systemctl --user status pipewire pipewire-pulse`
- 选择了正确的音频设备：`wpctl status`
- 用户在 `audio` 组中：`id | grep -o 'audio'`

### SDDM 无法启动

检查：
- 显示管理器已启用：`services.displayManager.sddm.enable = true`
- Wayland 模式已启用：`services.displayManager.sddm.wayland.enable = true`
- 图形驱动已正确配置
- `qt6Packages.qtwayland` 已安装

### kdePackages/qt6Packages 包未找到

在 NixOS 中，一些 Qt 包需要特定前缀：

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

确保在 `flake.nix` 和 `modules/system/default.nix` 中配置了中国镜像。检查：

```bash
nix show-config | grep substituters
```

## 性能

### 如何优化性能？

- 桌面启用 `powerManagement.cpuFreqGovernor = "performance"`
- 使用 `boot.kernelParams` 进行硬件特定优化
- 根据 CPU 核心数设置 `nix.settings.max-jobs`
- 启用 `nix.settings.auto-optimise-store = true`

## 安全

### 如何管理密钥？

仓库预留 `secrets/` 目录用于存放加密密钥，但当前默认配置尚未集成 agenix 模块。如需使用，请先按 `secrets/README.md` 将 agenix 加入 flake 输入与主机配置。

### 如何启用防火墙？

防火墙在 `modules/services/security.nix` 中默认启用。根据需要添加允许的端口。

### 如何配置 UEFI 启动？

UEFI 启动与 systemd-boot 在 `modules/boot/default.nix` 中配置：
- 默认保留 3 个启动项
- 使用 systemd-boot 而不是 GRUB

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
