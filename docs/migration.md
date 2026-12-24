# HL4W 迁移指南

## 从旧配置迁移

### 步骤 1：备份现有配置

```bash
# 列出现有系统代
sudo nixos-rebuild list-generations

# 备份重要的配置文件
cp -r ~/.config ~/.config.backup
cp -r ~/.local/share ~/.local/share.backup
```

### 步骤 2：运行安装脚本

> 全新机器请先执行 `sudo bash ./scripts/setup-disk.sh <磁盘> <主机名> <用户名>` 完成分区、挂载与配置生成（脚本入库权限是 644，无执行位，必须用 `bash` 调用；如需加密加 `-e`），再用 `-T/-W/-S` 指定主机类型、窗口管理器与桌面 Shell，或按提示交互选择；已有 NixOS 系统可直接 `sudo bash ./scripts/install.sh`。

```bash
# 克隆仓库
# 国内用户推荐使用 Gitee 镜像：
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git
# 国外用户使用 GitHub：
# git clone --depth 1 https://github.com/hl4w/nixfiles.git
cd nixfiles

# flake.lock 已入库（对应 v0.1.0 固定版本），无需刷新

# 运行安装脚本
sudo bash ./scripts/install.sh
```

脚本的交互顺序是：用户名 → 主机名 → 初始登录密码（新建主机必填）→ flake 配置名称 → Git 用户名 → Git 邮箱 → 主机类型 → 窗口管理器 → 桌面 Shell → polkit 代理 → 配置摘要与 GPU 检测；`hardware-configuration.nix` 同批自动生成，失败再手动补。

### 步骤 3：生成硬件配置

> 本项目不再包含预定义的硬件配置文件，必须在安装过程中生成。

安装脚本可选择自动生成硬件配置；若未选择，请手动执行：

在目标机器上执行：
```bash
nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix
```

全新安装时执行：
```bash
sudo nixos-generate-config --root /mnt
```

### 步骤 4：核对硬件配置里的设备路径

`install.sh` 调 `nixos-generate-config`（装了 `/mnt` 时带 `--root /mnt`）生成 `hardware-configuration.nix`，里面的 `device` 是**文件系统 UUID**，不是 LVM 路径：

```bash
grep -n 'device' hosts/<hostname>/hardware-configuration.nix
```

确认以下各项：
- 根分区 `fileSystems."/".device` 形如 `/dev/disk/by-uuid/<uuid>`（`/dev/vg/root` 是同一个逻辑卷的另一种写法，不要改写——按 UUID 写更稳）
- `swapDevices` 指向 swap 逻辑卷对应的 UUID
- `/boot` 挂载点指向 EFI 分区，且 `boot.loader.efi.efiSysMountPoint = "/boot"`

> 只有 `hosts/demo/` 这类 VM 精简主机才用 `/dev/disk/by-label/…`（见 `modules/hardware/disk-*.nix`）；真实主机请保留生成的 by-uuid。

### 步骤 5：迁移用户配置

将配置文件复制到对应的 `home/common/` 模块，或在 `home/hosts/` 中创建主机专用的覆盖配置。

需迁移的关键文件：
- Shell 配置：`~/.zshrc` → `home/common/shell.nix`
- 编辑器配置：`~/.config/nvim` → `home/common/editor.nix`
- Git 配置：`~/.gitconfig` → `home/common/git.nix`

### 步骤 6：测试构建

```bash
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
```

### 步骤 7：部署（含 Home Manager 用户配置）

```bash
# Home Manager 作为 NixOS 模块运行，用户配置随系统重建一并激活，无需单独执行 home-manager switch
sudo nixos-rebuild switch --flake .#<hostname>
```

## 升级到新版本 NixOS

### 步骤 1：更新 flake.nix

```nix
inputs = {
  # 更新到新版本
  nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
  
  # 更新 home-manager 以匹配版本
  home-manager = {
    url = "github:nix-community/home-manager/release-26.05";
    inputs.nixpkgs.follows = "nixpkgs";
  };
};
```

### 步骤 2：更新 Flake 锁定文件

```bash
# 更新所有输入
nix flake update

# 或更新特定输入
nix flake update nixpkgs
```

### 步骤 3：构建并部署

```bash
# 测试构建
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel

# 部署到系统（含 Home Manager 用户配置）
sudo nixos-rebuild switch --flake .#<hostname>
```

## 包变更

### 替换的包

