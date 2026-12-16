#!/usr/bin/env bash
# install-disk.sh <host> —— 通用安装入口（Step A）
#
# 定位：安装侧改用 disko 建表/格式化/挂载（声明来自 hosts/<host> 的 disk.*），
#       运行时 fileSystems 仍由 modules/hardware/disk-*.nix 提供，本脚本不碰它们。
#
# 用法:
#   sudo ./scripts/install-disk.sh demo
#   FORCE=1 sudo ./scripts/install-disk.sh demo     # 磁盘有残留签名时强制继续
#   FLAKE_DIR=/mnt/etc/nixos sudo ./scripts/install-disk.sh demo
#
# 前置：
#   - 目标主机配置文件里必须声明 disk.device，且与下面提示输入的盘一致
#   - 仓库已 clone 到 $FLAKE_DIR（默认 /mnt/etc/nixos）
set -euo pipefail

FLAKE_DIR=${FLAKE_DIR:-/mnt/etc/nixos}
HOST=${1:-}
NIX=(nix --extra-experimental-features 'nix-command flakes')

die() { echo "[ERROR] $*" >&2; exit 1; }

usage() {
  sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
  exit 1
}
[ -n "$HOST" ] || usage
[ -d "$FLAKE_DIR" ] || die "找不到 $FLAKE_DIR（用 FLAKE_DIR=... 指定仓库路径）"
cd "$FLAKE_DIR"

# ── 1. 从配置读取期望值（配置是唯一事实来源）─────────────────────────────
DEVICE=$("${NIX[@]}" eval --raw ".#diskoConfigurations.$HOST.disko.devices.disk.main.device") \
  || die "主机 $HOST 没有声明 disk.device（或 diskoConfigurations 未产出）"
MIN_GIB=$("${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.disk.minSizeGiB")
PREFIX=$("${NIX[@]}" eval --raw ".#nixosConfigurations.$HOST.config.disk.labelPrefix")
DEVICE_REAL=$(readlink -f "$DEVICE") || die "配置里的 $DEVICE 不存在"

# ── 2. 候选盘（稳定标识优先 by-id → by-path → 内核名）────────────────────
list_install_targets() {
  local dev base type rm tran id size model
  for dev in /sys/block/*; do
    base=$(basename "$dev"); dev="/dev/$base"
    [ -b "$dev" ] || continue
    [ "$(lsblk -dno TYPE "$dev")" = "disk" ] || continue        # 跳过 rom / loop
    [ "$(lsblk -dno RM "$dev")" = "0" ] || continue             # 跳过可移动介质
    tran=$(lsblk -dno TRAN "$dev"); [ "$tran" = "usb" ] && continue
    id=$(find -L /dev/disk/by-id -maxdepth 1 -samefile "$dev" 2>/dev/null \
         | grep -vE -- '-part[0-9]+$' | grep -E '/(ata|nvme|scsi|virtio)-' | head -1)
    [ -z "$id" ] && id=$(find -L /dev/disk/by-id -maxdepth 1 -samefile "$dev" 2>/dev/null \
         | grep -vE -- '-part[0-9]+$' | head -1)
    [ -z "$id" ] && id=$(find -L /dev/disk/by-path -maxdepth 1 -samefile "$dev" 2>/dev/null \
         | grep -vE -- '-part[0-9]+$' | head -1)
    size=$(lsblk -dno SIZE "$dev"); model=$(lsblk -dno MODEL "$dev" | xargs)
    printf '%s\t%s\t%s\t%s\n' "${id:-$dev}" "$size" "$tran" "$model"
  done
}

echo "== 可用磁盘（已过滤安装介质 / 可移动设备）=="
list_install_targets
echo
echo "配置里为 $HOST 声明的是: $DEVICE"
read -rp "请再输入一次目标盘（必须与配置一致）: " INPUT_DISK
[ "$INPUT_DISK" = "$DEVICE" ] || die "与配置不一致。请先改 hosts/$HOST/configuration.nix 的 disk.device"

# ── 3. 防误清检查 ────────────────────────────────────────────────────────
SIZE_GIB=$(( $(lsblk -bno SIZE "$DEVICE_REAL") / 1024 / 1024 / 1024 ))
[ "$SIZE_GIB" -ge "$MIN_GIB" ] || die "$DEVICE 仅 ${SIZE_GIB}G，低于下限 ${MIN_GIB}G"

mountpoint -q /mnt && die "/mnt 仍处于挂载状态，先 umount -R /mnt"
if swapon --show=NAME --noheadings | grep -Fq "$DEVICE_REAL"; then
  die "该盘仍有活动 swap，先 swapoff"
fi
if wipefs -n "$DEVICE_REAL" | grep -qE '^/dev/' && [ "${FORCE:-0}" != 1 ]; then
  echo "[WARN] 磁盘上检测到残留签名："
  wipefs -n "$DEVICE_REAL" | sed 's/^/       /'
  die "确认无数据后加 FORCE=1 重跑"
fi

# 分区名冲突：同名前缀已被别的盘占用 → by-partlabel 解析会歧义
for link in /dev/disk/by-partlabel/"$PREFIX"-*; do
  [ -e "$link" ] || continue
  pk=$(lsblk -no PKNAME "$(readlink -f "$link")" 2>/dev/null | head -1)
  [ "/dev/$pk" = "$DEVICE_REAL" ] || die "分区名冲突：$link 属于 /dev/$pk（不是 $DEVICE）"
done

echo
echo "== 将在 $DEVICE 上创建 =="
"${NIX[@]}" eval --json ".#diskoConfigurations.$HOST.disko.devices.disk.main.partitions" \
  | tr ',' '\n' | grep -E '"(boot|root)"' | sed 's/^/       /' || true
lsblk -f "$DEVICE_REAL" || true

read -rp "输入 ERASE $DEVICE 确认清空: " ans
[ "$ans" = "ERASE $DEVICE" ] || die "已取消"

# ── 4. 快照（装前）→ disko → 快照（装后）────────────────────────────────
lsblk -dpno NAME,SERIAL,SIZE | sort > /tmp/disks.before

git -C "$FLAKE_DIR" add -A
# NOTE: 这里用上游 disko CLI；flake.lock 里的 disko 输入用于 Step B 的 NixOS 模块。
"${NIX[@]}" run github:nix-community/disko -- \
  --mode destroy,format,mount --flake "$FLAKE_DIR#$HOST"

lsblk -dpno NAME,SERIAL,SIZE | sort > /tmp/disks.after
if ! diff -q /tmp/disks.before /tmp/disks.after >/dev/null; then
  echo "[WARN] 磁盘清单有变化，确认只有目标盘被改动："
  diff /tmp/disks.before /tmp/disks.after || true
fi

nixos-install --flake "$FLAKE_DIR#$HOST"
echo "[OK] 安装完成。重启后检查: lsblk -f ; findmnt / /boot ; systemctl --failed"
