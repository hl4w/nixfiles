# HL4W 架构说明

**Version: v26.05.05**（锁定 NixOS 26.05；版本号规则 `v26.05.NN`：前两段是所锁定的 NixOS 发布代，末两位是项目在该代内的发布序号，与 [flake.nix](../flake.nix) 头部注释保持一致）

## 概述

HL4W 是一个基于 NixOS 的现代化配置仓库，采用模块化、面向主机的结构：flake.nix 通过 `builtins.readDir` 自动发现 `hosts/` 下的子目录，因此新增主机无需修改 flake.nix。

仓库围绕**窗口管理器**与**桌面 Shell**两个正交维度组织，两者各自独立取值：窗口管理器可选 Hyprland 或 Niri，桌面 Shell 可选 DMS Shell 或 Noctalia Shell。任一窗口管理器都能与任一桌面 Shell 搭配，四种组合均受支持，物理快捷键完全一致。底层采用 Lix 作为高性能 Nix 实现。

## 目录结构

```
.
├── hosts/                 # 主机特定配置（系统级）
│   ├── common/           # 共享硬件和桌面优化配置
│   │   ├── default.nix        # 默认导入配置
│   │   ├── desktop-common.nix # 桌面通用配置（用户组等）
│   │   └── hardware-common.nix # 硬件通用配置（GPU、音频基础）
│   ├── demo/             # 预置 demo 精简版主机（全新 clone 可直接构建，SDDM + Niri + Noctalia Shell；沿用 en_US 默认值、不启用输入法与 CJK 字体，无开发工具包/Docker/Pywal 取色链路）
│   │   ├── configuration.nix  # import disk-auto.nix — 自动探测 VMware/QEMU/KVM 磁盘布局
│   │   └── hardware-configuration.nix  # demo 硬件快照（由 setup-disk_cn.sh 首次安装时 nixos-generate-config 生成）
│   └── <host>/           # 新主机目录（install_cn.sh 生成或手动创建）
│       ├── configuration.nix
│       └── hardware-configuration.nix
├── modules/              # 可复用的系统模块
│   ├── boot/             # 启动相关模块（UEFI、systemd-boot）
│   │   ├── default.nix
│   │   └── plymouth.nix
│   ├── hardware/         # 硬件特定模块
│   │   ├── bluetooth.nix
│   │   ├── firmware.nix
│   │   ├── mouse.nix       # 鼠标侧键配置说明
│   │   ├── nvidia.nix
│   │   ├── qemu-guest-agent.nix # QEMU Guest Agent（mkDefault true，hypervisor 自动探测）
│   │   ├── disk-auto.nix        # ⭐ demo 主机磁盘自动探测 — 求值期读 DMI + /dev 选 disk-qemu/disk-sata/disk-vmware-nvme
│   │   ├── disk-qemu.nix       # QEMU/KVM/Proxmox virtio → fileSystems 用 by-label（详见模块头注释）
│   │   ├── disk-sata.nix # VMware/VirtualBox SATA (vmw_pvscsi/ahci) → 同上
│   │   ├── disk-vmware-nvme.nix # VMware NVMe (vmware-nvme) → 同上
│   │   └── sound.nix       # 音频配置
│   ├── desktops/         # 桌面环境配置（NixOS 系统级）
│   │   ├── desktop.nix    # 桌面配置模块（动态选择窗口管理器和 shell，内联 windowManager/shell option 定义）
│   │   ├── hyprland.nix   # Hyprland（programs.hyprland，系统级安装）
│   │   ├── niri.nix       # Niri（programs.niri，系统级安装）
│   │   ├── sddm.nix       # SDDM（仅 Wayland）
│   │   ├── shell-dms.nix  # DMS Shell（轻量级）
│   │   ├── shell-noctalia.nix   # Noctalia Shell（现代化）
│   │   ├── theme-options.nix    # ⭐ desktop.accentHex / inactiveHex / wallpaperPath / wallpaperColor 可覆盖选项
│   │   └── unified-theme.nix    # 系统级主题（Qt/SDDM/环境变量/日夜切换，消费 theme-options）
│   ├── system/           # 系统基础配置
│   │   ├── default.nix   # 基础系统配置、用户、包、Nix 配置
│   │   └── fonts.nix     # 字体配置（Noto CJK、思源、文泉驿）、WPS Office CN 字体别名
│   ├── services/         # 服务配置
│   │   ├── default.nix   # 服务模块入口
│   │   ├── network.nix   # NetworkManager、网络栈
│   │   ├── security.nix  # 防火墙、安全设置
│   │   └── virtualisation.nix # Docker（mkDefault false，按需显式 true）、Libvirt、VMware/VirtualBox guest
│   └── input-method/     # 输入法配置
│       └── default.nix   # Fcitx5 输入法（仅 Wayland；inputMethodEngine = wowtype / pinyin 两档）
├── home/                 # Home Manager 配置
│   ├── common/           # 共享用户配置
│   │   ├── default.nix   # 全量入口（shell/fastfetch/rofi/editor/cli/git/dev-lsp/pywal/wallpaper-watcher/input-method/shell-noctalia；WM 与 apps/theme-gtk 由主机自己 import）
│   │   ├── lite.nix      # 精简入口（仅 shell/fastfetch/rofi/cli/git，Demo 主机用；跳过 editor/dev-lsp/pywal/wallpaper-watcher/input-method 省 ~1.5GB closure）
│   │   ├── shell.nix     # Zsh、Starship
│   │   ├── editor.nix    # Neovim、Emacs
│   │   ├── cli.nix       # eza、bat、fd、rg、fzf、yazi（zoxide 集成）、fastfetch、btop、vlc
│   │   ├── apps.nix      # GUI 应用
│   │   ├── dev-lsp.nix   # LSP 服务器（Nix / C/C++ / Go / Python / Rust）
│   │   ├── git.nix       # Git 配置
│   │   ├── hyprland.nix  # Hyprland 详细配置（Lua 格式，configType = "lua"）
│   │   ├── niri.nix      # Niri 配置（KDL 格式，含配色；Home Manager 无 niri 模块，用 xdg.configFile）
│   │   ├── wm.nix        # ⭐ WM 的 HM 入口：按 osConfig.desktop.windowManager 派生 niri+theme-niri / hyprland+theme-hyprland 的 import（不再由 install_cn.sh 分支写死）
│   │   ├── fastfetch.nix # fastfetch 配置（JSONC，首次登录终端展示系统信息）
│   │   ├── rofi.nix      # Rofi 启动器（config.rasi 声明式安装 + powermenu 电源菜单脚本；现为回退后端）
│   │   ├── anyrun.nix    # anyrun 启动器（默认后端：装 pkgs.anyrun + 落配置 + 插件软链）
│   │   ├── anyrun/       # anyrun 配置（config.ron / style.css / applications.ron）
│   │   ├── theme-gtk.nix   # 用户级主题（GTK/图标，无条件导入）
│   │   ├── theme-hyprland.nix  # Hyprland 窗口配色（嵌套表写入 settings.config；由 wm.nix 按 WM 派生导入）
│   │   ├── theme-niri.nix    # Niri 窗口配色（xdg.configFile KDL 追加；由 wm.nix 按 WM 派生导入）
│   │   ├── pywal.nix     # pywal 取色服务（登录时从壁纸生成配色缓存）
│   │   ├── wallpaper-watcher.nix  # 壁纸监听器用户服务
│   │   └── input-method.nix  # Fcitx5 classicui Catppuccin 主题（用户态 xdg.configFile）
│   └── hosts/            # 主机特定用户配置（用户级）
│       ├── demo.nix     # 预置 demo 用户配置（与 hosts/demo/configuration.nix 对应）
│       └── <hostname>.nix  # 新主机用户配置（install_cn.sh 生成或手动创建，import ../common/default.nix + 覆盖；Demo 主机用 ../common/lite.nix 省空间）
├── secrets/              # 预留密钥目录（首发不带 secrets；需按 secrets/README.md 自行接入 agenix / sops-nix）
│   └── README.md         # 密钥管理说明（.gitignore 已排除 *.age / *.key）
├── scripts/              # 实用脚本
│   ├── install_cn.sh        # 交互式安装脚本
│   ├── install.sh     # 安装脚本（英文版本）
│   ├── update_cn.sh         # 更新 flake 并重建
│   ├── update.sh      # 更新脚本（英文版本）
│   ├── clean_cn.sh          # 清理 Nix store 与旧系统代
│   ├── clean.sh       # 清理脚本（英文版本）
│   ├── setup-disk_cn.sh     # 磁盘分区、格式化挂载与配置部署（加密可 -e 开启）
│   ├── setup-disk.sh  # 同上（英文版本）
│   ├── check-combos.sh   # 手动跑的 eval-only 组合矩阵（无主机组合的回归网，不进 flake 输出）
│   ├── wallpaper-color_cn.sh # 壁纸自动取色脚本
│   ├── wallpaper-color.sh # 壁纸取色脚本（英文版本）
│   ├── wallpaper-watcher_cn.sh # 壁纸变化监听器
│   └── wallpaper-watcher.sh # 壁纸监听器（英文版本）
├── lib/                  # flake 侧的公共文件（不参与 NixOS/HM 模块求值）
│   └── checks/           # 按主机生成的 checks（入口按 desktop.windowManager 分派）
│       ├── default.nix   # 遍历自动发现的主机，按 cfg.desktop.windowManager 分派；warn 提示 hyprland 但无 hyprland.lua
│       ├── niri.nix      # niri 主机：取 HM 真实写出的 config.kdl 跑 niri validate，结果落到 $out
│       └── hyprland.nix  # hyprland 主机：Hyprland --verify-config（主检，0.47+）/ luac -p（语法兜底）
├── wallpapers/           # 壁纸图片目录
│   ├── default.jpg       # 默认壁纸（中式深色主题）
│   └── README.md         # 壁纸说明及完整壁纸仓库地址
├── templates/            # 纯参考模板（install_cn.sh 不依赖，仅手写主机时参考）
│   └── host-template/
│       └── configuration.nix # 完整主机配置示例，手写主机时参考
├── docs/                 # 文档
│   ├── demo_cn.md              # Demo 主机快速安装指南（Hypervisor、QEMU、VMware、VirtualBox）
│   ├── demo.md                 # Demo 安装指南（英文）
│   ├── architecture_cn.md      # 架构说明
│   ├── architecture.md         # 架构说明（英文）
│   ├── CHANGELOG_cn.md         # 变更日志
│   ├── CHANGELOG.md            # 变更日志（英文）
│   ├── faq_cn.md               # 常见问题
│   ├── faq.md                  # 常见问题（英文）
│   ├── glossary_cn.md          # 术语对照表
│   ├── glossary.md             # 术语对照表（英文）
│   ├── migration_cn.md         # 迁移指南
│   ├── migration.md            # 迁移指南（英文）
│   ├── shortcuts_cn.md         # 快捷键参考
│   └── shortcuts.md            # 快捷键参考（英文）
├── flake.nix             # Flake 入口点
├── flake.lock            # 锁定版本
├── README.md             # 项目概述（英文）
├── README_cn.md          # 项目概述（中文）
└── LICENSE               # 许可证
```