| 旧包 | 新包 | 原因 |
|------|------|------|
| `exa` | `eza` | exa 已弃用，eza 是其维护分支 |
| `thunar` | `nemo-with-extensions` | nemo 支持 PDF/图片预览并提供常用扩展 |
| `wofi` | `rofi` | rofi 对 Wayland 支持更好 |
| `waybar` | 窗口管理器内置 | Hyprland/Niri 自带状态栏 |

### kdePackages/qt6Packages 前缀（NixOS）

部分包现在需要 `kdePackages` 或 `qt6Packages` 前缀：

```nix
# 旧版（NixOS < 26.05）
qtwayland
fcitx5-configtool
fcitx5-chinese-addons

# 新版（NixOS）
qt6Packages.qtwayland
qt6Packages.fcitx5-configtool
qt6Packages.fcitx5-chinese-addons
kdePackages.polkit-kde-agent-1
```

### 包分类

包现在按层级分类：

| 级别 | 包 | 位置 |
|------|------|------|
| 系统 | git、wget、curl、tmux、zsh、tree（常装），外加 nil、nixpkgs-fmt、highlight（由 `devTools.enable` 控制） | `modules/system/default.nix` |
| 用户 | 基础：fastfetch、btop、eza、bat、fzf、fd、ripgrep、zoxide、starship；`devTools.enable` 追加 yazi、dust、duf、tokei、hyperfine、procs；`desktop.wallpaperColor.enable` 追加 imagemagick | `home/common/cli.nix` |
| 桌面 | rofi、nemo-with-extensions、evince、loupe、alacritty/kitty/foot（默认 foot）、firefox、qutebrowser、vlc、keepassxc | `home/common/apps.nix` |
| 开发 | clangd、clang-tools、cmake、ninja、gdb、lldb、go、gopls、python3、pyright、rustc、rust-analyzer、rustfmt、cargo | `home/common/dev-lsp.nix` |

### CLI 工具迁移

若此前使用自定义 CLI 工具配置，请迁移到新的 `home/common/cli.nix` 模块：

1. **新增工具**：Yazi、Zoxide、dust、duf、tokei、hyperfine、procs、starship 已默认包含
2. **配置位置**：CLI 工具现统一由 `home/common/cli.nix` 管理
3. **Zoxide 集成**：已自动配置，支持智能目录导航（用 `z` 命令跳转）
4. **Yazi 集成**：已启用 Zoxide 支持，按 `Ctrl+G` 打开 shell 后即可用 `z` 命令跳转
5. **FZF 集成**：已在 `home/common/cli.nix` 中配置，支持 Zsh 集成

**CLI 工具说明**：

| 工具 | 功能 | 替代 |
|------|------|------|
| `eza` | 增强版 ls | `ls` |
| `bat` | 增强版 cat（语法高亮） | `cat` |
| `fd` | 快速文件查找 | `find` |
| `rg` (ripgrep) | 快速文本搜索 | `grep` |
| `fzf` | 模糊搜索 | - |
| `yazi` | 终端文件管理器 | `ranger`, `nnn` |
| `zoxide` | 智能目录导航 | `cd` |
| `fastfetch` | 系统信息展示 | `neofetch` |
| `btop` | 系统资源监控 | `htop` |
| `dust` | 磁盘使用分析 | `du` |
| `duf` | 磁盘空间查看 | `df` |
| `tokei` | 代码统计 | `cloc` |
| `hyperfine` | 命令性能测试 | - |
| `procs` | 增强版进程查看 | `ps` |
| `starship` | 跨 Shell 提示符 | - |

### Lix 迁移

若此前使用原生 Nix，本配置已迁移到 Lix：

1. **配置位置**：`modules/system/default.nix`
2. **自动覆盖**：使用 overlay 确保依赖 Nix 的工具同样走 Lix
3. **验证**：
```bash
nix --version
# 输出: nix (Lix, like Nix) 2.x.x
```

## 显示变更

### 仅支持 Wayland

此配置现在仅支持 Wayland/Xwayland：

- X11 显示已禁用（`services.xserver.enable = false`）
- SDDM 以 Wayland 模式运行
- Xorg 工具已移除（xorg.xinit, xorg.xrandr）
- 改用 Wayland 原生工具（wlr-randr）

### SDDM 配置

```nix
services.displayManager.sddm = {
  enable = true;
  wayland.enable = true;  # 以 Wayland 方式运行 greeter（26.05 无 displayServer 选项）
  theme = "sddm-astronaut-theme";  # 注意: 包名 pkgs.sddm-astronaut → 安装目录 themes/sddm-astronaut-theme/
  extraPackages = with pkgs.kdePackages; [ qtmultimedia qtsvg qtvirtualkeyboard ];  # greeter QML 依赖
};
```

