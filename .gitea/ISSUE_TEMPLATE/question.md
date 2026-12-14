---
name: 💬 安装 / 配置问题
about: "怎么装不上"、"怎么开 Docker" 这类使用类问题
title: "q: <问题一句话>"
labels: question
assignees: ""
---

<!--
  ⚠️ 提 Issue 之前请先检查下面的文档：
  
  ✅ 安装指南：docs/migration.md
  ✅ Demo 快速安装：docs/demo.md
  ✅ FAQ（最可能有你问题的答案）：docs/faq.md
  ✅ 架构说明：docs/architecture.md
  
  如果文档里没找到答案，再填写下面的问题。
-->

## 你已经查过哪些文档？

<!-- 勾上你已经看过的 -->
- [ ] README.md（包含快速安装）
- [ ] docs/faq.md
- [ ] docs/migration.md
- [ ] docs/architecture.md
- [ ] docs/demo.md

## 你的问题

<!-- 详细说一下你想做什么、卡住在哪一步、已经尝试了什么 -->

## 环境

- **Hypervisor**: (QEMU / VMware / VirtualBox / 裸机)
- **仓库 commit**: (`git rev-parse HEAD`)
- **目标主机**: (demo / 你自己的主机名)

---

## 填写示例

<!-- 👇 真实 Issue 参考，提交时删掉这整个 section -->

**标题**: `q: 主机是 laptop，想装 Hyprland + DMS Shell，不改 mkDefault 的情况下怎么 override？`

**你已经查过哪些文档?**
- [x] README.md
- [x] docs/faq.md （查了 "怎么换窗口管理器"）
- [x] docs/architecture.md （看了 desktop 模块表）
- [ ] docs/demo.md
- [ ] docs/migration.md

**你的问题**:
我看 FAQ 里说 "不改模块文件，改 hosts/<host>/configuration.nix"。但我翻了 modules/desktops/hyprland.nix 看到它是被 desktop.nix 动态 import 的。

具体场景是：我有一台 laptop 主机，现在跑的是 Niri + Noctalia（lite.nix 精简入口）。想换成 Hyprland + DMS Shell。

我已经做了：
1. 在 hosts/laptop/configuration.nix 里加了 `desktop.windowManager = "hyprland"; desktop.shell = "dms";`
2. 跑 `nixos-rebuild switch` 报错 `attribute 'windowManager' missing`

错误信息里说 `config.wayland.windowManager != config.desktop.windowManager`，好像是 namespace 写错了？

**环境**:
- Hypervisor: 裸机（ThinkPad T14）
- 仓库 commit: 286cf39
- 目标主机: laptop