> 命名规则：全库成对文件统一为「裸名 = 英文、`_cn` = 中文」—— 根目录 README、`docs/` 下 9 对文档、变更日志一致（`README.md` / `README_cn.md`、`faq.md` / `faq_cn.md`、`CHANGELOG.md` / `CHANGELOG_cn.md`）。英文占裸名是因为托管端首页固定渲染 `README.md`。

## 模块结构

### 系统模块 (`modules/`)

| 模块 | 描述 |
|------|------|
| `system/default.nix` | 基础系统配置（包、`nixfiles.locale` 语言开关、带中国镜像的 Nix 设置）。语言开关默认 `en_US`，同时决定 `i18n.defaultLocale`、字体是否含 CJK、`desktop.enableInputMethod` 默认值与 SDDM 日期格式；时区用标准 `time.timeZone`（`lib.mkDefault "UTC"`，由 `install_cn.sh --timezone` 写入主机配置）；不再定义 `environment.variables.LANG/LC_*`（locale 只由 `i18n` 一处产生） |
| `services/default.nix` | 服务模块入口（导入网络、安全、虚拟化） |
| `services/network.nix` | 网络配置（NetworkManager、DNS） |
| `services/security.nix` | 安全设置（防火墙、sudo） |
| `services/virtualisation.nix` | Docker（默认 false）+ Libvirt（默认 false）+ VMware/VirtualBox/QEMU guest agent（mkDefault true，自动探测） |
| `boot/default.nix` | UEFI 启动，使用 systemd-boot，保留 3 个启动项，静默启动参数 |
| `boot/plymouth.nix` | Plymouth 启动动画配置（配合 systemd initrd） |
| `input-method/default.nix` | Fcitx5 输入法（仅 Wayland）。`desktop.inputMethodEngine` 选档：`wowtype`（默认，WowType 整句拼音 `inputs.wowtype` + Catppuccin 主题 + WowType 工具）或 `pinyin`（最小档，只用 `fcitx5-chinese-addons` 拼音引擎，Wayland 原生应用走 text-input-v3）。fcitx5 内核、GTK/Qt IM 模块与 fcitx5-configtool 由 nixpkgs 的 `qt6Packages.fcitx5-with-addons` 包装统一提供，两档相同。pinyin 档的默认引擎写系统级 `/etc/xdg/fcitx5/profile`，wowtype 档由 Home Manager 的 `home/common/input-method.nix` 写用户级 profile。fcitx5 进程由 niri 的 `spawn-at-startup` 拉起 |
| `desktops/desktop.nix` | 桌面环境配置模块（动态选择窗口管理器与桌面 Shell）；`desktop.lockCommand` 按 `desktop.shell` 派生锁屏命令，供锁屏快捷键与 rofi 电源菜单共用 |
| `desktops/hyprland.nix` | Hyprland 系统级安装（programs.hyprland） |
| `desktops/niri.nix` | Niri 系统级安装（programs.niri） |
| `desktops/sddm.nix` | SDDM（仅 Wayland 模式，支持 Xwayland） |
| `desktops/shell-dms.nix` | DMS Shell 依赖 |
| `desktops/shell-noctalia.nix` | Noctalia Shell 依赖 |
| `desktops/theme-options.nix` | ⭐ 桌面主题可覆盖选项（纯 options，无 config）：`desktop.accentHex`（强调色，默认 `#3584e4`）、`desktop.inactiveHex`（非激活窗口色，默认 `#3d3d3d`）、`desktop.wallpaperPath`（默认壁纸）、`desktop.wallpaperColor.enable`（是否装 pywal 取色链路）、`desktop.unified-theme.{themeMode,dayStart,nightStart}`。全部是标量/布尔类型，主机 configuration.nix 可直接覆盖；**没有 `desktop.theme` 这种整体主题选择项**。SDDM / Niri / Hyprland / GTK 主题模块消费这些选项 |
| `desktops/unified-theme.nix` | 系统级主题（Qt/SDDM/环境变量/日夜切换），消费 theme-options 的 accentHex/inactiveHex |
| `system/fonts.nix` | 系统字体配置（Noto CJK、思源、文泉驿）、WPS Office CN 字体别名映射 |
| `hardware/bluetooth.nix` | 蓝牙设备配置 |
| `hardware/firmware.nix` | 额外固件支持（如 Intel WiFi、音频等） |
| `hardware/mouse.nix` | 鼠标配置（侧键支持） |
| `hardware/nvidia.nix` | NVIDIA 显卡驱动配置（`enable = lib.mkDefault false`，支持 open-kernel-module RTX 40+ 和 proprietary 两种路径） |
| `hardware/qemu-guest-agent.nix` | QEMU Guest Agent（`lib.mkDefault true`，hypervisor 自动探测启用） |
| `hardware/sound.nix` | 音频系统配置（rtkit + PipeWire + PulseAudio 兼容性） |