## Hyprland 0.55 Lua 配置迁移

Hyprland 0.55 起将 **Lua** 作为官方配置格式：只要 `$XDG_CONFIG_HOME/hypr/hyprland.lua` 存在，同目录下的 `hyprland.conf` 就会被**完全忽略**，hyprlang 仅保留 1–2 个 release 的兼容期。Home Manager release-26.05 原生支持该格式（`configType` 选项；`home.stateVersion ≥ 26.05` 时默认为 `lua`）。

### 语法对照

| hyprlang | Lua（HM `settings` → 生成调用） |
|----------|--------------------------------|
| `general { gaps_in = 5 }` | `config = { general = { gaps_in = 5; }; }` → `hl.config({...})` |
| `bezier = overshoot,0.4,1,0.2,1` | `hl.curve("overshoot", { type = "bezier", points = {{0.4, 1}, {0.2, 1}} })` |
| `animation = windows,1,7,overshoot` | `hl.animation({ leaf = "windows", enabled = true, speed = 7, bezier = "overshoot" })` |
| `windowrulev2 = float,class:^(foot)$` | `window_rule = { match.class = "^(foot)$"; float = true; }` → `hl.window_rule({...})` |
| `bind = SUPER, Q, killactive` | `bind = { _args = [ "SUPER + Q" <hl.dsp.window.close()> ]; }` |
| `bindm = SUPER, mouse:272, movewindow` | `bind = { _args = [ "SUPER + mouse:272" <hl.dsp.window.drag()> { mouse = true; } ]; }` |

要点：
- 修饰键之间用 `" + "` 连接（`"SUPER + SHIFT + Q"`），合法修饰键为 `SHIFT` / `CTRL` / `ALT` / `SUPER` / `MOD1`–`MOD5`
- dispatcher 变为 `hl.dsp.*`（`window.close` / `exec_cmd` / `window.move` / `window.resize` / `window.float` / `window.fullscreen` / `window.swap` / `focus` / `window.drag`）
- 方向参数用全名 `left` / `down` / `up` / `right`
- 颜色只接受十六进制 `rgb(rrggbb)` 或 `rgba(rrggbbaa)`，**不接受** `rgba(34, 197, 94)` 这种逗号分隔十进制
- `bindm` 已废弃，鼠标绑定改为给 `hl.bind` 传第三参数 `{ mouse = true; }`
- 0.55 已移除的键：`general:no_wallpaper`、`decoration:blur:new_windows`

### 在 Home Manager 中的写法

```nix
wayland.windowManager.hyprland = {
  enable = true;
  configType = "lua";
  settings = {
    config = { general = { gaps_in = 5; }; };
    bind = [
      { _args = [ "SUPER + Q" (lib.generators.mkLuaInline "hl.dsp.window.close()") ]; }
    ];
    window_rule = [ { match.class = "^(foot|kitty)$"; float = true; } ];
  };
};
```

生成的文件为 `~/.config/hypr/hyprland.lua`，同时会生成 `~/.config/hypr/.luarc.json`（指向包内 Lua stubs，供编辑器补全）。

### 验证

```bash
hyprctl reload        # 无输出即无配置错误
hyprctl config -h     # 0.55+ 配置诊断入口
```

如需临时回退，将 `configType` 改回 `"hyprlang"`（仅限官方兼容期内）。

## 启动配置

### UEFI 与 systemd-boot

GRUB 已被 systemd-boot 替换：

```nix
boot.loader = {
  systemd-boot = {
    enable = true;
    configurationLimit = 3;  # 保留 3 个启动项
  };
  efi = {
    canTouchEfiVariables = true;
    efiSysMountPoint = "/boot";
  };
};
```

## 中国镜像配置

配置中国镜像可加快二进制下载：

```nix
nixConfig = {
  substituters = [
    "https://mirrors.ustc.edu.cn/nix-channels/store"
    "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
    "https://mirrors.bfsu.edu.cn/nix-channels/store"
    "https://cache.nixos.org"
  ];
};
```

## 壁纸自动取色迁移

若此前使用自定义壁纸设置，请迁移到新的自动取色系统：

1. **壁纸目录**：系统会自动创建 `~/Pictures/Wallpapers/`，并从项目 `wallpapers/` 同步壁纸

