# 定制指南

装完系统之后，怎么加软件、加服务、换默认。装系统看 [快速上手](getting-started_cn.md)，模块分工看 [架构说明](architecture_cn.md)，重建与报错看 [FAQ](faq_cn.md)。

## 速查表

| 我要做的事 | 改哪 |
|:---|:---|
| [加 CLI 工具](#1-装一个命令行工具) | `home/common/cli.nix` |
| [加 GUI 应用](#2-装一个图形应用) | `home/common/apps.nix`（该主机须 import） |
| [加系统级包](#1-装一个命令行工具) | `modules/system/default.nix` |
| [加系统服务](#3-跑一个后台服务) | `hosts/<host>/configuration.nix`，或 `modules/services/` |
| 换窗口管理器 / 桌面 Shell | `desktop.windowManager` / `desktop.shell`（主机 `configuration.nix`） |
| [换锁屏命令 / 关掉锁屏键](#6-改桌面行为) | `desktop.lockCommand`（主机 `configuration.nix`）；`niri.apps.lock` / `hyprland.apps.lock` 设 `null` |
| [换启动器 / 关掉 anyrun 说明行](#6-改桌面行为) | `launcherBackend = "rofi" / "anyrun"`（默认 anyrun）；说明行改 `home/common/anyrun/applications.ron` 的 `hide_description` |
| [打开鼠标跟随（悬停聚焦）](#6-改桌面行为) | `niri.focusFollowsMouse = true` / `hyprland.followMouse = 1`（`home/hosts/<host>.nix`，默认关） |
| [换默认编辑器](#4-换默认编辑器) | `home/common/` 的 `editor.nix`、`git.nix`、`shell.nix` |
| [只给一台主机加](#5-只给某台主机加东西) | `hosts/<host>/configuration.nix` + `home/hosts/<host>.nix` |

桌面组合的验证状态：Niri + Noctalia、Niri + DMS 有真机验证；Hyprland + Noctalia、Hyprland + DMS 可用但未验证——`lib/checks` 只做静态校验，不代表在真机上跑过。

## 改完怎么生效

```bash
nix flake check --no-build && sudo nixos-rebuild switch --flake .#<主机名>  # 先验证再应用；没有单独的 home-manager switch
```

## 1. 装一个命令行工具

| 谁需要 | 改哪 | 注意 |
|:---|:---|:---|
| 所有用户（系统脚本也要用） | `modules/system/default.nix:26-41` 的 `environment.systemPackages` | 全机生效，不区分主机 |
| 我自己，所有主机 | `home/common/cli.nix:15-32` 基础段 | 同样全机生效，无法按主机裁剪 |
| 我自己，只在开了 `devTools` 的主机 | `home/common/cli.nix:34` 的 `lib.optionals osConfig.devTools.enable` 段 | 跟着系统开关走 |
| 只这一台主机 | `home/hosts/<host>.nix` 的 `home.packages` | 不进 `home/common/`，只影响这一台 |
| 先试试再决定 | 命令行 | `nix shell nixpkgs#<包>`（退出即消失）、`nix profile install nixpkgs#<包>` |

`nix profile` 装的包不进配置、不随仓库走，卸载用 `nix profile remove <index>`；开发工具与 LSP 放 `home/common/dev-lsp.nix`（精简入口 `lite.nix` 不导入它）。

## 2. 装一个图形应用

改 `home/common/apps.nix:12-23` 的 `home.packages`。

> **前置条件**：该主机的 `home/hosts/<host>.nix` 必须 import 过 `apps.nix`。`install_cn.sh` 生成的非 server 主机会自动加上这一行（`scripts/lib/host-config_cn.sh:149-152`）；server 主机和走精简入口 `lite.nix` 的主机没有，需要自己补 import。没 import 的话，写进 `apps.nix` 不会生效。

只在某一台上装 GUI：不要改 `apps.nix`，直接写该主机 `home/hosts/<host>.nix` 的 `home.packages`（不经过 `apps.nix`，因此只对这一台生效）。

非自由包：系统层已开 `nixpkgs.config.allowUnfree`（`modules/system/default.nix:88`）。但 Home Manager 用独立的 nixpkgs 实例，`permittedInsecurePackages` 这类必须在 HM 模块里声明，写在系统层不生效——范例见 `home/common/apps.nix:4-10`。

## 3. 跑一个后台服务

- **登录前就要起来**（守护进程、网络、打印）→ 系统服务，写 `services.*`
- **登录后跟着桌面跑**（壁纸取色、剪贴板）→ 用户服务，写 `systemd.user.services`

### 系统服务

| 场景 | 改哪 |
|:---|:---|
| 只这台主机要 | `hosts/<host>/configuration.nix` 直接写，如 `services.printing.enable = true;` |
| 多台共用、默认启用 | 新建 `modules/services/foo.nix`，在 `modules/services/default.nix` 的 `imports` 加一行 |
| 多台共用、默认关闭 | 同上，但选项写 `lib.mkDefault false`，由主机覆盖（范例：`modules/services/virtualisation.nix:8-9`） |

> `modules/services/default.nix` 由 `hosts/common/default.nix:15` 引入，等于所有主机都会加载；只想给一台，就在那台的 `configuration.nix` 里 `imports` 新模块。单机开关的例子：蓝牙 `hardware.bluetooth.enable` 只出现在 `install_cn.sh` 生成的 laptop 主机上（`modules/hardware/bluetooth.nix`，`scripts/lib/host-config_cn.sh:42-44`），别的机器要自己 import。

### 用户服务

两种典型形状：`home/common/pywal.nix:54-64`（`Type = "oneshot"` + `RemainAfterExit`，登录跑一次）、`home/common/wallpaper-watcher.nix:12-25`（`WantedBy = [ "graphical-session.target" ]`，常驻）。

需要自定义开关时，用文末附录的骨架。

### 示例：启用 Docker

Docker 默认关（`modules/services/virtualisation.nix:8` 的 `mkDefault false`），**不要**改那个文件；在 `hosts/<主机>/configuration.nix` 写下面三行，改完重新登录或重启让 `docker` 组生效：

```nix
{
  virtualisation.docker.enable = true;
  users.users.yourname.extraGroups = [ "wheel" "docker" "networkmanager" "video" "audio" ];
}
```

## 4. 换默认编辑器

三处联动，少改一处就会出现「终端里 `$EDITOR` 是 A，git 提交却开 B」：

| 位置 | 作用 |
|:---|:---|
| `home/common/editor.nix:4-8` | `programs.neovim.defaultEditor = true;` —— HM 侧的默认编辑器声明 |
| `home/common/git.nix:22` | `editor = "nvim";` —— git 提交用 |
| `home/common/shell.nix:29-30` 与 `:59` | `export EDITOR` / `export VISUAL` —— shell 启动时最后写入，会盖掉前两者 |

换掉 Neovim：把 `defaultEditor` 挪到目标程序（HM 的 `programs.<x>.defaultEditor`），再改 `git.nix` 与 `shell.nix` 里那几处字符串。注意 `niri.apps.editor`（`home/common/niri.nix:74`）是键位绑定里启动的命令，不是默认编辑器。

## 5. 只给某台主机加东西

- **系统侧**：`hosts/<host>/configuration.nix`。主机专属的系统开关都写在这里——`devTools.enable`、`virtualisation.docker.enable`、`fonts.minimal`，以及把 HM 用户绑上来：`home-manager.users.<name> = import ../../home/hosts/<host>.nix;`。
- **用户侧**：`home/hosts/<host>.nix`。用 `../common/lite.nix` 替掉 `../common/default.nix` 可跳过一批重包（`home/common/lite.nix:21-29`）；覆盖模块里的 `mkDefault` 用 `lib.mkForce`，如 `programs.git.settings.user.name = lib.mkForce "…";`。

**什么时候该做成 option**——三条同时满足才做：

1. 至少两台主机取值不同；
2. 值是标量或布尔（不是包列表）；
3. 有明确的合理默认值。

不满足就直接写主机配置。现有的 `desktop.windowManager`、`devTools.enable`、`virtualisation.docker.enable` 都符合这三条。

**覆盖优先级**：直接定义 > `lib.mkDefault`；`lib.mkForce` 压过一切。`virtualisation.docker.enable` 能被主机改掉，就是因为模块里写的是 `mkDefault false`。

## 6. 改桌面行为

**锁屏命令**：系统选项 `desktop.lockCommand`（`modules/desktops/desktop.nix:39-65`）默认按 `desktop.shell` 派生——noctalia → `noctalia-shell ipc call lockScreen lock`，DMS → `dms ipc call lock lock`。`niri.apps.lock` / `hyprland.apps.lock`（默认取该选项）与 rofi 电源菜单的「锁屏」项共用这一条命令，换 Shell 时只有这一处来源；仓库不安装 hyprlock / swaylock。要换命令就在 `hosts/<host>/configuration.nix` 覆盖 `desktop.lockCommand`；不想要锁屏键则在该主机的 `home/hosts/<host>.nix` 写 `niri.apps.lock = null;`（Hyprland 写 `hyprland.apps.lock = null;`），绑定不生成，电源菜单里的锁屏项仍在。

**启动器后端**：`niri.apps.launcherBackend`（`home/common/niri.nix:64`）/ `hyprland.apps.launcherBackend`（`home/common/hyprland.nix:103`），enum `rofi` / `anyrun`，**默认 `anyrun`**。这两项只决定启动器命令的默认值——显式写 `niri.apps.launcher` / `hyprland.apps.launcher` 时以那个命令为准。在 `home/hosts/<host>.nix` 里写：

```nix
niri.apps.launcherBackend = "rofi";   # 回退到 rofi 启动器；电源菜单始终走 rofi -dmenu，不受影响
# hyprland.apps.launcherBackend = "rofi";
```

anyrun 自身的两个旋钮在它的配置里：**说明行**看 `home/common/anyrun/applications.ron` 的 `hide_description`（`false` = 应用名下面显示一行说明，`true` = 只显示应用名）；**弹出位置**看 `home/common/anyrun/config.ron` 的 `y`（默认 `Fraction(0.3)`，即屏幕高度 30% 处；`Fraction(0.5)` 是正中）。

**鼠标跟随聚焦**：`niri.focusFollowsMouse`（`home/common/niri.nix:139-152`，默认 `false`）与 `hyprland.followMouse`（`home/common/hyprland.nix:126-144`，默认 `0` = 关闭）默认都不跟随；`install_cn.sh` 生成的主机配置不写任何 `niri.*` / `hyprland.*` 选项，所以默认行为是「点击才聚焦」。要打开就在该主机的 `home/hosts/<host>.nix` 里写：

```nix
niri.focusFollowsMouse = true;   # niri；focusFollowsMouseMaxScroll 默认 "0%"，只聚焦已可见窗口
# hyprland.followMouse = 1;      # Hyprland；1 = 移入即聚焦，2 / 3 = 松散 / 严格跟随
```

范例见 `home/hosts/demo.nix:49`。两个选项模型不同（布尔开关 vs 0~3 档位），不要互相照搬取值。

## 附录：自定义开关骨架

本仓库**不用 `mkEnableOption`**（全库 0 处），一律 `lib.mkOption` + `lib.mkIf`：

```nix
{ config, lib, ... }:

{
  options.myService.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
  };

  config = lib.mkIf config.myService.enable {
    services.foo.enable = true;
  };
}
```

已有同类：`devTools.enable`（`modules/system/default.nix:9-17`，消费点 `:37`）、`fonts.minimal`（`modules/system/fonts.nix:44`）。注意 `modules/system/default.nix` 同时声明 options 与 config，此时所有配置项必须收进显式 `config = { ... };`。
