#!/usr/bin/env bash
# install-disk-bootstrap.sh —— 方式三的单文件入口（形态对齐方式一的 setup-disk.sh）
#
# 用法:
#   curl -fsSL -o install-disk-bootstrap.sh \
#     https://gitee.com/hl4w/nixfiles/raw/master/scripts/install-disk-bootstrap.sh
#   sudo bash install-disk-bootstrap.sh <host>
#
# 为什么不用 ./install-disk-bootstrap.sh：curl 下载的文件权限是 644，没有可执行位。
#
# 环境变量:
#   REPO_URL  覆盖仓库地址
#   WORKDIR   覆盖克隆位置（默认 /tmp/nixfiles；不能放在 /mnt 下）
set -euo pipefail

REPO_URL=${REPO_URL:-https://gitee.com/hl4w/nixfiles.git}
WORKDIR=${WORKDIR:-/tmp/nixfiles}

[ "$(id -u)" = 0 ] || { echo "[ERROR] 请用 sudo bash $0 <host>" >&2; exit 1; }
[ $# -ge 1 ] || { sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'; exit 1; }

if [ -d "$WORKDIR/.git" ]; then
  echo "[INFO] 复用已有仓库 $WORKDIR"
  git -C "$WORKDIR" pull --ff-only || echo "[WARN] 拉取失败，沿用本地版本"
else
  rm -rf "$WORKDIR"
  echo "[INFO] 克隆仓库到 $WORKDIR"
  git clone --depth 1 "$REPO_URL" "$WORKDIR"
fi

cd "$WORKDIR"
exec bash ./scripts/install-disk.sh "$@"