### Home Manager 模块 (`home/common/`)

| 模块 | 描述 |
|------|------|
| `default.nix` | **全量入口** —— import shell/fastfetch/rofi/anyrun/editor/cli/git/dev-lsp/pywal/wallpaper-watcher/input-method/shell-noctalia（正式主机使用，~4.5GB closure）。**不含** WM、apps、theme-gtk —— 这三者由主机自行 import |
| `lite.nix` | **精简入口** —— 仅 import shell/fastfetch/rofi/anyrun/cli/git（Demo 主机使用；跳过 editor/dev-lsp/pywal/wallpaper-watcher/input-method；cli.nix 还会依据系统层的 `devTools` / `wallpaperColor` 开关进一步裁剪） |
| `shell.nix` | Bash + Zsh + Starship 提示符（支持 pywal 动态配色；zsh 首次登录终端展示 fastfetch） |
| `fastfetch.nix` | fastfetch 配置（`xdg.configFile."fastfetch/config.jsonc"`，NixOS logo + OS/内核/窗口管理器/CPU/GPU/内存/磁盘等模块） |
| `rofi.nix` | Rofi 启动器（`xdg.configFile."rofi/config.rasi"` 引用 `home/common/rofi/config.rasi`；`powermenu` 脚本用 `rofi -dmenu` 提供锁屏/注销/重启/关机，锁屏项调用 `desktop.lockCommand`；activation 兜底生成 `~/.cache/current_wallpaper.rasi`）。启动器后端默认是 anyrun，本模块同时作为回退（`launcherBackend = "rofi"`）与电源菜单的实现 |
| `anyrun.nix` | anyrun 启动器（**默认启动器后端**）：装 `pkgs.anyrun`，用 `xdg.configFile` 落三份配置 —— `anyrun/config.ron`（尺寸/层级/插件/键位）、`anyrun/style.css`（GTK4 CSS，配色对齐 rofi 主题）、`anyrun/applications.ron`（`hide_description: false` 打开「名称 + 下一行说明」）；并把 `plugins/libapplications.so` 软链到 `${pkgs.anyrun}/lib/libapplications.so`（路径由 pkgs 派生，非硬编码） |
| `foot.nix` | foot 终端（HM `programs.foot.settings` → `~/.config/foot/foot.ini`；`enable` 同时装包，主机不要再自己列 foot）。字体 `JetBrainsMono Nerd Font:size=14`、`pad=8x8`、beam 无闪烁光标、Catppuccin-ish 深色调色板，选中色/光标色取自 `desktop.accentHex`。**不接 pywal**（pywal 从未写过 foot.ini；要跟壁纸变色应改用 include 叠加） |
| `editor.nix` | Neovim（treesitter 解析器由 `nvim-treesitter.withPlugins` 随包安装；LSP 用 `vim.lsp.config` / `vim.lsp.enable` 新 API 配置 nil_ls、clangd、gopls、pyright、rust_analyzer）、Emacs |
| `cli.nix` | CLI 工具集，按系统层开关分三档：基础（eza、bat、fd、rg、fzf、fastfetch、btop、zoxide、starship）；`devTools.enable` 追加 yazi（zoxide 集成）、dust、duf、tokei、hyperfine、procs、`home-manager` 命令行；`desktop.wallpaperColor.enable` 追加 imagemagick |
| `apps.nix` | GUI 应用（浏览器、办公、媒体） |
| `dev-lsp.nix` | 开发工具和 LSP 服务器（Nix: nil/nixpkgs-fmt；C/C++: clangd/clang-tools/cmake/ninja/gdb/lldb；Go: go/gopls；Python: python3/pyright；Rust: rustc/rust-analyzer/rustfmt/cargo） |
| `git.nix` | Git 全局配置 |
| `hyprland.nix` | Hyprland 详细配置（`configType = "lua"`：`settings.config` → `hl.config`、`settings.bind` → `hl.bind` + `hl.dsp.*`、`settings.window_rule` → `hl.window_rule`；**不再**通过 `hl.exec_cmd` 启动桌面 Shell —— 桌面 Shell 由 systemd 用户服务托管，两条启动路径会启动两个实例）。`settings.on`（Lua 模式下带 `_args` 的键会渲染成 `hl.on(...)`）仅在 `hl.on("hyprland.start")` 中 exec polkit 认证代理与 fcitx5（分别由 `desktop.polkitAgent` / `i18n.inputMethod` 推导，与 niri 生成器同源）；`hyprland.apps.{browser,editor,powerMenu,lock}` 设为 null 时跳过对应绑定（`lock` 默认取 `desktop.lockCommand`，即 shell 自带锁屏）；`hyprland.followMouse` 默认 `0`（关闭鼠标跟随），只有主机显式设置才生效；HM 生成 `~/.config/hypr/hyprland.lua` |
| `niri.nix` | Niri 配置入口（KDL 文本由 `niri-config.nix` 生成；Home Manager 没有 wayland.windowManager.niri 模块，因此以 xdg.configFile 落到 `~/.config/niri/config.kdl`）。喂入配色、`niri.apps` 应用命令、polkit 代理、显示器，以及按 `i18n.inputMethod` 推导出的 fcitx5 `spawn-at-startup`；桌面 Shell 交由 systemd 用户服务托管，不在此处 spawn；`niri.focusFollowsMouse` 默认 `false`，`focusFollowsMouseMaxScroll` 默认 `"0%"`（只聚焦已可见窗口），需主机显式打开 |
| `niri-config.nix` | Niri KDL 文本生成器（纯函数）：HM 用主机真实配置喂它；`checks.<host>-niri-config` 校验的就是这份文本（见 `lib/checks/niri.nix`），不存在参数副本 |
| `wm.nix` | ⭐ WM 的 HM 入口：`imports` 由 `osConfig.desktop.windowManager` 派生（niri → `niri.nix` + `theme-niri.nix`；hyprland → `hyprland.nix` + `theme-hyprland.nix`）。**install_cn.sh 不再按所选 WM 分支写入 import**，主机配置中只保留 option，从而避免「option 写的是 niri、HM 却 import 了 hyprland.nix」这类两处事实来源不一致的问题。同一台主机不要同时 import `wm.nix` 与单体的 `niri.nix`/`hyprland.nix` |
| `theme-gtk.nix` | 用户级主题（GTK/图标；由主机 import，不在 `default.nix` / `lite.nix` 里） |
| `theme-hyprland.nix` | Hyprland 窗口配色（以嵌套表写入 `settings.config` 的 `general.col` / `decoration`，与 `hyprland.nix` 深层合并；desktop 主机导入） |
| `theme-niri.nix` | Niri 窗口配色（`xdg.configFile."niri/config.kdl"` 追加 `general { accent = ...; inactive_window_opacity = ... }` KDL 块，与 `niri.nix` 同一 configFile 深层合并；laptop 主机导入） |
| `pywal.nix` | pywal 取色系统服务（oneshot + `RemainAfterExit`，优先 `wal -R` 恢复、失败回退 `wal -i`；取色后生成模糊背景 `~/.cache/blurred_wallpaper.png`（75% + blur 50x30）并写入 rofi 背景变量文件 `~/.cache/current_wallpaper.rasi`） |
| `wallpaper-watcher.nix` | 壁纸变化监听器用户服务（自动更新配色） |
| `input-method.nix` | WowType 档的用户级 Fcitx5 配置（`i18n.inputMethod.fcitx5.settings` 生成 `~/.config/fcitx5/profile` 与 classicui Catppuccin 主题）；demo 主机沿用 `en_US` 默认值，输入法关闭，因此不导入本文件 |

