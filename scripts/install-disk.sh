#!/usr/bin/env bash
# install-disk.sh <host> —— 方式三：disko 声明式安装
#
# 与方式一（setup-disk.sh）的本质差异：
#   方式一是「脚本优先」：curl 单文件即可开始，仓库在格式化挂载之后才 clone 进 /mnt/etc/nixos。
#   方式三是「声明优先」：必须先有可 eval 的 flake（.#diskoConfigurations.<host>）
#   才知道怎么分区，所以仓库必须先在手上 —— 因此推荐用 install-disk-bootstrap.sh 入口。
#
# 用法:
#   sudo bash install-disk-bootstrap.sh <host>        # 推荐：clone 到 /tmp 后自动调用本脚本
#   sudo bash ./scripts/install-disk.sh <host>        # 仓库已在手（需在仓库内或指定 FLAKE_DIR）
#   RESUME=1 sudo bash ./scripts/install-disk.sh <host>   # 分区已完成，跳过 disko 只继续安装
#   FORCE=1  ...                                      # 磁盘有残留签名时强制继续
#   FLAKE_DIR=/path/to/repo ...                       # 覆盖仓库位置
#
# 目录约束：仓库**不能**放在目标根（默认 /mnt）之下 —— 那里会被 formatted。
set -euo pipefail

ROOT=${ROOT:-/mnt}
FLAKE_DIR=${FLAKE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}
HOST=${1:-}
NIX=(nix --extra-experimental-features 'nix-command flakes' --option accept-flake-config true)

die() { echo "[ERROR] $*" >&2; exit 1; }
info() { echo "[INFO] $*"; }
warn() { echo "[WARN] $*" >&2; }
untouched() { echo "[INFO] 尚未触碰磁盘：$*"; }
# 共享库 host-config.sh 的调用约定（见文件头注释）：
# 这两个函数在 install.sh 里有完整实现，本脚本只需要最小版本。
git_track() { git -C "$REPO_REAL" add -- "$@" 2>/dev/null || true; }
confirm() { return 0; }   # 本脚本全程非交互，确认一律视为同意

usage() {
  sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
}

[ -n "$HOST" ] || usage
[ "$(id -u)" = 0 ] || die "需要 root（sudo bash $0 <host>）"
[ -d "$FLAKE_DIR" ] || die "找不到仓库目录 $FLAKE_DIR（用 FLAKE_DIR=... 指定）"

