# 快速上手（安装指南）

把本仓库装成一台能登录的系统：走哪条路、每步做什么、怎么确认成功、失败看哪一段。模块结构见 [架构说明](architecture_cn.md)，装完后的维护见 [FAQ](faq_cn.md)。

## 这页怎么用

- 空机器 + NixOS 安装介质 → [路径 A](#路径-a全新装机从-nixos-iso-启动)
- 机器已在跑 NixOS → [路径 B](#路径-b已有-nixos)
- 只想先看桌面 → [虚拟机快速体验](#虚拟机快速体验)
- 已装完但登不进去 → [失败了看哪里](#失败了看哪里按阶段分诊)

## 开始前的检查

| 项目 | 要求 |
|:---|:---|
| 安装介质 | NixOS 26.05 ISO（[官方下载](https://nixos.org/download/#nixos-iso)，国内可用[清华大学镜像](https://mirrors.tuna.tsinghua.edu.cn/nixos-images/nixos-26.05/)），架构 `x86_64-linux` |
| 固件 | **UEFI**。脚本只建 GPT + 一个 ESP，配置固定 `systemd-boot.enable = true` / `grub.enable = false`，传统 BIOS 装不出可引导系统 |
| 磁盘 | ≥ 20 GiB（40 GiB 以上更稳）：ESP ≥10 GiB 的盘给 512 MiB，swap 取容量 10% 钳制 2–16 GiB，其余全给 root。**目标盘会被清空** |
| 网络 / 权限 | 装机全程联网（`nixos-install` 要下载并构建整个桌面闭包）。有线自动 DHCP；无线在安装介质里用 `nmtui` 连。安装介质登录后默认就是 root shell，已有系统用 `sudo` |
| 内存 | ≥ 4 GiB，首次构建要并行编译大量包，过小容易在构建阶段被 OOM 杀掉 |

## 海外 / 公司外网：先确认镜像该不该用

清单默认是中科大 + 清华 + 官方源（[`lib/cache.nix`](../lib/cache.nix)），面向国内网络。在海外或公司外网环境，这两个国内镜像可能反而绕远甚至不可达，而 `nixos-install` 会把每个包都从先命中的那个源下载。先花几秒实测：

```bash
for s in https://mirrors.ustc.edu.cn/nix-channels/store \
         https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store \
         https://cache.nixos.org; do
  curl -sS -o /dev/null -m 5 -w "%{url_effective} ip=%{remote_ip} connect=%{time_connect}s ttfb=%{time_starttransfer}s\n" \
    "$s/nix-cache-info"
  curl -sSI -m 5 "$s/nix-cache-info" | grep -iE '^(server|via|cf-ray|x-cache|age):'
done
```

判读：`connect` 是跨境量级（如 150 ms 以上）、`remote_ip` 落在境内、响应头只有 `server: nginx` 这类而没有 `cf-ray` / `via` —— 说明该镜像没有就近节点，走它只会绕路。`nix-cache-info` 只有几百字节，**测不出带宽**，所以只用来判断"通不通、绕不绕"。

结论有两种落法，按「只影响这一台」和「影响所有主机」区分：

1. **只这一台（推荐）**：生成配置时指定档位，或手写一行 option。

   ```bash
   # 新建主机：--cache-region=global 会在生成的 configuration.nix 里写入
   #   nixfiles.cache.region = "global";
   ./scripts/install_cn.sh -y -U john -H my-pc -T desktop -W niri -S noctalia --cache-region=global
   ```

   已有主机配置不会被改写（脚本不碰已跟踪文件），手动加同一行即可；改回国内档把它删掉或写成 `"cn"`。

2. **所有主机**：改 [`lib/cache.nix`](../lib/cache.nix) 的 `substitutersCN`（确定在国外用就改成只留 `[ "https://cache.nixos.org" ]`；会两地跑就把官方源放首位）。

`nixfiles.cache.region` 只切换清单，公钥不分档（镜像与官方公钥相同）；`"cn"` 是默认值，国内主机不必写。安装期的探测（`scripts/lib/nix-cache_cn.sh`）只重排 **Live ISO** 里的 `/etc/nix/nix.conf`；装完之后系统的顺序由上面两种方式决定：主机档位优先，其次是 `lib/cache.nix`。

## 选哪条路径

- **路径 A · `setup-disk_cn.sh`**：从安装介质全新装机，脚本负责分区，最后一条命令是 `nixos-install --flake .#<主机名>`；失败就清盘重跑。
- **路径 B · `install_cn.sh`**：已有 NixOS，只重建配置，最后一条命令是 `nixos-rebuild switch --flake .#<主机名>`；失败可 `nixos-rebuild switch --rollback`。

两条路径共用同一份 `hosts/<主机名>/configuration.nix`，换路径不用改配置；`fileSystems` 都由 `install_cn.sh` 生成的 `hosts/<主机名>/hardware-configuration.nix` 提供。

两条路径都会让你选窗口管理器（`niri` / `hyprland`）与桌面 Shell（`noctalia` / `dms`）。四种组合中，**Niri + Noctalia** 与 **Niri + DMS** 有真机验证记录；**Hyprland + Noctalia**、**Hyprland + DMS** 可用但还没有真机跑起来的记录，遇到问题欢迎反馈。注意 `lib/checks` 里的 `hyprland-config` / `niri-config` 只是静态校验（`Hyprland --verify-config`，沙箱里跑不通时降级为 `luac -p`，只验 Lua 语法），不等于运行验证。

## 路径 A：全新装机（从 NixOS ISO 启动）

### 1. 确认目标磁盘

```bash
lsblk -o NAME,SIZE,MODEL,TYPE
```

选 `TYPE` 为 `disk`、容量与目标盘一致的那项；`RM=1` 或 `TRAN=usb` 通常是安装 U 盘。分区名由脚本推导（NVMe / mmcblk / loop 用 `p1`/`p2`，`sdX` / `vdX` 用 `1`/`2`），不用手写。

### 2. 取脚本并执行

```bash
curl -fsSL -o setup-disk_cn.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk_cn.sh
sudo bash setup-disk_cn.sh /dev/nvme0n1 myhost myuser   # curl 落盘是 644，无执行位
```

位置参数固定三个、顺序固定：`<磁盘> <主机名> <用户名>`，少一个就打印用法退出。交互依次是：清盘确认（`-f` / `-y` 跳过）→ 是否启用 LUKS2 加密（没传 `-y` 且没传 `-e` 才问，回车默认不启用；stdin 不是终端时 `read` 立刻读到 EOF、`REPLY` 为空，脚本按「否」处理，直接以不加密继续）→ 加密密码两遍（仅加密时，不能为空，不一致直接退出且未动分区表）→ 主机类型 / 窗口管理器 / 桌面 Shell（`hosts/<主机名>/configuration.nix` 已存在时整体跳过，传了 `-T`/`-W`/`-S` 的对应项不再问）→ 目标系统语言与时区（见下面两行；时区是「常用城市短表 + `timedatectl list-timezones` 关键字搜索」）→ 登录密码两遍（**必填**，预置主机自带 `password` 时跳过，也可用 `INITIAL_PASSWORD`）。

#### 参数表

| 参数 | 作用 | 取值 / 默认 |
|:---|:---|:---|
| `-T, --host-type` | 主机类型 | `desktop`（默认）/ `laptop`（加蓝牙与电源管理）/ `server`（不装桌面） |
| `-W, --wm` | 窗口管理器 | `niri`（默认）/ `hyprland`；`-T server` 时忽略 |
| `-S, --shell` | 桌面 Shell | `noctalia`（默认）/ `dms`；`-T server` 时忽略 |
| `-e, --crypto` | 启用 LUKS2 磁盘加密 | 布尔，默认关（即明文存储） |
| `-f, --force-reformat` | 跳过清盘确认，并额外用 `sgdisk --zap-all` 清残留 GPT（含备份头） | 布尔；**不**跳过清理后的复检 |
| `-y, --yes` | 非交互：自动确认所有提示 | 布尔；没传的 `-T`/`-W`/`-S` 回落 `desktop`/`niri`/`noctalia` |
| `-r, --repo-url` | 配置仓库 URL | 默认 `https://gitee.com/hl4w/nixfiles.git` |
| `-R, --cache-region` | 二进制缓存源档位（透传给 `install_cn.sh`） | `cn`（默认）/ `global`（只留官方源） |
| `-L, --locale` | 目标系统语言（透传给 `install_cn.sh`） | `en_US`（默认）/ `zh_CN`（中文 locale + 中文字体 + fcitx5）。**不改变**本脚本自身的提示语言 |
| `-Z, --timezone` | 目标系统时区（透传给 `install_cn.sh`） | `timedatectl list-timezones` 里的任意名字；默认取当前环境时区（Live ISO 上通常是 `UTC`） |
| `-h, --help` | 打印用法 | — |

容易踩的点：
- `-e` 只有开/关，**没有**非交互密码参数——加密密码始终在终端敲两遍；`-y` 且没传 `-e` 时直接按不加密继续。
- `-y` 只决定「问不问」，`-f` 只决定「清盘前是否再确认 / 是否加强清除」，互不影响；**加不加 `-f` 都会复检**，仍有挂载、swap 或文件系统签名时报错退出。
- `-y` **不会**跳过密码：stdin 是终端时照样提示；不是终端（CI / 管道）时必须给 `INITIAL_PASSWORD`，否则直接报错退出（不允许空密码）：`sudo env INITIAL_PASSWORD='your-password' bash setup-disk_cn.sh -y /dev/nvme0n1 myhost myuser`。

#### 脚本创建的分区

`p1` ESP（fat32，卷标 `BOOT`）→ `/mnt/boot`；`p2` 上建 LVM 卷组 `vg`，内含 swap LV（容量 10%，钳制 2–16 GiB）与 root LV（ext4，占满剩余）→ `/mnt`。加 `-e` 时 `p2` 外面先包一层 LUKS2（`/dev/mapper/cryptroot`），不加则 `p2` 直接做物理卷，其余布局一致。`/home` 不单独分区，在 `/` 之下。

### 3. 检查生成的配置

脚本把仓库 clone 到 `/mnt/etc/nixos`，再调用 `install_cn.sh -y -H <主机名> -U <用户名> [-T … -W … -S … -L … -Z … -Q <密码>]` 生成主机配置：

```bash
cd /mnt/etc/nixos
ls hosts/myhost/                                   # 应有两个文件
grep -nE 'hostName|password|windowManager|shell|nixfiles\.locale|time\.timeZone' hosts/myhost/configuration.nix
```

至少要看到 `networking.hostName = "myhost";`、明文 `password = "<你刚输入的密码>";`（见[常见误解](#常见误解)）、与所选组合一致的 `windowManager` / `shell`、与所选语言/时区一致的 `nixfiles.locale` / `time.timeZone`，以及带真实 UUID 的 `hardware-configuration.nix`（`nixos-generate-config --root /mnt` 生成，别手改分区名）。路径 A 不问 Git 身份：`-y` 下用户名默认取用户名、邮箱 `<用户名>@example.com`，要改就编辑 `home/hosts/myhost.nix` 里的 `programs.git.settings.user.*`。

> **弱网 / 内网**：`wowtype` 输入来自 GitHub tarball，超时会让 eval 检查卡住；备好含 `flake.nix` 的 WowType 源码根目录，用 `sudo env WOWTYPE_SRC=/path/to/WowType bash setup-disk_cn.sh /dev/nvme0n1 myhost myuser` 覆盖——脚本会把 `--override-input wowtype path:…` 写进最后的 `nixos-install` 命令。

### 4. 装系统

`setup-disk_cn.sh` 只做到「分区 + 配置就绪」，**系统还没写进磁盘**，必须再跑：

```bash
cd /mnt/etc/nixos
sudo nixos-install --flake .#myhost
```

首次会下载并构建整个桌面闭包；正常结束才算装完，中途 Ctrl-C 或断电等于没装。

### 5. 重启并登录

```bash
reboot
```

SDDM 出现后，用第 2 步的用户名和**登录密码**进桌面（会话已是 Wayland）；启用了加密则先在引导阶段输**加密密码**，之后才是登录密码。登录后第一件事把 `/etc/nixos` 的属主还给自己（它是 root 装的），否则 git 会以「可疑的仓库所有权」拒绝操作——见[首次登录后必做](#首次登录后必做)。

## 路径 B：已有 NixOS

### 1. 克隆仓库

```bash
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git ~/nixfiles && cd ~/nixfiles
# 国外网络：git clone --depth 1 https://github.com/hl4w/nixfiles.git ~/nixfiles
```

### 2. 运行安装脚本

```bash
sudo bash ./scripts/install_cn.sh
```

交互顺序（新建主机）：用户名 → 主机名 → 初始登录密码（**新建必填**；`hosts/<主机名>/configuration.nix` 已存在时可选，留空 = 保留 shadow 里现有密码）→ flake 配置名称（默认 = 主机名）→ Git 用户名（留空 = 用户名）→ Git 邮箱（留空 = `<用户名>@example.com`）→ 主机类型 → **仅 Desktop/Laptop：** 窗口管理器 → 桌面 Shell → polkit 代理（默认 1 = kde）→ 目标系统语言 → 时区 → 配置摘要确认 + 自动检测 GPU。

`server` 主机问到主机类型就结束：它不 import `modules/desktops/desktop.nix`，三个 `desktop.*` 问题不会出现，也不会写入任何桌面选项（`-P/--polkit-agent` 会被忽略并给出警告）。

#### 参数表

| 参数 | 作用 | 取值 / 默认 |
|:---|:---|:---|
| `-U, --username` | 用户名 | 交互输入 |
| `-H, --hostname` | 主机名（同时是 `hosts/<主机名>/` 目录名） | 交互输入 |
| `-Q, --password` | 初始登录密码 | 交互输入 |
| `-G, --git-user` / `-E, --git-email` | Git 身份 | 空则取用户名 / `<用户名>@example.com` |
| `-T, --host-type` | 主机类型 | `desktop` / `laptop` / `server` |
| `-W, --wm` | 窗口管理器 | `niri` / `hyprland`（`server` 时不用） |
| `-S, --shell` | 桌面 Shell | `noctalia` / `dms`（`server` 时不用） |
| `-P, --polkit-agent` | polkit 代理 | `kde`（默认）/ `hyprland`（`server` 时忽略） |
| `-N, --name` | flake 配置名称 | 默认 = 主机名 |
| `-R, --cache-region` | 二进制缓存源档位 | `cn`（默认）/ `global`（只留官方源） |
| `-L, --locale` | 目标系统语言，写进配置的 `nixfiles.locale` | 新建主机默认 `en_US`；`zh_CN` = 中文 locale + 中文字体 + fcitx5；已存在主机默认取配置里的现值。**不改变**本脚本自身的提示语言 |
| `-Z, --timezone` | 目标系统时区，写进配置的 `time.timeZone` | `timedatectl list-timezones` 里的任意名字；默认取已有配置里的现值，没有则取当前环境时区（Live ISO 上通常是 `UTC`） |
| `-y, --yes` | 非交互：缺失的必需参数直接报错，绝不阻塞等待输入 | 布尔 |
| `-f, --force` | 覆盖已存在的主机配置（旧目录改名成 `hosts/<主机名>_backup_<时间戳>`，且只保留最新一份备份） | 布尔 |
| `--reconfigure` | 无视已存在的 `hosts/<主机名>/`：重新逐项询问并重新生成（旧目录与 `-f` 一样先备份；与 `-f` 不同的是，预置主机会被跳过的问题也会重新开放） | 布尔 |

`-y` / `-f` / `-Q` 的边界与备份行为：
- **`-y`**：仍要 `-U`、`-H`，新建主机（或用 `-f` 覆盖）还要 `-Q`、`-T` 与非 server 时的 `-W`、`-S`，缺一个就报错退出；目标主机已存在且没加 `-f` 时**默认保留**现有配置。
- **`-f`**：只有显式传了才重写，旧配置改名备份而非删除；对预置主机（如 `demo`）加 `-f` 会丢掉它的精简配置。
- **`-Q`**：只决定 `nixos-install` 写进 `/etc/shadow` 的初始值，之后用 `passwd` 改；配置已存在且未被重写时，传不同密码会被拒绝（脚本不改已跟踪文件）——请用 `-f`、手工编辑该文件，或装完 `passwd`。
- **备份**：每次重写（`-f`、`--reconfigure`、交互里回答「覆盖」）都会把旧目录改名成 `hosts/<主机名>_backup_<时间戳>`，并清掉更早的副本，因此最多只留一份备份。中途被打断的运行会留下 `hosts/<主机名>/.install-incomplete`，下次运行会把该主机当作未完成：重新询问全部问题（`-y` 下因此需要 `-Q`、`-T` 与非 server 时的 `-W`/`-S`），并先把写了一半的目录备份走。

`install_cn.sh` 生成 `hosts/<主机名>/configuration.nix`（`users.users` / `home-manager.users` / GPU 导入 / 类型差异）与 `home/hosts/<主机名>.nix`，探测当前系统补 `hardware-configuration.nix`（`/mnt` 已挂载时用 `--root /mnt`），只对**新生成**的文件 `git add`（不是 commit）；从不改 `flake.nix`（`builtins.readDir ./hosts` 自动发现），也不碰已跟踪的 `hosts/common/`、`home/common/`、`modules/`。

### 3. 检查生成结果

```bash
ls hosts/myhost/
grep -nE 'hostName|password|windowManager|shell' hosts/myhost/configuration.nix
grep -n 'device' hosts/myhost/hardware-configuration.nix
```

`fileSystems."/".device` 必须指向真实根分区；文件缺失时手工补：

```bash
sudo nixos-generate-config --show-hardware-config > hosts/myhost/hardware-configuration.nix
git add hosts/myhost/hardware-configuration.nix     # flake 只读取已跟踪文件
```

### 4. 部署

```bash
sudo nixos-rebuild switch --flake .#myhost
```

Home Manager 用户配置随系统重建一起激活，没有单独的 `home-manager switch` 入口。

首次 `nixos-rebuild switch` 同样要联网：`flake.lock` 锁定的输入全部是 GitHub 仓库（`NixOS/nixpkgs`、`nix-community/home-manager`、`Gloridust/WowType` 等），首次重建会把它们拉进本地 store 并编译整机闭包；之后未改输入时重建直接复用本地缓存。

### 5. 收尾

```bash
# install_cn.sh 不感知 SUDO_USER 也不做 chown：sudo 会把 hosts/…、home/hosts/…、.git/index 变成 root 所有，之后 git add/commit 报 permission denied
sudo chown -R "$USER" ~/nixfiles
```

真实主机的 `disk.device` 建议用 `/dev/disk/by-id/…`（型号 + 序列号可读），virtio 盘没有序列号时用 `/dev/disk/by-path/…`；该选项只用于派生引导方式与 swapfile，不参与分区。

## 虚拟机快速体验

仓库自带 `demo` 精简主机，`disk-auto.nix` 在求值期自动识别 hypervisor 并选磁盘模块，完整步骤见 [Demo 精简版主机测试指南](demo_cn.md)。三个前提：**固件选 UEFI**、磁盘 **≥ 20 GiB**、勾选 **3D 加速**（Hyprland / Niri 需要）。

## 装完怎么确认成功

登录后逐条执行：

```bash
# ① 引导：systemd-boot 里有 NixOS 条目（不是 grub）
bootctl status | sed -n '1,12p'
# ② 系统代已经生成
sudo nixos-rebuild list-generations | head -3
# ③ 仓库在 /etc/nixos（路径 A），并确认属主已经改回你自己
readlink -f /etc/nixos && ls -ld /etc/nixos
# ④ 会话是 Wayland，且桌面组合与配置一致
echo "$XDG_SESSION_TYPE / $XDG_CURRENT_DESKTOP"
# ⑤ 用户与组（应有 wheel / networkmanager / video / audio）
id
# ⑥ 输入法进程在跑
pgrep -a fcitx5
```

③ 不调 git 是有意的：路径 A 的 `/etc/nixos` 由 root 身份 clone，属主 `root:root`，刚装完直接跑 `git -C /etc/nixos log` 必然报**「检测到可疑的仓库所有权」（detected dubious ownership）**——git ≥ 2.35.2 的 `safe.directory` 保护，不是仓库坏了；按下一节第 1 条 chown 回来后就正常。`git config --global --add safe.directory /etc/nixos` 只能绕过检查，文件仍归 root，编辑器存盘、`git pull`、`nix flake update` 照样失败，别当默认做法。④ 与 `desktop.windowManager` 对不上，通常是登录界面选错了会话，或改动后没有 `nixos-rebuild switch`。

## 首次登录后必做

1. **收回 `/etc/nixos` 的属主**（路径 A）：root 属主会让 git 拒绝操作（可疑所有权），编辑器存盘与 `git pull` 也会失败——`sudo chown -R "$USER" /etc/nixos`。
2. **改掉初始密码并清明文**：先 `passwd`（初始密码明文写在 `hosts/<主机名>/configuration.nix`），再把该文件里的 `password` 改成 `null;` 后 `sudo nixos-rebuild switch --flake .#<主机名>`（nixos-rebuild 不覆盖 shadow 里已有的密码）。
3. **看一眼 `git status` 并确认 Git 身份**：新生成的 `hosts/<主机名>/`、`home/hosts/<主机名>.nix` 已被 `git add`（add ≠ commit），`hardware-configuration.nix` 含本机私有信息，推公开远端前想清楚；路径 A 留下的 Git 用户名/邮箱是默认值，改 `home/hosts/<主机名>.nix` 里两行 `programs.git.settings.user.*`。
4. **别急着 `nix flake update`**：它不是安装步骤，只有改了 `inputs` 或要升级 nixpkgs / Home Manager 时才跑。
5. **输入法不用手动注册**：WowType 由 Home Manager 声明式写进 `~/.config/fcitx5/profile`，不需要 `wowtype-config --add-to-group`；换引擎或主题改 `modules/input-method/default.nix` 与 `home/common/input-method.nix`，然后 `fcitx5 -r`。

## 失败了看哪里（按阶段分诊）

| 阶段 | 典型现象 | 处理 |
|:---|:---|:---|
| 磁盘残留（清盘前 / 装到一半失败） | `仍有挂载点或活动 swap`、`复检未通过`；脚本中途退出（断电、Ctrl-C、磁盘忙） | 退出占用（shell 的 cwd 在 `/mnt` 下也会 busy）后 `sudo umount -R /mnt; sudo swapoff -a; sudo vgchange -an; sudo wipefs -af /dev/xxx` 再重跑；确认盘上无数据可加 `-f`。脚本也会自清残留（`vgchange -an -ff`、`pvremove -ff`、逐分区 `wipefs`），状态异常时手工擦一遍最省事 |
| 分区 / LVM | `parted` 报 `unable to inform the kernel of the change`；`pvcreate` 报 `Can't initialize … without -ff` | 前者可忽略（GPT 已写入，脚本随后用 `partprobe` / `partx` / `blockdev --rereadpt` 重读，节点一直不出现就 `lsblk` 确认后重跑）；后者是盘上还有卷组：`sudo vgs` → `sudo vgremove -f <vg>` → `sudo pvremove -ff -y <分区>` |
| 加密 | 两次密码不一致 / 密码为空 | 脚本直接报错退出，此时还没动分区表，重跑即可。开机先输的是**加密密码**，与登录密码无关 |
| 克隆仓库 | `git clone` 失败或极慢 | 默认源是 Gitee；换 GitHub 用 `-r https://github.com/hl4w/nixfiles.git`。弱网按[路径 A 第 3 步](#3-检查生成的配置)用 `WOWTYPE_SRC` |
| install_cn.sh eval 检查 | `⏱ eval 超时（120s）—— 已跳过，继续安装` | 不是错误，装机继续（首次求值要从 GitHub 拉取 `nixpkgs` / `home-manager` 等输入，见 `flake.lock`；网络不可达或过慢就会撞上这个 120s 上限）。想等更久：`EVAL_TIMEOUT=600`；非超时的 eval 报错同样不阻断 |
| install_cn.sh 密码 | `主机 X 的配置已存在且未被重写，本次指定的密码无法写入`、`生成的 hosts/… 没有有效密码，已中止` | 前者用 `-f` 重写、手工编辑该文件或装完 `passwd`；后者是拦截——空密码装完登不进，补 `-Q` 或交互输入 |
| nixos-install | 构建失败 / 中途卡死 | 先怀疑空间与内存（Nix store 要十几 GiB）；真正的错误在终端上方最后一段构建日志里 |
| 装完之后 · git 操作 | `git -C /etc/nixos …` 报「检测到可疑的仓库所有权」/ `detected dubious ownership` | `/etc/nixos` 是 root clone 的：`sudo chown -R "$USER" /etc/nixos`。`safe.directory` 只绕过检查、文件仍归 root，不推荐 |
| 装完进不去（登录循环 / 黑屏掉 tty） | 登录界面循环回到登录页、tty 也进不去；或黑屏直接掉到 tty | 切 tty（Ctrl+Alt+F2）用同一账号查 `journalctl -b -u sddm -n 50`、`journalctl -b -p err`；VM 先确认固件 UEFI、显存与 3D 加速已开（见 [demo_cn.md](demo_cn.md)）。密码忘了从安装介质恢复：挂载根分区（加密盘先解锁并 `vgchange -ay`）→ `sudo nixos-enter --root /mnt` → `passwd <用户>` |

## 常见误解

- **「`setup-disk_cn.sh` 跑完就装好了」** —— 它只分区、挂载、clone 并生成配置，没跑 `nixos-install --flake .#<主机名>` 重启后什么都不会发生。
- **「加密密码就是登录密码」** —— 两个值、两个时机：前者解锁磁盘（引导阶段），后者登录桌面。
- **「密码留空也能装」** —— 不行。新建主机必须有非空密码，`install_cn.sh` 生成后还会校验一次，空密码账号被锁成 `!`，装完谁都登不进。
- **「密码只是本地文件」** —— 登录密码以明文写进 `hosts/<主机名>/configuration.nix`，并被 `git add` 进索引（不是 commit）；按[首次登录后必做](#首次登录后必做)处理。

## 下一步

| 你想做什么 | 去哪一节 |
|:---|:---|
| 改完配置让它生效、部署前验证、回滚、清理旧代 | FAQ：[修改模块后如何应用更改](faq_cn.md#修改模块后如何应用更改)、[部署前验证](faq_cn.md#如何在部署前验证配置)、[回滚](faq_cn.md#更新后如何回滚)、[清理旧代](faq_cn.md#如何清理旧系统代) |
| 装完之后加软件 / 加服务 / 换默认编辑器 / 只给一台主机加 | [定制指南](customize_cn.md) |
| 更新系统 / 更新 flake 输入 | [FAQ：如何更新系统](faq_cn.md#如何更新系统)、[架构：系统更新](architecture_cn.md#系统更新) |
| 换窗口管理器、桌面 Shell、输入法、壁纸 | [FAQ：配置](faq_cn.md#配置) |
| 在已装好的系统上加一台新主机 | [FAQ：如何添加新主机](faq_cn.md#如何添加新主机)、[架构：添加新主机](architecture_cn.md#添加新主机) |
| 查快捷键 | [快捷键参考](shortcuts_cn.md) |
| 确认显卡 / 无线网卡是否被支持 | [硬件兼容性](hardware-compatibility_cn.md) |
| 理解模块边界与调用拓扑 | [架构说明](architecture_cn.md) |
| 从旧机器搬 dotfiles | [迁移指南](migration_cn.md) |
| 看历史变更 | [变更日志](CHANGELOG_cn.md) |