### 文档 (`docs/`)

| 文档 | 描述 |
|------|------|
| `hardware-compatibility_cn.md` | 硬件兼容性表（GPU / 音频 / 网络 / 蓝牙 / 存储 / 虚拟机 Guest Agent） |
| `hardware-compatibility.md` | 硬件兼容性表（英文） |
| `architecture_cn.md` | 架构说明 |
| `architecture.md` | 架构说明（英文） |
| `customize_cn.md` | 定制指南（加软件 / 服务 / 换默认编辑器 / 单机覆盖） |
| `customize.md` | 定制指南（英文） |
| `CHANGELOG_cn.md` | 变更日志 |
| `CHANGELOG.md` | 变更日志（英文） |
| `faq_cn.md` | 常见问题 |
| `faq.md` | 常见问题（英文） |
| `glossary_cn.md` | 术语对照表（中英对照与书写规范） |
| `glossary.md` | 术语对照表（英文） |
| `migration_cn.md` | 迁移指南 |
| `migration.md` | 迁移指南（英文） |
| `shortcuts_cn.md` | Hyprland/Niri 快捷键参考 |
| `shortcuts.md` | Hyprland/Niri 快捷键参考（英文） |

## Flake 结构

`flake.nix` 作为项目入口，定义了完整的构建环境：

### 输入源 (inputs)

| 输入 | URL | 说明 |
|------|-----|------|
| `nixpkgs` | `github:NixOS/nixpkgs/nixos-26.05` | NixOS 稳定版 |
| `home-manager` | `github:nix-community/home-manager/release-26.05` | Home Manager 与 nixpkgs 版本同步 |
| `wowtype` | `github:Gloridust/WowType/release` | WowType 智能拼音输入法（fcitx5 引擎）。`inputs.nixpkgs.follows = "nixpkgs"` 保证与系统共用同一份 fcitx5；锁版本可改用具体 tag，如 `github:Gloridust/WowType/v0.3.10`，升级执行 `nix flake update wowtype` |

### 全局配置 (nixConfig + outputs)

- **二进制缓存源**（即 substituters，命中顺序从高到低）:
  - 中科大镜像（推荐）: `https://mirrors.ustc.edu.cn/nix-channels/store`
  - 清华镜像: `https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store`
  - 官方源（备用）: `https://cache.nixos.org`
  - 自定义: 改 [`lib/cache.nix`](../lib/cache.nix)——清单的唯一事实来源，`flake.nix` 的 `nixConfig` 与 outputs 都从它 `import`，不要在 flake.nix 里再写一份地址
  - 为什么只留 3 个: 每个 substituter 都要为每个缺失路径单独查一次 narinfo（404 也是一次 HTTP 往返），镜像越多弱网尾延迟越高；Nix 不做延迟测速，加镜像不会自动变快，只会多一轮查询
- **建连超时**: `nix.settings.connect-timeout = 10`（秒）。Lix 的默认值是 `0` = 无限等待——镜像被墙/黑洞时，每个缺失路径的 narinfo 查询都会挂到内核 TCP 超时，表现为「nix 卡住不动」而不是快速换下一个源
- **签名 key 的三层下发路径**:
  - **第 1 层: flake.nix outputs let-block** — 作为 specialArgs 注入 `nixSubstituters` / `nixTrustedPublicKeys`
  - **第 2 层: modules/system/default.nix** — `nix.settings` 消费 specialArgs，写入部署后的系统 `/etc/nix/nix.conf`（声明式）
  - **Live ISO**: `/etc/nix/nix.conf` 不存在时，daemon 直接从 flake 的 `nixConfig` 读取 substituters 与 experimental-features（非 restricted，可以下发）。trusted-public-keys 属于 restricted setting，flake 无法下发，需手动写入 `/etc/nix/nix.conf`，或等 deploy 之后由 modules/system/default.nix 声明式写入。实际装机路径由 `scripts/setup-disk{,_cn}.sh` 在 clone 仓库之后 `source scripts/lib/nix-cache_cn.sh`（英文安装脚本用 `nix-cache.sh`）写入 Live 环境的 `/etc/nix/nix.conf`（shell 侧有两份副本，两份都要与 `lib/cache.nix` 手工同步）
  - `nixConfig` 里**不写** `trusted-public-keys` —— 该设置属于 restricted setting，flake 级下发会被 Nix 8.x+ 静默忽略，并打印 `ignoring untrusted flake configuration setting` 警告
- **实验性功能**: 启用 `nix-command` 与 `flakes`（`nixConfig.experimental-features` 非 restricted，可由 flake 下发）
- **存储优化**: `auto-optimise-store` 属于 restricted setting，不能由 flake 的 nixConfig 下发（会输出 "ignoring the client-specified setting" 警告），因此改由系统配置 `modules/system/default.nix` 设置

### 主机自动发现与 mkHost

`flake.nix` 通过 `builtins.readDir ./hosts` 枚举 `hosts/` 下的所有子目录（排除 `common`，以及 `-f/--reconfigure` 备份出来的 `<host>_backup_<时间戳>` 目录），再由 `lib.foldl'` 批量生成 `nixosConfigurations`。**新建 `hosts/<host>/configuration.nix` 后，该主机会自动出现在配置列表中，无需修改 flake.nix。**

```nix
# flake.nix outputs 内
hostDirs = lib.filterAttrs
  (_: t: t == "directory" && _ != "common" && !(lib.hasInfix "_backup_" _))
  (builtins.readDir ./hosts);

mkHost = name: nixpkgs.lib.nixosSystem {
  system = "x86_64-linux";
  modules = [
    ./hosts/${name}/configuration.nix   # 主机配置（包含 users.users + home-manager.users 声明）
    home-manager.nixosModules.home-manager
    { home-manager.extraSpecialArgs = { inherit inputs; };
      home-manager.sharedModules = [
        { nixpkgs.config.allowUnfree = true; }
        # 不再需要注册 desktop.windowManager / desktop.shell 到 HM 模块系统：
        # HM 模块（hyprland.nix / niri.nix）直接读 osConfig.desktop.shell（NixOS config 树），
        # host configuration.nix 里的 desktop.shell override 两边同步。
      ]; }
  ];
  specialArgs = { inherit inputs; nixSubstituters = substitutersCN; nixTrustedPublicKeys = trusted-public-keys; };
};

nixosConfigurations = lib.foldl' (acc: name: acc // { ${name} = mkHost name; }) {} (lib.attrNames hostDirs);
```

## 调用拓扑

下图展示了从 `flake.nix` 声明到运行时由 Hyprland/Niri 启动桌面 Shell 的完整调用链。**两套相互独立的模块系统（NixOS 与 Home Manager）** 通过 `home-manager.nixosModules.home-manager` 桥接：`sharedModules` 只注入 `allowUnfree`，desktop option 则直接从 NixOS config 树读取。

