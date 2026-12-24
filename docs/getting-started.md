# 快速上手（安装指南）

本页只回答一件事：**在一台机器上把本仓库装成能登录的系统**——走哪条路、每条路几步、装完怎么确认成功、失败去看哪一段。配置内部结构见 [架构说明](architecture.md)，装完之后的日常维护见 [FAQ](faq.md)。

## 这页怎么用

- 只有一台空机器 + NixOS 安装介质 → [路径 A](#路径-a全新装机从-nixos-iso-启动)
- 机器上已经在跑 NixOS → [路径 B](#路径-b已有-nixos)
- 只想先看看桌面长什么样 → [虚拟机快速体验](#虚拟机快速体验)
- 已经装完但登不进去 → 直接跳到 [失败了看哪里](#失败了看哪里按阶段分诊)

两条路径的终点不同：路径 A 把系统写进磁盘（`nixos-install`），路径 B 只重建配置（`nixos-rebuild switch`）。

## 开始前的检查

| 项目 | 要求 | 说明 |
|:---|:---|:---|
| 安装介质 | NixOS 26.05 ISO | [nixos.org](https://nixos.org/download/#nixos-iso) 下载；国内可用[中科大镜像](https://mirrors.ustc.edu.cn/nixos-releases/)。仓库面向 `x86_64-linux` |
| 固件 | **UEFI** | 磁盘安装脚本只创建 GPT + 一个 EFI 分区，配置固定 `systemd-boot.enable = true` / `grub.enable = false`。传统 BIOS 起步就装不出可引导系统，详见[常见误解](#常见误解) |
| 磁盘 | 建议 ≥ 20 GiB，40 GiB 以上更稳 | 脚本按容量分档给 ESP（≥10 GiB 的盘给 512 MiB），swap 取容量的 10%（钳制 2–16 GiB），其余全给 root。Nix store 会持续增长。**目标盘会被清空** |
| 网络 | 装机全程联网 | `nixos-install` 要下载并构建整个桌面闭包。有线网卡自动 DHCP；无线在安装介质里用 `nmtui` 连 WiFi |
| 权限 | root shell | 安装介质登录后默认就是 root；已有系统用 `sudo` |
| 内存 | ≥ 4 GiB | 首次构建要并行编译大量包，内存过小容易在构建阶段被 OOM 杀掉 |
| 时间 | 首次构建较慢 | 下载 + 编译整个桌面闭包，具体耗时取决于带宽与 CPU |

## 选哪条路径

| | 路径 A · `setup-disk.sh` | 路径 B · `install.sh` |
|:---|:---|:---|
| 适用场景 | 从安装介质全新装机 | 已有 NixOS，重建配置 / 换桌面组合 |
| 由谁分区 | 脚本（`parted` + LVM + `mkfs`） | 不涉及 |
| 由谁提供 `fileSystems` | `install.sh` 生成的 `hosts/<主机名>/hardware-configuration.nix` | 同左 |
| 最后一条命令 | `nixos-install --flake .#<主机名>` | `nixos-rebuild switch --flake .#<主机名>` |
| 失败怎么退 | 手工清理磁盘后重跑脚本 | `nixos-rebuild switch --rollback` |

两条路径共用同一份 `hosts/<主机名>/configuration.nix`，换路径不用改配置。

## 路径 A：全新装机（从 NixOS ISO 启动）

### 1. 确认目标磁盘

```bash
lsblk -o NAME,SIZE,MODEL,TYPE
```

选 `TYPE` 为 `disk`、`SIZE` 与目标盘容量一致的那一项；`RM=1` 或 `TRAN=usb` 通常就是你的安装 U 盘，别选。分区名由脚本推导（`/dev/nvme0n1` / `/dev/mmcblk0` / `/dev/loop0` 用 `p1`、`p2`；`/dev/sda` / `/dev/vda` 用 `1`、`2`），你不用手写分区名。

### 2. 取脚本并执行

```bash
curl -fsSL -o setup-disk.sh https://gitee.com/hl4w/nixfiles/raw/master/scripts/setup-disk.sh
# curl 落盘是 644（没有可执行位），所以用 sudo bash 调用
sudo bash setup-disk.sh /dev/nvme0n1 myhost myuser
```

位置参数固定三个、顺序固定：`<磁盘> <主机名> <用户名>`。少一个就打印用法并退出。

交互里依次会遇到（括号内是跳过条件）：

1. **清盘确认**（`-f` 或 `-y` 跳过）
2. **是否启用 LUKS2 加密**（只有「交互终端 且 没传 `-e`」才问，回车默认不启用）
3. **加密密码两遍**（仅加密时；不能为空，两次不一致直接报错退出，此时还没动分区表）
4. **主机类型 / 窗口管理器 / 桌面 Shell**（仓库里已存在 `hosts/<主机名>/configuration.nix` 时整体跳过；传了 `-T`/`-W`/`-S` 的对应项不再问）
5. **登录密码两遍**（必填；仓库预置主机自带 `password = "..."` 时跳过；也可用 `INITIAL_PASSWORD` 环境变量给）

#### 参数表

| 参数 | 作用 | 取值 / 默认 |
|:---|:---|:---|
| `-T, --host-type` | 主机类型 | `desktop`（默认）/ `laptop`（额外装蓝牙模块并开电源管理）/ `server`（不装桌面） |
| `-W, --wm` | 窗口管理器 | `niri`（默认）/ `hyprland`；`-T server` 时忽略 |
| `-S, --shell` | 桌面 Shell | `noctalia`（默认）/ `dms`；`-T server` 时忽略 |
| `-e, --crypto` | 启用 LUKS2 磁盘加密 | 布尔，默认关（不加就是明文存储） |
| `-f, --force-reformat` | 跳过清盘确认，并额外用 `sgdisk --zap-all` 清残留 GPT（含备份头） | 布尔；**不**跳过清理后的复检 |
| `-y, --yes` | 非交互：自动确认所有提示 | 布尔；没传的 `-T/-W/-S` 回落 `desktop/niri/noctalia` |
| `-r, --repo-url` | 配置仓库 URL | 默认 `https://gitee.com/hl4w/nixfiles.git` |
| `-h, --help` | 打印用法 | — |

几个容易踩的点：

- `-e` 只有「开/关」两种状态，**没有**对应的非交互密码参数——加密密码始终在终端敲两遍。
- `-y` 只决定「问不问」，`-f` 只决定「清盘前是否再确认 / 是否加强清除」，两者互不影响；**无论加不加 `-f`，清理完都会复检**该盘，仍有挂载、swap 或文件系统签名时脚本会列出占用者并报错退出，不会带着残留继续分区。
- `-y` 且没传 `-e` 时不会询问加密，直接按**不加密**继续。
- `-y` **不会**替你跳过密码：stdin 还是终端时照样提示输入；stdin 不是终端（CI / 管道）时必须用 `INITIAL_PASSWORD`，否则脚本直接报错退出（不允许空密码）：

```bash
sudo env INITIAL_PASSWORD='your-password' bash setup-disk.sh -y /dev/nvme0n1 myhost myuser
```

#### 脚本创建的分区

```text
p1  ESP  fat32 卷标 BOOT            → /mnt/boot（≥10 GiB 的盘给 512 MiB）
p2  数据分区
    ├ 加 -e：LUKS2 容器 → /dev/mapper/cryptroot
    └ LVM 卷组 vg
        ├ swap LV   磁盘容量的 10%，钳制 2–16 GiB
        └ root LV   ext4，占满剩余空间 → /mnt
/home 位于 / 之下，不单独分区
```

不加 `-e` 时 `p2` 直接作为 LVM 物理卷，**没有 LUKS2 层**；加密与不加密的 LVM 布局完全一致。

### 3. 检查生成的配置

脚本会把仓库 clone 到 `/mnt/etc/nixos`，然后调用 `install.sh -y -H <主机名> -U <用户名> [-T … -W … -S … -Q <密码>]` 生成主机配置：

```bash
cd /mnt/etc/nixos
ls hosts/myhost/                                   # 应有两个文件
grep -nE 'hostName|password|windowManager|shell' hosts/myhost/configuration.nix
```

至少要看到：

- `networking.hostName = "myhost";`
- `password = "<你刚输入的密码>";`（明文，见[常见误解](#常见误解)）
- `windowManager` / `shell` 两行与你选择的组合一致
- `hosts/myhost/hardware-configuration.nix` 存在——它由 `nixos-generate-config --root /mnt` 生成，带真实 UUID，不要手改分区名

路径 A 不会询问 Git 身份：`install.sh` 以 `-y` 被调用，Git 用户名默认取用户名、邮箱默认 `<用户名>@example.com`。要改就编辑 `home/hosts/myhost.nix` 里的两行 `programs.git.settings.user.*`。

> **弱网 / 内网**：`wowtype` 输入来自 GitHub tarball，超时会让 `install.sh` 的 eval 检查卡住。备好 WowType 源码（必须是仓库根，含 `flake.nix`）后用本地路径覆盖：
>
> ```bash
> sudo env WOWTYPE_SRC=/path/to/WowType bash setup-disk.sh /dev/nvme0n1 myhost myuser
> ```
>
> 脚本会把 `--override-input wowtype path:...` 一起写进最后打印的 `nixos-install` 命令，两个阶段都不再访问 GitHub。

### 4. 装系统

到这一步**系统还没写进磁盘**——`setup-disk.sh` 只做到「分区 + 配置就绪」。必须再跑：

```bash
cd /mnt/etc/nixos
sudo nixos-install --flake .#myhost
```

首次会下载并构建整个桌面闭包。`nixos-install` 正常结束才算装完；中途 Ctrl-C 或断电等于没装。

不需要 `nix flake update`：`flake.lock` 已入库。只有改了 `flake.nix` 的 `inputs` 或想升级 nixpkgs / Home Manager 时才用。

### 5. 重启并登录

```bash
reboot
```

重启后 SDDM 出现，用第 2 步设置的用户名和**登录密码**进桌面（会话本身已经是 Wayland）。如果启用了磁盘加密，开机在引导阶段先输**加密密码**解锁，之后才是登录密码。

## 路径 B：已有 NixOS

### 1. 克隆仓库

```bash
git clone --depth 1 https://gitee.com/hl4w/nixfiles.git ~/nixfiles && cd ~/nixfiles
# 国外网络可换 GitHub：
# git clone --depth 1 https://github.com/hl4w/nixfiles.git ~/nixfiles
```

`flake.lock` 已入库，clone 后不需要刷新。

### 2. 运行安装脚本

```bash
sudo bash ./scripts/install.sh
```

交互顺序（新建主机时）：

1. 用户名
2. 主机名
3. 初始登录密码（**新建主机必填**；`hosts/<主机名>/configuration.nix` 已存在时可选，留空 = 保留 shadow 里现有密码）
4. flake 配置名称（默认 = 主机名）
5. Git 用户名（留空 = 用户名）
6. Git 邮箱（留空 = `<用户名>@example.com`）
7. 主机类型 `1/2/3`
8. 窗口管理器 `1/2`
9. 桌面 Shell `1/2`
10. polkit 代理 `1/2`（默认 1 = kde）
11. 配置摘要确认 → 自动检测 GPU 类型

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
| `-P, --polkit-agent` | polkit 代理 | `kde`（默认）/ `hyprland` |
| `-N, --name` | flake 配置名称 | 默认 = 主机名 |
| `-y, --yes` | 非交互：缺失的必需参数直接报错，绝不阻塞等待输入 | 布尔 |
| `-f, --force` | 覆盖已存在的主机配置（先把旧目录改名成 `hosts/<主机名>_backup_<时间戳>`） | 布尔 |
| `-h, --help` | 打印用法 | — |

`-y` / `-f` / `-Q` 的边界：

- **`-y`**：仍然要 `-U` 和 `-H`；新建主机（以及用 `-f` 覆盖已存在主机时）还要 `-Q`，以及 `-T` +（非 server 时）`-W` + `-S`，缺一个就报错退出。目标主机目录已存在且没加 `-f` 时**默认保留**现有配置（不会覆盖）。
- **`-f`**：只有显式传了才会重写；旧配置会改名备份而不是删除。预置主机（如 `demo`）加 `-f` 会丢掉它的精简配置。
- **`-Q`**：只影响 `nixos-install` 写进 `/etc/shadow` 的初始值，之后用 `passwd` 改。**配置已存在且未被重写时**，传了与既有配置不同的密码会被拒绝（脚本不改已跟踪文件）——此时请用 `-f`、或手工编辑 `hosts/<主机名>/configuration.nix`、或装完再 `passwd`。

`install.sh` 会做什么、不做什么：

- 生成 `hosts/<主机名>/configuration.nix`（`users.users` / `home-manager.users` / GPU 导入 / 类型差异）与 `home/hosts/<主机名>.nix`（Home Manager imports + Git 覆盖）
- 尝试生成 `hosts/<主机名>/hardware-configuration.nix`（探测当前运行的系统；`/mnt` 已挂载时用 `--root /mnt`）
- 只对**新生成**的路径执行 `git add`（不是 `git commit`）
- 从不改 `flake.nix`（`builtins.readDir ./hosts` 自动发现新主机），也不碰 `hosts/common/`、`home/common/`、`modules/` 等已跟踪文件

### 3. 检查生成结果

```bash
ls hosts/myhost/                                   # configuration.nix + hardware-configuration.nix
grep -nE 'hostName|password|windowManager|shell' hosts/myhost/configuration.nix
grep -n 'device' hosts/myhost/hardware-configuration.nix
```

`hardware-configuration.nix` 里的 `fileSystems."/".device` 必须指向真实的根分区。文件缺失时手工补：

```bash
sudo nixos-generate-config --show-hardware-config > hosts/myhost/hardware-configuration.nix
git add hosts/myhost/hardware-configuration.nix     # flake 只读取已跟踪文件
```

### 4. 部署

```bash
sudo nixos-rebuild switch --flake .#myhost
```

Home Manager 用户配置随系统重建一起激活，没有单独的 `home-manager switch` 入口。

### 5. 收尾

```bash
# install.sh 不感知 SUDO_USER，也不做 chown：用 sudo 跑会把
# hosts/<主机名>/、home/hosts/<主机名>.nix、.git/index 变成 root 所有，
# 之后普通用户 git add / commit 会报 permission denied
sudo chown -R "$USER" ~/nixfiles
```

> 真实主机的 `disk.device` 建议用 `/dev/disk/by-id/...`（型号 + 序列号可读），virtio 盘没有序列号时用 `/dev/disk/by-path/...`。该选项只用于派生引导方式与 swapfile，不参与分区。

## 虚拟机快速体验

先用虚拟机试水最省事：仓库自带 `demo` 精简主机，`disk-auto.nix` 会在求值期自动识别 hypervisor 并选磁盘模块。完整步骤（VirtualBox / VMware / QEMU 的命令与坑）见 [Demo 精简版主机测试指南](demo.md)。

三点必须先满足，否则装完起不来：**固件选 UEFI**、磁盘 **≥ 20 GiB**、勾选 **3D 加速**（Hyprland / Niri 需要）。

## 装完怎么确认成功

登录后在终端逐条执行：

```bash
# ① 引导：systemd-boot 里有 NixOS 条目（不是 grub）
bootctl status | sed -n '1,12p'

# ② 系统代已经生成
sudo nixos-rebuild list-generations | head -3

# ③ 仓库就在 /etc/nixos（路径 A 装的）
readlink -f /etc/nixos && git -C /etc/nixos log --oneline -1

# ④ 会话是 Wayland，且桌面组合与配置一致
echo "$XDG_SESSION_TYPE / $XDG_CURRENT_DESKTOP"

# ⑤ 用户与组（应有 wheel / networkmanager / video / audio）
id

# ⑥ 输入法进程在跑
pgrep -a fcitx5
```

④ 与 `hosts/<主机名>/configuration.nix` 里的 `desktop.windowManager` 对不上，通常是登录界面选错了会话，或改动后没有 `nixos-rebuild switch`。

## 首次登录后必做

1. **改掉初始密码**：`passwd`。初始密码是明文写在 `hosts/<主机名>/configuration.nix` 里的。
2. **把配置里的明文密码换成 `null`**，再重建一次：

   ```nix
   password = null;   # nixos-rebuild 不会覆盖 shadow 里已有的密码
   ```

   ```bash
   sudo nixos-rebuild switch --flake .#<主机名>
   ```

3. **看一眼 `git status`**：新生成的 `hosts/<主机名>/`、`home/hosts/<主机名>.nix` 已被 `git add`（add ≠ commit）。`hardware-configuration.nix` 含本机私有信息，推到公开远端前想清楚。
4. **确认 Git 身份**：路径 A 装机的 Git 用户名/邮箱是默认值，在 `home/hosts/<主机名>.nix` 里改两行 `programs.git.settings.user.*`。
5. **别急着 `nix flake update`**：它不是安装步骤。只有改了 `inputs`、或想升级 nixpkgs / Home Manager 时才跑。
6. **输入法不需要手动注册**：WowType 由 Home Manager 声明式写进 `~/.config/fcitx5/profile`，不需要 `wowtype-config --add-to-group`；换引擎或主题改 `modules/input-method/default.nix` 与 `home/common/input-method.nix`，然后 `fcitx5 -r`。

## 失败了看哪里（按阶段分诊）

| 阶段 | 典型现象 | 处理 |
|:---|:---|:---|
| 清盘前 | `磁盘 /dev/xxx 上仍有挂载点或活动 swap`、`磁盘 /dev/xxx 复检未通过` | 退出占用（shell 的 cwd 在 `/mnt` 下也会 busy），然后 `sudo umount -R /mnt; sudo swapoff -a; sudo vgchange -an; sudo wipefs -af /dev/xxx`，再重跑；确认盘上无数据可加 `-f` |
| 分区 / 格式化 | `parted` 报 `unable to inform the kernel of the change` | 可忽略：GPT 已写入，脚本随后用 `partprobe` / `partx` / `blockdev --rereadpt` 强制内核重读。分区节点一直不出现就 `lsblk` 确认后重跑 |
| LVM | `pvcreate` 报 `Can't initialize … without -ff` | 盘上还有未摘除的卷组/物理卷：`sudo vgs` 看名字 → `sudo vgremove -f <vg>` → `sudo pvremove -ff -y <分区>` |
| 加密 | 两次密码不一致 / 密码为空 | 脚本直接报错退出，此时还没动分区表，重跑即可。开机先输的是**加密密码**，与登录密码无关 |
| 装到一半失败 | 脚本中途退出（断电、Ctrl-C、磁盘忙） | 重跑前先 `sudo wipefs -a /dev/xxx`。脚本也会自清残留（卸载、`vgchange -an -ff`、`pvremove -ff`、逐分区 `wipefs`），但状态异常时手工擦一遍最省事 |
| 克隆仓库 | `git clone` 失败或极慢 | 默认源是 Gitee；换 GitHub 用 `-r https://github.com/hl4w/nixfiles.git`。弱网按[路径 A 第 3 步](#3-检查生成的配置)用 `WOWTYPE_SRC` |
| install.sh 的 eval 检查 | `⏱ eval 超时（120s）—— 已跳过，继续安装` | 不是错误，装机继续（超时通常是首次求值要下 GitHub 上的 flake 输入）。想等更久：`EVAL_TIMEOUT=600`。非超时的 eval 报错同样不阻断 |
| install.sh 拒绝写密码 | `主机 X 的配置已存在且未被重写，本次指定的密码无法写入` | 用 `-f` 重写，或手工编辑 `hosts/X/configuration.nix`，或装完 `passwd` |
| install.sh 空密码 | `生成的 hosts/… 没有有效密码，已中止` | 这是拦截：空密码装完登不进。补 `-Q` 或交互输入 |
| nixos-install | 构建失败 / 中途卡死 | 先怀疑空间与内存（Nix store 要十几 GiB）。真正的错误在终端上方最后一段构建日志里 |
| 装完登不进去 | 登录界面循环回到登录页、tty 也进不去 | 切 tty（Ctrl+Alt+F2）用同一账号排查 `journalctl -b -u sddm -n 50`；密码忘了从安装介质恢复：挂载根分区（加密盘先解锁并 `vgchange -ay`）→ `sudo nixos-enter --root /mnt` → `passwd <用户>` |
| 进不了图形 | 黑屏 / 直接掉到 tty | `journalctl -b -u sddm -n 50`、`journalctl -b -p err`；VM 场景先确认固件是 UEFI、显存与 3D 加速已开（见 [demo.md](demo.md)） |

## 常见误解

- **「`setup-disk.sh` 跑完就等于装好了」** —— 它只分区、挂载、克隆仓库并生成配置，系统还没写进磁盘。少了 `nixos-install --flake .#<主机名>`，重启后什么都不会发生。
- **「默认不加密，所以脚本从来不问」** —— 交互模式下脚本会主动问要不要加密，回车默认不启用；只有 `-y` 且没传 `-e` 才是静默不加密。
- **「加密密码就是登录密码」** —— 两个值、两个提示，互不相关：前者解锁磁盘（开机引导阶段用），后者登录桌面。
- **「密码留空也能装」** —— 不行。新建主机必须有非空密码，`install.sh` 生成后还会再校验一次；空密码的账号会被锁成 `!`，装完谁都登不进。
- **「密码只是本地文件」** —— 登录密码以明文写进 `hosts/<主机名>/configuration.nix`，并被 `git add` 进索引（不是 commit）。首次登录后按[首次登录后必做](#首次登录后必做)处理。
- **「要手动把 WowType 加进输入法列表」** —— 不需要。旧文档里的 `wowtype-config --add-to-group` 已被 Home Manager 声明式配置取代；最坏情况执行一次 `fcitx5 -r` 让进程重载。
- **「Hyprland 配置是 hyprlang / `configType = "hyprlang"`」** —— 现在是 Lua：`configType = "lua"`，生成 `~/.config/hypr/hyprland.lua`。
- **「clone 完要先 `nix flake update`」** —— 不需要，`flake.lock` 已入库。
- **「加主机要改 `flake.nix`」** —— 不需要，`builtins.readDir ./hosts` 会自动发现。
- **「传统 BIOS 也能装」** —— 目前不行：磁盘脚本只建 ESP 且不设 `bios_grub`，配置固定 systemd-boot 且 `grub.enable = false`；`modules/hardware/disk-layout.nix` 里的 `disk.bootMode = "bios"` 分支会被上面的 `grub.enable = false` 覆盖。用 UEFI 启动安装介质。

## 下一步

- 桌面与模块结构：[架构说明](architecture.md)
- Demo 精简主机（虚拟机最快体验）：[Demo 指南](demo.md)
- 快捷键：[快捷键参考](shortcuts.md)
- 硬件兼容性：[硬件兼容性](hardware-compatibility.md)
- 装完之后的常见问题、更新、回滚、清理：[FAQ](faq.md)
- 变更记录：[变更日志](CHANGELOG.md)
