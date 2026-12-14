---
name: 🐛 Bug Report
about: 安装失败、构建报错、运行崩溃等问题
title: "bug: <一句话描述>"
labels: bug
assignees: ""
---

<!--
  ⚠️ 请先确认这不是已知问题：
  1. 检查 FAQ：docs/faq.md
  2. 搜索现有 Issue：https://git.hl4w.com/hl4w/nixfiles/issues
  3. 确认已 `git fetch && git reset --hard origin/master` 拉到最新代码
-->

## 环境

- **Hypervisor**: (QEMU / VMware / VirtualBox / Proxmox / 裸机 / 其他)
- **NixOS ISO 版本**: (下载时的文件名或 `nixos-version` 输出)
- **仓库 commit**: (git rev-parse HEAD 的输出)
- **目标主机**: (demo / 你自己的主机名)
- **硬件**: (CPU / GPU / 磁盘类型 sda 还是 nvme0n1)

## 问题描述

<!-- 用一两句话说清楚什么东西挂了、预期是什么、实际是什么 -->

## 复现步骤

```bash
# 把你执行的命令完整贴在这里，例如：
sudo bash scripts/setup-disk.sh /dev/sda demo demo
sudo nixos-rebuild switch --flake .#demo
```

## 实际输出 / 报错

<!-- 把报错日志粘贴在 ``` 代码块里；如果太长可以只贴最后 50 行 -->
```

## 补充信息

<!-- 可选：截图、dmesg、journalctl、配置片段等 -->

---

## 填写示例

<!-- 👇 真实 Issue 参考，提交时删掉这整个 section -->

**标题**: `bug: setup-disk.sh 在 QEMU 上刷新分区表时 sysfs Permission denied`

**环境**:
- Hypervisor: QEMU/KVM
- NixOS ISO 版本: nixos-minimal-26.05.3345.linux-x86_64.iso
- 仓库 commit: a088a1d
- 目标主机: demo
- 硬件: Ryzen 5 5600X / NVIDIA RTX 3070 / /dev/sda (VirtIO)

**问题描述**:
setup-disk.sh 在第 340 行刷新内核分区表时报 `Permission denied`，虽然脚本继续执行但看起来很吓人。实际 EFI 分区最终还是识别到了，安装没有失败。

**复现步骤**:
```bash
# QEMU demo 全新安装
sudo bash scripts/setup-disk.sh /dev/sda demo demo
# 选择默认值一路回车
```

**实际输出**:
```
[INFO] 刷新内核分区表（强制）...
./setup-disk.sh: line 340: /sys/block/sda/sda1/partition: Permission denied
./setup-disk.sh: line 340: /sys/block/sda/sda2/partition: Permission denied
[INFO] EFI 分区： /dev/sda1
```

**补充信息**:
查了 FAQ 没说这个问题，hypervisor 是 QEMU，磁盘是 VirtIO 类型。
