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
