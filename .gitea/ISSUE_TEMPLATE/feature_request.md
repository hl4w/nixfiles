---
name: ✨ Feature Request
about: 想要新功能、新模块、新包
title: "feat: <想要什么>"
labels: enhancement
assignees: ""
---

## 动机

<!-- 为什么想要这个？解决什么痛点？ -->

## 期望行为

<!-- 详细描述期望效果，最好附带示例配置 -->

## 建议实现路径（可选）

<!-- 如果你有想法，可以写：改哪个文件、加什么 option、要不要 mkDefault -->

## 你愿意自己实现吗？

- [ ] 愿意，可以提交 PR
- [ ] 有时间也可以尝试，需要一些指引
- [ ] 完全没思路，希望核心开发者来做

---

## 填写示例

<!-- 👇 真实 Issue 参考，提交时删掉这整个 section -->

**标题**: `feat: 新增 theme-options.nix 里增加 backgroundHex 选项用于自动生成壁纸背景色`

**动机**:
现在 unified-theme.nix 只消费 accentHex / inactiveHex 来设置窗口和 SDMM 颜色。但 pywal 从壁纸生成的配色里还有 background / foreground 等色板，GTK 主题也能自动跟随，目前需要手动改 home/common/theme-gtk.nix 里的硬编码色值。

**期望行为**:
1. 在 modules/desktops/theme-options.nix 新增 `desktop.backgroundHex` 选项（mkDefault 某个深色，比如 `#1e1e1e`）
2. unified-theme.nix 消费这个选项，注入到 xdg 环境变量（XDG_COLOR_BACKGROUND）
3. home/common/theme-gtk.nix 从 osConfig.desktop.backgroundHex 读取，动态写入 GTK 主题的 `background-color`
4. 不是 mkDefault false —— 默认值够用，想个性化的主机 override 即可

**建议实现路径**:
- theme-options.nix: `desktop.backgroundHex = lib.mkDefault "#1e1e1e";`
- unified-theme.nix: 在 environmentVariables 里加 `XDG_COLOR_BACKGROUND = config.desktop.backgroundHex;`
- theme-gtk.nix: GTK CSS 里用 `$desktop.backgroundHex` 替换硬编码
- 不需要改 flake.nix，不需要 mkDefault false

**你愿意自己实现吗?**
- [x] 有时间也可以尝试，需要一些指引