2. **设置壁纸并应用颜色**：
```bash
# 设置指定壁纸
wp-color -s your-wallpaper.png

# 随机选择壁纸
wp-color -d

# 仅应用已有配色（不重新取色）
wp-color -a
```

3. **自动颜色监听器**：系统会自动监控壁纸变化；通过 DMS Shell / Noctalia Shell GUI 选择壁纸后，颜色会自动更新。

4. 系统会自动：
   - 使用 pywal 从壁纸提取颜色
   - 将颜色应用到终端、Shell、编辑器和桌面 Shell
   - 保持与 GTK/Qt 主题的颜色一致性
   - 监控壁纸变化并自动更新颜色

## 日夜主题切换迁移

若此前使用手动主题切换，请迁移到新的统一主题系统：

1. 系统层主题由 `modules/desktops/desktop.nix` 自动导入 `unified-theme.nix`，无需手动添加；用户级主题已拆分：`theme-gtk.nix`（GTK/图标，所有主机无条件导入）、`theme-hyprland.nix`（Hyprland 配色，仅在 Hyprland 主机导入）；Niri 配色并入 `niri.nix`（KDL 格式，因 Home Manager 无 `wayland.windowManager.niri` 模块，改用 `xdg.configFile` 生成 `~/.config/niri/config.kdl`），需要 Niri 的主机在 `home/hosts/<hostname>.nix` 中 import 即可

2. 在主机配置中设定主题模式：
```nix
desktop.unified-theme = {
  themeMode = "auto";    # dark/light/auto
  dayStart = 6;          # 白天开始时间
  nightStart = 18;       # 夜晚开始时间
};
```

3. 使用新的主题命令：
```bash
# 根据时间自动切换
theme-auto

# 强制深色模式
theme-dark

# 强制浅色模式
theme-light
```

4. 系统会：
   - 自动在 Adwaita（浅色）和 Adwaita-dark（深色）之间切换
   - 在 Papirus 和 Papirus-Dark 图标之间切换
   - 将主题应用到 GTK、Qt、Shell 和 SDDM
   - 支持通过命令行手动覆盖

## 常见问题

### 缺少硬件驱动

检查 `hardware-configuration.nix`，确认其中包含所有必要的内核模块。

### 权限被拒绝

确认用户已加入 `wheel` 组并具备 sudo 权限。

### Hyprland 问题

- 检查 `xdg-desktop-portal-hyprland` 是否已安装
- 确保 SDDM 以 Wayland 模式运行
- 验证 `qt6Packages.qtwayland` 是否已安装
- Lua 配置报错先看 `hyprctl reload` 输出：`unknown config key` 通常是该键在 0.55 已移除；`invalid color` 是颜色没写成 `rgb(rrggbb)` 格式
- 确认生效的是 `~/.config/hypr/hyprland.lua`——只要该文件存在，`hyprland.conf` 就不会被加载

### Niri 问题

- 确保 Wayland 会话配置正确
- 检查 SDDM 会话文件是否存在
- 验证 `xdg-desktop-portal-niri` 是否已安装

### kdePackages 未找到

更新包引用以使用 `kdePackages` 或 `qt6Packages` 前缀：

```nix
# 检查当前引用
grep -r "qtwayland\|fcitx5-configtool\|fcitx5-chinese-addons\|polkit-kde-agent" modules/ home/

# 更新为正确的前缀
qt6Packages.qtwayland
qt6Packages.fcitx5-configtool
qt6Packages.fcitx5-chinese-addons
kdePackages.polkit-kde-agent-1
```

### 二进制下载缓慢

确认已配置中国镜像：

```bash
nix show-config | grep substituters
```

若未显示镜像，请将其添加到 `flake.nix` 和 `modules/system/default.nix` 中。

## 迁移后检查清单

- [ ] 硬件配置已生成并更新 UUID
- [ ] 用户配置文件已迁移到 Home Manager 模块
- [ ] 构建成功：`nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel`
- [ ] 系统已部署：`sudo nixos-rebuild switch --flake .#<hostname>`
- [ ] Home Manager 用户配置已随系统重建激活：`sudo nixos-rebuild switch --flake .#<hostname>`
- [ ] 窗口管理器正确启动
- [ ] 输入法正常工作（Fcitx5 + WowType）
- [ ] 音频正常工作（PipeWire）
- [ ] 中国镜像已配置并正常工作
- [ ] 壁纸自动取色系统已配置（可选）
- [ ] 日夜主题切换已配置（可选）