```mermaid
%%{init: { "flowchart": { "nodeSpacing": 55, "rankSpacing": 60 }, "themeVariables": { "fontSize": "22px", "fontFamily": "Segoe UI, PingFang SC, Microsoft YaHei, sans-serif", "nodeTextColor": "#2a2a2a", "edgeLabelBackground": "#ffffff", "edgeLabelColor": "#333333", "subgraphTitleColor": "#4a90a8" } } }%%
flowchart LR
    subgraph FLAKE["Flake 入口"]
        A["flake.nix<br/>readDir ./hosts"] --> B["nixosConfigurations<br/>demo / alice / ..."]
    end

    subgraph NIXOS["NixOS 模块系统"]
        direction TB
        B --> C["mkHost<br/>lib.nixosSystem"]
        C --> D["hosts/demo/<br/>configuration.nix<br/>desktop.windowManager = niri<br/>desktop.shell = noctalia"]
        D --> D1["modules/system<br/>包 / 字体 / nix settings"]
        D --> D2["modules/services<br/>Docker mkDefault false"]
        D --> D3["modules/hardware<br/>NVIDIA mkDefault false"]
        D --> D4["modules/desktops<br/>theme-options mkDefault"]
        D --> D5["modules/input-method<br/>WowType"]
    end

    subgraph HM["Home Manager 模块系统"]
        direction TB
        E["home-manager.users.demo<br/>(HM 注册为 NixOS 模块)"] --> F["home/hosts/<br/>demo.nix<br/>import common/lite.nix"]
        F --> G["home/common/<br/>lite.nix<br/>shell / niri / cli / apps"]
    end

    subgraph RUNTIME["运行时"]
        SDDM["SDDM"] --> WM["Niri / Hyprland"] --> SHELL["桌面 Shell"]
    end

    D -- "读 osConfig.desktop" --> G
    D4 -- "消费 accentHex" --> D1
    WM -- "动态选 windowManager" --> D4
    F -.->|HM 独立模块系统| G

    style FILL fill:#f0f4f8,stroke:#4a90a8,stroke-width:2px,color:#2a2a2a
    style NIXOS fill:#fff8f5,stroke:#c97e5e,stroke-width:2px,color:#2a2a2a
    style HM fill:#f5fff5,stroke:#5ea87e,stroke-width:2px,color:#2a2a2a
    style RUNTIME fill:#fffdf0,stroke:#c9a54e,stroke-width:2px,color:#2a2a2a
```

> **为什么 Home Manager 模块读 `osConfig.desktop.shell` 而不是自己注册同名 option？**
> NixOS 和 Home Manager 是**两套独立的模块系统**，同名 option 不会跨系统合并（cross-system merge）。HM 将 `osConfig` 硬编码指向 NixOS config 树（由 specialArg 自动注入），直接读取主机 configuration.nix 中写入的值，两层因此保持同步，无需通过 sharedModules 注册。

> **用户名已下沉到各主机**：自 v0.1.0 起，mkHost 不再声明 `home-manager.users.${USERNAME}`，改由每台主机的 `configuration.nix` 自行声明 `users.users.<name>` 与 `home-manager.users.<name> = import ../../home/hosts/<hostname>.nix`。

### 输出 (outputs)

- **nixosConfigurations**: 由 `builtins.readDir` 自动发现 `hosts/*` 子目录生成；仓库预置 demo 主机，新主机由用户通过 install_cn.sh 生成
- **demo 主机 hypervisor 自动适配**: `hosts/demo/configuration.nix` import `modules/hardware/disk-auto.nix`，在 **求值期**（而非运行时）用 `builtins.readFile` 读取 DMI (`/sys/class/dmi/id/*`)，并用 `builtins.pathExists` 检查 `/dev/vda` `/dev/sda` `/dev/nvme0n1`，自动选中匹配的 `disk-qemu.nix`（QEMU/KVM）/ `disk-sata.nix`（VMware SATA + VirtualBox）/ `disk-vmware-nvme.nix`（VMware NVMe）。**为什么不能用 mkDefault？** NixOS 的 fileSystems 在求值期即为静态（不像 qemu-guest-agent 那样可由 systemd 服务在运行时自动判断 hypervisor），disk-auto.nix 相当于在启动前最后一刻作出判断。Guest Additions 层（qemu-guest-agent / open-vm-tools / VirtualBox Guest Additions）统一使用 mkDefault，分别在 `modules/services/virtualisation.nix` 与 `modules/hardware/qemu-guest-agent.nix` 中声明。在真实机器上，由 `nixos-generate-config` 生成的 hardware-configuration.nix 会覆盖 disk-auto.nix 的值
- **checks**: `nix flake check` 自动对所有 `nixosConfigurations` 执行求值与构建；此外还显式定义了 `checks.<system>` attrset，由 `lib/checks/` 按主机生成 —— 入口遍历自动发现的主机，并在 hyprland 主机缺少 hyprland.lua 时通过 `lib.warn` 提示（warn 挂在 `{ }` 上以强制求值，不会静默消失）。分派规则：
  - **niri 主机**：产出 `<host>-niri-config` —— 取该主机 HM **真实写出的** `niri/config.kdl` 文本（支持 `.text` / `.source`，仅限声明式路径），用该主机自己的 `pkgs.niri` 执行 `niri validate`，校验通过的 KDL 落盘到 `$out`，便于 diff
  - **hyprland 主机**：产出 `<host>-hyprland-config` —— 主检为 `Hyprland --verify-config -c <file>`（0.47+ schema 校验），兜底为 `luac -p`（仅检查 Lua 语法，失败不阻断 check，但会在 stderr 输出 WARN）。sandbox 中设置 `HOME/XDG_RUNTIME_DIR/XDG_CONFIG_HOME=$TMPDIR`，以避免写入 store
  - 其类型是 `attrsOf (attrsOf derivation)`，而非 nixosSystem；部署路径不读取 checks，因此不受影响

### 组合覆盖与验证边界

四种组合（niri|hyprland × dms|noctalia）**不依赖预演验证，而依赖真实装机验证**：用户在 `install_cn.sh` 里选择哪种组合，那台机器就会完整跑一遍求值 → 构建 → 运行时。装机同时覆盖了任何求值手段都触及不到的问题（合成器无法启动、桌面 Shell 不自动启动、IME 无法切换、键位冲突）。

覆盖状态的真实来源是「有机器在跑」，而不是「已经测过」：

| 组合状态 | 覆盖强度 |
|---|---|
| 有主机、且跟着 HEAD 更新 | 最强（每次 `nixos-rebuild` 都是一次完整回归） |
| 有主机、但钉在旧 revision | 只覆盖那个 revision，对 HEAD 无意义 |
| 没有主机 | **零** |

**没有主机的组合在 HEAD 上没有求值覆盖 —— 这是有意取舍，而非遗漏。** 本仓库不为这些组合建立四主机矩阵：`install_cn.sh` 本身就会执行 `nix flake check`，若把矩阵塞进 `checks`，每次装机都要为额外的若干套系统付出实例化成本，而装机路径恰恰最不该增加成本。

替代手段是 `scripts/check-combos.sh`（手动执行、eval-only，只强制 `toplevel.drvPath`，不构建）。触发时机：执行 `nix flake update` 之后、改动 `modules/desktops/*` 或 `home/common/{wm,hyprland,niri,theme-*,shell}.nix` 之后，以及发版之前。

### 添加新主机

**方法 1：使用 install_cn.sh（推荐）**

```bash
# install_cn.sh 没有 SUDO_USER 感知：用 sudo 运行会把仓库里的文件变成 root 所有，
# 之后普通用户 git add/commit 会报 permission denied，收尾请 chown 回来
sudo bash ./scripts/install_cn.sh
sudo chown -R "$USER" ~/nixfiles
```

脚本将引导您依次完成：
1. 输入用户名、主机名、Git 信息
2. 选择主机类型（Desktop/Laptop/Server）
3. 选择窗口管理器（Hyprland/Niri）
4. 选择桌面 Shell（DMS Shell / Noctalia Shell）
5. 选择 polkit 代理（KDE/Hyprland）
6. 自动生成 `hosts/<hostname>/configuration.nix` 与 `home/hosts/<hostname>.nix`，随后 `git add` 这两个新文件（**不修改任何已跟踪文件**）

**方法 2：手动**

1. `mkdir -p hosts/<hostname>` 并创建 `hosts/<hostname>/configuration.nix`（参考 `templates/host-template/`）
2. 在该文件内声明 `users.users.<username>` 和 `home-manager.users.<username> = import ../../home/hosts/<hostname>.nix`
3. 在 `home/hosts/<hostname>.nix` 写 HM 用户配置（import `../common/default.nix` 全量入口并叠加自定义覆盖；Demo 主机改用 `../common/lite.nix` 精简入口以节省空间）
4. `nixos-generate-config --show-hardware-config > hosts/<hostname>/hardware-configuration.nix` 生成硬件配置（可选，不入库）
5. `git add hosts/<hostname> home/hosts/<hostname>.nix`——**flake.nix 会自动发现，无需修改**