# 守卫：仓库不能位于目标根之下（否则会被 disko 格式化覆盖）
REPO_REAL=$(readlink -f "$FLAKE_DIR")
ROOT_REAL=$(readlink -f "$ROOT")
case "$REPO_REAL/" in
  "$ROOT_REAL"/*) die "仓库位于 $ROOT 之下（$REPO_REAL），会被格式化覆盖。请先 clone 到 /tmp 等位置。" ;;
esac
cd "$REPO_REAL"

# 共享的主机配置生成实现（与 install.sh 同一份，避免模板漂移）
HOST_CONFIG_LIB="$REPO_REAL/scripts/lib/host-config.sh"
[ -f "$HOST_CONFIG_LIB" ] || die "缺少共享库: $HOST_CONFIG_LIB"
# shellcheck source=lib/host-config.sh
source "$HOST_CONFIG_LIB"

# ── 0. 内网缓存：必须在任何 nix 下载之前生效 ────────────────────────
# 后面 `nix eval` / `nix shell nixpkgs#disko` / `nixos-install` 全走本机
# nix-daemon，而 daemon 只读 /etc/nix/nix.conf。不写这份配置就要从
# cache.nixos.org 拉整个 nixpkgs + disko，慢到像卡死。
# 写不进去是致命的：静默退化会让后面每一步都慢得无法排查。
NIX_CACHE_LIB="$REPO_REAL/scripts/lib/nix-cache.sh"
[ -f "$NIX_CACHE_LIB" ] || die "缺少共享库: $NIX_CACHE_LIB"
# shellcheck source=lib/nix-cache.sh
source "$NIX_CACHE_LIB"
nix_cache_ensure_live_conf /etc/nix/nix.conf \
  || die "写入 /etc/nix/nix.conf 失败；继续会退化成只用官方源，安装会极慢。请检查 Live ISO 是否可写"

# ── 1. 主机配置：不存在则交互生成骨架 ────────────────────────────────
has_disk_opt() {
  local d
  # isDefined 是 bool：--raw 只能取字符串，对 bool 会报
  # "cannot coerce a boolean to a string"，必须用 --json（输出 true/false）
  d=$("${NIX[@]}" eval --json ".#nixosConfigurations.$HOST.options.disk.device.isDefined" 2>/dev/null) || return 1
  [ "$d" = "true" ] || return 1
  d=$("${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.disk.device" 2>/dev/null) || return 1
  [ "$d" != "PLACEHOLDER" ] || return 1   # 骨架刚生成、尚未填值
  return 0
}

if [ ! -f "hosts/$HOST/configuration.nix" ]; then
  untouched "正在生成主机配置骨架，尚未分区"
  read -rp  "主机名 [$HOST]: " in_host; in_host=${in_host:-$HOST}
  read -rp  "用户名: " in_user
  [ -n "$in_user" ] || die "用户名不能为空"
  read -rp  "主机类型 desktop/laptop/server [desktop]: " in_type; in_type=${in_type:-desktop}
  WM_ARGS=()
  if [ "$in_type" != "server" ]; then
    read -rp "窗口管理器 niri/hyprland [niri]: " in_wm;  in_wm=${in_wm:-niri}
    read -rp "桌面 Shell noctalia/dms [noctalia]: " in_sh; in_sh=${in_sh:-noctalia}
    WM_ARGS=(-W "$in_wm" -S "$in_sh")
  fi
  # 初始登录密码 —— install.sh 生成新主机配置时必须拿到；缺失会写出 password = null，
  # nixos-install 把账号锁成 "!"（装完登录不了）。本脚本非交互，优先取环境变量。
  if [ -n "${INITIAL_PASSWORD:-}" ]; then
    info "使用环境变量 INITIAL_PASSWORD 作为初始登录密码"
  elif [ -t 0 ]; then
    while true; do
      read -rsp "初始登录密码（必填，用于 SDDM/tty 登录）: " INITIAL_PASSWORD; echo
      if [ -n "$INITIAL_PASSWORD" ]; then
        read -rsp "再次确认密码: " INITIAL_PASSWORD_CONFIRM; echo
        if [ "$INITIAL_PASSWORD" = "$INITIAL_PASSWORD_CONFIRM" ]; then
          break
        fi
        warn "两次输入的密码不一致，请重试"
        INITIAL_PASSWORD=""
      else
        warn "密码不能为空"
      fi
    done
  else
    die "非交互模式下必须用 INITIAL_PASSWORD=... 指定初始登录密码（全新装机不允许空密码）"
  fi

  # 复用 install.sh 的生成逻辑（含 GPU 检测 / 类型差异），避免两份实现漂移。
  # templates/host-template 只是手写参考，含占位符且不生成 home/hosts/<host>.nix，
  # 单独用它无法产出一个可求值的主机。
  # --skip-hardware：此刻尚未分区、目标根未挂载，install.sh 里的硬件探测只会
  # 拍到 Live ISO 自己的硬件。硬件配置改由本脚本在第 6 步用 --root 生成一次。
  [ -f scripts/install.sh ] || die "缺少 scripts/install.sh，无法生成主机配置"
  bash scripts/install.sh -y --skip-hardware -U "$in_user" -H "$in_host" -T "$in_type" "${WM_ARGS[@]}" \
    -Q "$INITIAL_PASSWORD" \
    || die "install.sh 生成主机配置失败"

  # 磁盘模块不在 install.sh 的输出里：单独生成 disk.nix 并挂进 imports
  cat > "hosts/$in_host/disk.nix" <<EOF
# 由 scripts/install-disk.sh 生成：方式三（disko）的磁盘声明
# 之后可手工修改 device / bootMode / swapMode，再重跑 disko。
{ ... }:
{
  imports = [ ../../modules/hardware/disk-layout.nix ];

  disk = {
    device   = "PLACEHOLDER";
    bootMode = "efi";
    swapMode = "none";
    # layout = "lvm";   # 可选：p2 作 PV、root 放进卷组（与 setup-disk.sh 布局一致）
  };
}
EOF
  grep -q './disk.nix' "hosts/$in_host/configuration.nix" \
    || sed -i '0,/imports = \[/s|imports = \[|imports = [\n    ./disk.nix|' "hosts/$in_host/configuration.nix"
  HOST=$in_host
fi

# ── 1b. 占位 hardware-configuration.nix（任何 eval 的硬前提）─────────
# hosts/<h>/configuration.nix 无条件 import ./hardware-configuration.nix，
# 而真文件要等 disko 挂载后（第 6 步）用 --root 探测目标系统才能生成。
# 分区前的那次探测已按方案 A 去掉（探到的是 Live ISO，内容必错），
# 因此这里必须补一个占位，否则 nix eval 会直接报
#   Path 'hosts/<h>/hardware-configuration.nix' does not exist in Git repository
HOST_HW="hosts/$HOST/hardware-configuration.nix"
if [ ! -f "$HOST_HW" ]; then
  cat > "$HOST_HW" <<'HWEOF'
# 占位文件：真实内容由 scripts/install-disk.sh 在 disko 挂载后生成并覆盖。
# Placeholder: replaced with the real hardware config once disko mounts the target.
{ }
HWEOF
  git add -- "$HOST_HW" 2>/dev/null || true
  info "已写入占位 $HOST_HW（挂载后会被真实硬件配置覆盖）"
fi

# ── 2. 磁盘参数：已有则复用，没有则最简交互 ──────────────────────────
if has_disk_opt; then
  DEVICE=$("${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.disk.device")
  info "沿用主机已声明的 disk.device = $DEVICE"
else
  info "开始选择磁盘（仍未触碰磁盘）"
  for dev in /sys/block/*; do
    d="/dev/$(basename "$dev")"; [ -b "$d" ] || continue
    [ "$(lsblk -dno TYPE "$d")" = "disk" ] || continue
    printf '  %-32s %-8s %s\n' "$d" "$(lsblk -dno SIZE "$d")" "$(lsblk -dno MODEL "$d" | xargs)"
  done
  echo "  稳定标识请参考: ls -l /dev/disk/by-id/ /dev/disk/by-path/"
  read -rp "目标盘（推荐 /dev/disk/by-id/... 或 by-path）: " DEVICE
  [ -b "$DEVICE" ] || die "$DEVICE 不是块设备"
  read -rp "引导模式 efi/bios [efi]: " in_boot; in_boot=${in_boot:-efi}
  read -rp "swap 策略 none/swapfile [none]: " in_swap; in_swap=${in_swap:-none}
  disk_nix="hosts/$HOST/disk.nix"
  [ -f "$disk_nix" ] || die "缺少 $disk_nix（主机配置未按方式三生成）"
  sed -i \
    -e "s|device   = \"PLACEHOLDER\";|device   = \"$DEVICE\";|" \
    -e "s|bootMode = \"efi\";|bootMode = \"$in_boot\";|" \
    -e "s|swapMode = \"none\";|swapMode = \"$in_swap\";|" \
    "$disk_nix"
  info "已写入 $disk_nix"
fi

# ── 3. 必须入库：flake 只读 git 跟踪的文件（任何 eval 之前）──────────
git -C "$REPO_REAL" rev-parse --git-dir >/dev/null 2>&1 \
  || die "$REPO_REAL 不是 git 仓库；flake 只读已跟踪文件，请改用 git clone"
git -C "$REPO_REAL" add -A
"${NIX[@]}" eval --raw ".#diskoConfigurations.$HOST.disko.devices.disk.main.device" >/dev/null \
  || die "求值失败：请确认 git 已跟踪 hosts/$HOST/disk.nix 与主机配置"
[ -n "${DEVICE:-}" ] || DEVICE=$("${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.disk.device")
# minSizeGiB 是 int：--raw 对整数会报 "cannot coerce an integer to a string"，
# 用 --json 取（整数本身不带引号），tr 只是兜底去掉可能的引号
MIN_GIB=$("${NIX[@]}" eval --json ".#nixosConfigurations.$HOST.config.disk.minSizeGiB" | tr -d '"')
PREFIX=$("${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.disk.labelPrefix")
DEVICE_REAL=$(readlink -f "$DEVICE") || die "配置里的 $DEVICE 不存在"

# ── 4. 防误清检查（全部在触碰磁盘之前）──────────────────────────────
SIZE_GIB=$(( $(lsblk -bno SIZE "$DEVICE_REAL") / 1024 / 1024 / 1024 ))
[ "$SIZE_GIB" -ge "$MIN_GIB" ] || die "$DEVICE 仅 ${SIZE_GIB}G，低于下限 ${MIN_GIB}G"
if swapon --show=NAME --noheadings | grep -Fq "$DEVICE_REAL"; then
  die "该盘仍有活动 swap，先 swapoff"
fi
if wipefs -n "$DEVICE_REAL" | grep -qE '^/dev/' && [ "${FORCE:-0}" != 1 ]; then
  echo "[WARN] 磁盘上检测到残留签名："; wipefs -n "$DEVICE_REAL" | sed 's/^/       /'
  die "确认无数据后加 FORCE=1 重跑"
fi
for link in /dev/disk/by-partlabel/"$PREFIX"-*; do
  [ -e "$link" ] || continue
  pk=$(lsblk -no PKNAME "$(readlink -f "$link")" 2>/dev/null | head -1)
  [ "/dev/$pk" = "$DEVICE_REAL" ] || die "分区名冲突：$link 属于 /dev/$pk（不是 $DEVICE）"
done

# ── 5. 分区 + 格式化 + 挂载 /mnt（唯一破坏性步骤）───────────────────
if [ "${RESUME:-0}" = 1 ]; then
  mountpoint -q "$ROOT" || die "RESUME=1 要求 $ROOT 已挂载（分区已完成）"
  info "RESUME=1：跳过分区/格式化，直接继续安装"
else
  if mountpoint -q "$ROOT"; then
    die "$ROOT 仍处于挂载状态，先 umount -R $ROOT（或分区完成后用 RESUME=1 重跑）"
  fi
  echo "== 将在 $DEVICE 上创建 =="
  lsblk -f "$DEVICE_REAL" || true
  read -rp "输入 ERASE $DEVICE 确认清空: " ans
  [ "$ans" = "ERASE $DEVICE" ] || die "已取消（尚未触碰磁盘）"

  untouched "接下来这一步会格式化磁盘"
  lsblk -dpno NAME,SERIAL,SIZE | sort > /tmp/disks.before
  # nixpkgs 提供的是 disko 包，不是 devShell：
  #   nix run nixpkgs#disko.devShells.default  →  does not provide attribute ...
  # 用 `nix shell ... -c disko` 显式调用二进制，不依赖 meta.mainProgram。
  "${NIX[@]}" shell nixpkgs#disko -c disko --mode destroy,format,mount --flake "$REPO_REAL#$HOST"
  lsblk -dpno NAME,SERIAL,SIZE | sort > /tmp/disks.after
  if ! diff -q /tmp/disks.before /tmp/disks.after >/dev/null; then
    warn "磁盘清单有变化，确认只有目标盘被改动："; diff /tmp/disks.before /tmp/disks.after || true
  fi
fi

# ── 6. 硬件配置（必须在挂载之后）────────────────────────────────────
# 与 install.sh 共用同一份实现（scripts/lib/host-config.sh）。
# 显式传 $ROOT：确保探测的是目标系统，而不是 Live ISO 自己。
HOSTNAME="$HOST"
host_config_generate_hardware "$ROOT" true
git -C "$REPO_REAL" add -A

# ── 7. 把仓库放进新系统，并安装 ─────────────────────────────────────
if [ "$REPO_REAL" != "$(readlink -f "$ROOT")/etc/nixos" ]; then
  mkdir -p "$ROOT/etc/nixos"
  cp -a "$REPO_REAL/." "$ROOT/etc/nixos/"
  git -C "$ROOT/etc/nixos" add -A 2>/dev/null || true
  INSTALL_FLAKE="$ROOT/etc/nixos"
else
  INSTALL_FLAKE="$REPO_REAL"
fi

# 安装前硬校验：目标主机配置必须带非空密码，否则 nixos-install 生成的 /etc/shadow
# 里是 "!"，装完无法登录。判据与 install.sh 生成后的校验一致，并额外接受手工写的
# hashedPassword / initialPassword / initialHashedPassword（null 或缺失一律拦下）。
INSTALL_HOST_CFG="$INSTALL_FLAKE/hosts/$HOST/configuration.nix"
[ -f "$INSTALL_HOST_CFG" ] || die "找不到目标主机配置: $INSTALL_HOST_CFG"
grep -qE '^[[:space:]]*(password|hashedPassword|initialPassword|initialHashedPassword)[[:space:]]*=[[:space:]]*"[^"]+"' "$INSTALL_HOST_CFG" \
  || die "hosts/$HOST/configuration.nix 没有有效密码（password 为 null 或缺失），继续安装会得到无法登录的系统；请先编辑该文件写入密码再重跑（分区已完成可用 RESUME=1）"

info "开始安装（盘已就绪；若失败可加 RESUME=1 重跑，无需重新格式化）"
# accept-flake-config：flake 的 nixConfig（extra-substituters / extra-trusted-public-keys）
# 只在接受 flake 配置时生效；不加这个开关，非交互场景下 nix 可能卡在
# "do you want to allow configuration setting" 的确认上（install.sh 里同样处理）。
nixos-install --flake "$INSTALL_FLAKE#$HOST" --option accept-flake-config true

info "安装完成。重启后检查：lsblk -f ; findmnt / /boot ; systemctl --failed"
info "配置文件位于 $ROOT/etc/nixos（与方式一一致）"