## 配置流程

1. `flake.nix` → 定义输入、输出与中国镜像
2. 主机 `configuration.nix` → 导入系统模块
3. 系统模块 → 配置系统服务与软件包
4. Home Manager → 导入用户模块
5. 用户模块 → 配置用户级设置

## 主要功能

### 中国镜像配置

二进制包从中国镜像下载，以提升下载速度。清单只在一处维护——`lib/cache.nix`：

```nix
# lib/cache.nix —— 缓存源清单的唯一事实来源
{
  substitutersCN = [
    "https://mirrors.ustc.edu.cn/nix-channels/store"  # 中科大（推荐）
    "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"  # 清华
    "https://cache.nixos.org"  # 官方（备用）
  ];
  substitutersGlobal = [ "https://cache.nixos.org" ];  # 海外档：只留官方
}
```

`flake.nix` 的 outputs 与 `modules/system/default.nix` 的 fallback 都 `import ./lib/cache.nix`，因此加镜像只需改这一个文件。

`lib/cache.nix` 提供两档：`substitutersCN`（国内，默认）与 `substitutersGlobal`（只留官方源）。选哪档由主机配置的 `nixfiles.cache.region = "cn" | "global"`（默认 `cn`）决定，`trusted-public-keys` 两档共用——国内镜像都是官方源的反代，签名仍是官方私钥，global 档不需要额外公钥。`install_cn.sh --cache-region=global` 会在**新生成**的主机配置里写入这一行，已有配置不改写（只提示手加）。

> 为什么必须走 option 而不是在主机里直接覆盖 `nix.settings.substituters`：该选项在 `modules/system/default.nix` 里已有唯一的 `mkForce` 定义（压掉 nixpkgs 的 `mkAfter`），主机侧再写一个 `mkForce` 会**同优先级拼接**（`listOf` 的 merge 是 `concatLists`，不报错）产生重复源。option 路线保持"单一定义"，优先级链不必调整。

> `flake.nix` 的 `nixConfig` **不能**引用 `lib/cache.nix`：它在读取 flake 元数据阶段就要定值，写 `(import ./lib/cache.nix).substitutersCN` 会报 `flake configuration setting 'extra-substituters' is a thunk`。因此该处的缓存源声明已整体删除（不改成字面量 —— 那会重新长出第三份需要手工同步的列表，而 `cache-sources-sync` check 只覆盖两个 setup-disk 的降级块）。
>
> 安装期间真正决定下载源的是 `scripts/lib/nix-cache_cn.sh` 写入 `/etc/nix/nix.conf` 的那份配置——它是清单在 shell 侧的两份副本之一（另一份是英文安装脚本用的 `nix-cache.sh`），改 `lib/cache.nix` 时两份都要同步。

### 壁纸自动取色系统

本配置包含一套基于 `pywal` 的壁纸自动取色系统：

- **功能**: 从壁纸提取颜色，并动态应用到：
  - 终端（alacritty、kitty、foot）
  - Shell 提示符（Starship）
  - Neovim/Emacs 编辑器
  - GTK/Qt 应用

- **脚本**:
  - `scripts/wallpaper-color_cn.sh`: 壁纸颜色提取主脚本
  - `wp-color -s <壁纸>`: 设置指定壁纸并取色
  - `wp-color -d` / `wp-random`: 从 `~/Pictures/Wallpapers/` 随机选择壁纸并取色
  - `wp-color -a`: 应用当前配色（不更换壁纸、不重新取色）
  - `wp-color -l` / `wp-color -c`: 列出可用壁纸 / 查看当前配色

- **集成**:
  - 颜色存储在 `~/.cache/wal/`
  - 在 `home/common/shell.nix` 中自动加载（bash/zsh 的 `source colors.sh`）
  - **只覆盖终端与 Starship**；Noctalia / DMS Shell 各自从壁纸取色，不读取 `~/.cache/wal`
  - 整条链路受 `desktop.wallpaperColor.enable` 控制（demo 主机设为 `false`：不安装 pywal/imagemagick/python3，`wp-*` 别名与 rofi 模糊背景均不可用）

### 日夜主题切换

统一主题系统支持日夜主题自动切换：

- **功能**: 按时间在浅色与深色主题之间自动切换
  - 日间模式（6:00-18:00）：Adwaita（浅色）
  - 夜间模式（18:00-6:00）：Adwaita-dark

- **命令**:
  - `theme-auto`: 根据当前时间自动切换
  - `theme-dark`: 强制深色模式
  - `theme-light`: 强制浅色模式

- **配置**（在主机配置中）：
  ```nix
  desktop.unified-theme = {
    themeMode = "auto";    # dark/light/auto
    dayStart = 6;          # 白天开始时间
    nightStart = 18;       # 夜晚开始时间
  };
  ```

- **实现**:
  - 由 `modules/desktops/unified-theme.nix` 管理
  - 通过 `pkgs.writeScriptBin` 创建脚本
  - 主题应用于 GTK、Qt、桌面 Shell 与 SDDM

### 桌面配置模块

桌面配置模块 `modules/desktops/desktop.nix` 支持动态选择窗口管理器、桌面 Shell 与 polkit 代理：

- **配置选项**:
  ```nix
  desktop = {
    windowManager = "niri";       # 必填（无默认值）: "niri" 或 "hyprland"
    shell = "noctalia";           # 必填（无默认值）: "noctalia" 或 "dms"
    enableInputMethod = true;     # 默认跟随 nixfiles.locale（zh_CN → true，en_US → false），可显式覆盖
    inputMethodEngine = "wowtype"; # 可选: "wowtype"（完整档）或 "pinyin"（最小档）
    polkitAgent = "kde";          # 可选: "kde" (polkit-kde-agent-1) 或 "hyprland" (hyprpolkitagent)
    lockCommand = "noctalia-shell ipc call lockScreen lock"; # 可选：默认按 desktop.shell 派生，锁屏快捷键与电源菜单共用
  };
  ```

- **窗口管理器与桌面 Shell 的组合支持**:
  | 窗口管理器 | 桌面 Shell | 说明 |
  |-----------|-----------|------|
  | hyprland | dms | 轻量级组合，性能优先 |
  | hyprland | noctalia | 现代化集成体验 |
  | niri | dms | 轻量级组合，适合笔记本 |
  | niri | noctalia | 现代平铺 + 集成 Shell |

- **polkit 代理选择**:
  | 选项 | 包 | 说明 |
  |------|-----|------|
  | kde | `kdePackages.polkit-kde-agent-1` | KDE 风格的权限代理，功能完整 |
  | hyprland | `hyprpolkitagent` | Hyprland 原生代理，更轻量 |

- **锁屏命令**:
  `desktop.lockCommand` 默认按 `desktop.shell` 查表（noctalia → `noctalia-shell ipc call lockScreen lock`，DMS → `dms ipc call lock lock`，缺键在求值期 `throw`）；`niri.apps.lock` / `hyprland.apps.lock` 与 rofi 电源菜单的「锁屏」项共用它，不安装 hyprlock / swaylock。

- **鼠标跟随聚焦**:
  `niri.focusFollowsMouse`（默认 `false`）与 `hyprland.followMouse`（默认 `0`）是 Home Manager 选项，默认关闭；`install_cn.sh` 生成的主机不写这两个选项，仓库当前唯一打开处是 `home/hosts/demo.nix:49`。niri 开启后在该 `input` 块里生成 `focus-follows-mouse max-scroll-amount="0%"`。

- **Qt6 主题工具**:
  - `adwaita-qt`: Qt6 Adwaita 主题
  - `adwaita-qt`: Qt5 Adwaita 主题（兼容性）
  - `gnome.adwaita-icon-theme`: Adwaita 图标主题
  - `gnome.gnome-themes-extra`: GTK 主题支持

- **实现**: 按配置动态导入相应模块，无需手动修改 imports

### 壁纸自动取色（pywal）

本配置使用 `pywal` 从壁纸提取颜色，并应用到各类应用：

- **命令**:
  - `wp-color -s <wallpaper>`: 设置壁纸并取色
  - `wp-color -d` / `wp-random`: 从壁纸目录随机选择并取色
  - `wp-color -a`: 应用当前配色（不更换壁纸、不重新取色）
  - `wp-color -l` / `wp-color -c`: 列出可用壁纸 / 查看当前配色

- **壁纸目录**:
  - 项目: `wallpapers/`
  - 用户: `~/Pictures/Wallpapers/`（由 `home.file` 在 activation 时从项目 `wallpapers/` 投递，见 `home/common/shell.nix:21-22`；Noctalia 的 `wallpaper.directory` 指向它）
  - 默认: `default.jpg`（中国风雄伟山河深色调）
  - **SDDM 登录背景随机**（`desktop.sddm.rotateBackground = true`）:
    - 源为 `~/Pictures/Wallpapers/`；家目录**保持 0700**，greeter 无法遍历
    - 开机时由 `sddm-wallpaper-sync`（root）把图片同步到 `/var/lib/sddm-wallpapers/`（0755，greeter 可读）：先 staging 再原子替换，源为空或不存在时保留旧副本
    - `sddm-wallpaper-pick` 从中随机选取一张，原子替换 `/run/sddm-wallpaper/current`；主题的 `Background` 指向该链接（`theme.conf.user` 位于只读 store 中，只能替换其指向的文件）
    - 边界：每次**开机**更换一张；同一次 boot 内注销回登录界面不会更换；多显示器显示同一张图

- **自动监听器**:
  - 后台服务 (`wallpaper-watcher`) 监控壁纸变化
  - 通过桌面 Shell 的 GUI 更改壁纸时，自动触发配色更新

- **应用范围**:
  - 终端（Alacritty、Kitty、Foot）
  - Starship 提示符
  - Neovim 编辑器
  - **不包括** DMS Shell / Noctalia Shell —— 两者各有独立的壁纸与取色实现，
    与 pywal 的 `~/.cache/wal` 互不相通。若要让桌面 Shell 跟随壁纸，请使用其自身的
    壁纸设置（Noctalia v4 的 `wallpaper.directory` 由 `home.file` 在 activation 时
    投递，见 `home/common/shell.nix:21-22`；选项本身定义在 `home/common/shell-noctalia.nix:31`）

- **开关**: `desktop.wallpaperColor.enable`（默认 `true`）；设为 `false` 时
  系统级 pywal/imagemagick/python3 与用户级 imagemagick 均不安装，
  `home/common/pywal.nix` / `wallpaper-watcher.nix` 也不会被 demo 的 lite.nix 导入

- **实现**:
  - 脚本: `scripts/wallpaper-color_cn.sh`
  - 监听器: `scripts/wallpaper-watcher_cn.sh`
  - 用户服务: `home/common/wallpaper-watcher.nix`

### 仅支持 Wayland

本配置仅支持 Wayland/Xwayland，不支持纯 X11 会话：

- SDDM 以 Wayland 模式运行
- 启用 Xwayland 以兼容 X11 应用
- 移除 Xorg 工具，改用 Wayland 原生工具（wlr-randr）

### 包分层

系统级 / 用户级 / 桌面 / 开发 各层落在哪个文件、怎么新增，见 [定制指南](customize_cn.md)。包清单只在代码里维护一份，这里不再保留副本。

### 字体配置

本配置提供完善的中文字体支持，并针对 WPS Office CN 做了优化：

- **字体模块**: `modules/system/fonts.nix`
- **默认字体**: Noto Sans（英文），通过 FontConfig fallback 支持中文
- **基础字体包**:
  - `noto-fonts` - Noto 基础字体
  - `noto-fonts-color-emoji` - Noto 彩色 Emoji 字体（替代已弃用的 `noto-fonts-emoji`）
- **中文字体包**:
  - `noto-fonts-cjk-sans` - Noto CJK 无衬线字体（已替代 `noto-fonts-cjk`）
  - `noto-fonts-cjk-serif` - Noto CJK 衬线字体
  - `source-han-sans` - 思源黑体
  - `source-han-serif` - 思源宋体
  - `source-han-mono` - 思源等宽
  - `wqy_microhei` - 文泉驿微米黑
  - `wqy_zenhei` - 文泉驿正黑
- **编程字体包**:
  - `jetbrains-mono` - JetBrains Mono 等宽字体
  - `nerd-fonts.jetbrains-mono` - JetBrains Mono Nerd Font（终端/编辑器图标支持）
  - `fira-code` - Fira Code 编程字体（连字支持）
  - `source-code-pro` - Source Code Pro 编程字体
  - `iosevka` - Iosevka 编程字体（高度可定制）
- **图标字体**:
  - `font-awesome` - Font Awesome 图标字体
- **其他字体**:
  - `ipaexfont` - IPA 日文字体

- **字体别名映射**（WPS Office CN 兼容）:
  - SimSun → Noto Serif CJK SC
  - SimHei → Noto Sans CJK SC
  - Microsoft YaHei → Noto Sans CJK SC
  - KaiTi → Noto Serif CJK SC
  - FangSong → Noto Serif CJK SC
  - STSong/STHeiti/STKaiti/STFangsong → Noto Serif/Noto Sans CJK SC

- **WPS Office CN**: 中国版办公套件，内置中文字体，对国内常用文档格式的兼容性更好

### 拼写检查器

系统级提供拼写检查支持：

- **拼写检查引擎**: `nuspell`（比 Hunspell 快 3 倍，完全兼容 Hunspell 词典格式）
- **英语词典**: `hunspellDicts.en-us`（美国）、`hunspellDicts.en-gb-ise`（英国）

> **注意**: Nuspell/Hunspell 不支持中文拼写检查，因为其分词机制基于空格与字母边界，无法处理连续的中文字符。中文拼写检查建议使用 LanguageTool 或其他专门的中文分词工具。

### kdePackages/qt6Packages 前缀

在 NixOS 中，部分 Qt/KDE 包需要加上 `kdePackages` 或 `qt6Packages` 前缀：

- `qt6Packages.qtwayland`
- `qt6Packages.fcitx5-configtool`
- `qt6Packages.fcitx5-chinese-addons`
- `kdePackages.polkit-kde-agent-1`
- `adwaita-qt`
- `qt6Packages.qtmultimedia`
- `qt6Packages.fcitx5-qt`

### Lix 高性能 Nix 实现

本配置采用 **Lix** 作为 Nix 包管理器的替代实现：

- **Lix 优势**:
  - 比原生 Nix 更快（尤其在求值与获取场景）
  - 完全兼容 Nix 所有功能（flakes、nix-command 等）
  - 社区驱动，持续活跃开发
  - 使用 C++ 重写，性能更优

- **配置方式**:
  ```nix
  # 使用 Lix（nixpkgs 中的 pkgs.lix 属性）
  nix.package = pkgs.lix;
  ```

- **Overlay 配置**: 通过 `nixpkgs.overlays` 确保依赖 Nix 的工具（如 nixpkgs-review、nix-eval-jobs）也改用 Lix

- **验证安装**:
  ```bash
  nix --version
  # 输出: nix (Lix, like Nix) 2.x.x
  ```

### 鼠标绑定与侧键

Hyprland 的鼠标绑定写在同一份 Lua 配置的 `settings.bind` 中，通过第三个参数 `{ mouse = true; }` 标记为鼠标事件（自 0.55 起 `bindm` 已并入 `hl.bind`）：

```nix
bind = [
  (kb "SUPER + mouse:272" "hl.dsp.window.drag()" { mouse = true; })
  (kb "SUPER + mouse:273" "hl.dsp.window.resize()" { mouse = true; })
  (kb "SUPER + mouse:274" "hl.dsp.window.float({ action = \"toggle\" })" null)
];
```

即：`Super + 左键拖动` 移动窗口，`Super + 中键拖动` 调整窗口大小，`Super + 右键` 切换浮动状态。

- **实现模块**: `home/common/hyprland.nix`（用户级绑定）
- **侧键（Button 8/9）**: 当前尚未绑定任何 dispatcher，因此 Hyprland 不会拦截，事件会直接透传给应用，Nemo / Firefox 的后退/前进开箱即用；如需改为其它动作，在 `settings.bind` 中增加 `"mouse:8"` / `"mouse:9"` 绑定即可

- **鼠标按钮编号**:
  - Button 1: 左键
  - Button 2: 中键（滚轮按下）
  - Button 3: 右键
  - Button 4/5: 滚轮上下滚动
  - Button 6/7: 滚轮倾斜（部分鼠标）
  - Button 8/9: 侧键（后退/前进）

- **支持的应用**:
  - Nemo 文件管理器：后退/前进目录
  - Firefox/Chrome 浏览器：后退/前进页面
  - 其他 GTK/Qt 应用

## 密钥管理

`secrets/` 目录预留给 agenix 密钥管理（`.age` 加密文件），但当前 flake 未启用 agenix 模块；使用前需按 `secrets/README.md` 集成相应输入与模块。

## 构建流程

### 初始安装

全新安装（NixOS ISO 环境，需 root 权限）：`setup-disk_cn.sh` 挂载目标磁盘后把仓库克隆到 `/mnt/etc/nixos`（已有 `.git` 时改走 `git pull --ff-only`），再以 `-y` 模式调用 `install_cn.sh`——它先写 `hosts/<主机名>/configuration.nix` 与 `home/hosts/<主机名>.nix`、`git add` 新文件，再调 `nixos-generate-config`（`/mnt` 已挂载时带 `--root /mnt`）落盘 `hardware-configuration.nix`，最后做一次**单主机求值验证**（只强制 `config.system.build.toplevel.drvPath`，不执行构建）。

> **单主机求值验证为什么用 `.drvPath`**：NixOS 的 option 求值是逐 option 惰性的，强制一个开销很小的叶子（如 `config.networking.hostName`）只会求值那一个 option，`environment.systemPackages` / `boot.*` / HM 子模块中的错误都不会被触发；只有 `toplevel` 才会遍历整棵模块树。用 `.drvPath` 而非 `nix build`，意味着只做实例化、不做 realisation，而紧接着执行的 `nixos-install` 本来就要完成同一件事。
>
> **为什么这条命令必须带 `timeout` 和 `</dev/null`**（早期版本漏了，导致实机会无限期挂起）：首次求值需要先把 `github:nixpkgs` / `github:home-manager` 拉进本地 store，而 `setup-disk_cn.sh` 刚 clone 完就调用本脚本，此时 `nix` 从未拉取过这些输入，一旦 github 不可达就会卡在 TCP 重试中；同时，在非 trusted user 下，`flake.nix` 的 `nixConfig`（现只剩 `experimental-features`）同样会在 stdin 上要求确认。因此需要：`timeout -k 5 120`（`EVAL_TIMEOUT` 可覆盖）、`</dev/null` 隔离 stdin、`--option accept-flake-config true` 直接不触发该确认、`--no-write-lock-file` 不碰锁文件。**超时按「跳过」处理，并与失败分开提示**——超时不是配置错误，不能让用户去排查并不存在的语法问题。失败与超时都只 `warn`，绝不阻断流程：硬件配置可能缺失，Live ISO 的 substituters 也可能不完整。另外只捕获 stdout（drvPath），stderr 直通终端——否则下载进度与那句确认会被 `$( … )` 吞掉，故障就会表现成「完全没有输出」。
>
> 全仓库检查仍保留为可选（`nix flake check --no-build`；加 `--no-build` 是为了不构建 checks，避免把 niri / Hyprland 闭包拖进 Live ISO）。

`flake.lock` 已入库，无需额外锁定。完整前置条件、参数表与故障分诊见 [快速上手](getting-started_cn.md)，这里只留命令骨架：

```bash
# 全新装机（ISO 环境无需预先 clone；两个脚本入库权限是 644，没有执行位，必须用 bash 调用）
sudo bash ./scripts/setup-disk_cn.sh <disk> <hostname> <username>
cd /mnt/etc/nixos && sudo nixos-install --flake .#<hostname>

# 已有系统，仅生成主机配置
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git && cd nixfiles
sudo bash ./scripts/install_cn.sh
```

`-T/-W/-S` 分别指定主机类型（`desktop`/`laptop`/`server`）、窗口管理器（`hyprland`/`niri`）与桌面 Shell（`dms`/`noctalia`）。省略时脚本会在交互式终端中提示选择（回车即采用默认值）；使用 `-y` 或 stdin 非终端时，回退到默认的 `desktop`/`niri`/`noctalia`；非法取值会直接报错。`install_cn.sh` 只写配置，最后一步的 `nixos-rebuild switch` 要自己执行。

### 系统更新

安装完成后，若修改了任何 Nix 模块，可直接用以下命令更新系统：

```bash
# 更新系统（修改 modules/ 目录后使用）
sudo nixos-rebuild switch --flake .#<hostname>

# 更新 Home Manager 用户配置（修改 home/ 目录后使用；Home Manager 作为 NixOS 模块运行，随系统重建一并激活）
sudo nixos-rebuild switch --flake .#<hostname>

# 更新 flake 输入（升级依赖版本如 nixpkgs）
nix flake update

# 使用脚本一键更新（包含 flake update 和系统重建）
./scripts/update_cn.sh
```

### 磁盘安装声明

- `modules/hardware/disk-layout.nix`：与桌面**无关**的 `disk.*` option
  （`device` / `espSize` / `rootFsType` / `swapMode` / `swapSize` /
  `bootMode` / `labelPrefix` / `encrypted`），并以 `mkDefault`
  派生引导方式与 swapfile 配置
- 引导方式实际**只有 UEFI**：`disk-layout.nix` 的 `efi` 分支 `mkDefault` 出
  `systemd-boot.enable = true`，`bios` 分支 `mkDefault` 出 `grub.enable = true`，
  但 `modules/boot/default.nix` 里的 `systemd-boot.enable = true` /
  `grub.enable = false` 是**普通定义**，优先级高于 `mkDefault`，所以 bios 分支
  会被覆盖掉、永远不会生效（`setup-disk_cn.sh` 也只建 GPT + ESP，不设 `bios_grub`）
- 分区本身由 `scripts/setup-disk_cn.sh` 负责（`parted` + LVM + `mkfs`），
  本模块**不参与分区**，只决定引导方式与 swap
- `fileSystems` 有两个来源：`hosts/demo/` 这类 VM 精简主机来自
  `modules/hardware/disk-auto.nix` / `disk-*.nix`（`by-label`）；真实主机来自
  `setup-disk_cn.sh` → `install_cn.sh` 生成的 `hardware-configuration.nix`（`by-uuid`，
  普通优先级，可覆盖 `mkDefault`），两者并不冲突
- **不使用 disko**：曾评估过 disko 声明式安装（`diskoConfigurations` +
  `install-disk.sh`），因在真机上反复卡在 LVM / 残留状态 / `getFlake` 求值问题上而被移除，
  安装路径统一收敛到脚本式的 `setup-disk_cn.sh`

### 验证与回滚

```bash
# 检查配置语法（只求值，不构建 checks）
nix flake check --no-build

# 无主机组合的回归网（手动，eval-only，不构建）
./scripts/check-combos.sh

# 测试构建（不部署）
nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel

# 预览差异
nixos-rebuild dry-activate --flake .#<hostname>

# 回滚到上一个系统代
sudo nixos-rebuild switch --rollback

# 清理旧系统代
./scripts/clean_cn.sh
```
