#!/usr/bin/env bash
# 组合矩阵的 eval-only 检查 —— 手动运行的脚本，不进 flake 输出，也不被 nix flake check 触发
#
# 为什么需要它：
#   本仓库的四种桌面组合（niri|hyprland × dms|noctalia）只有在「某台真机选中它」时
#   才会被求值 —— 装机本身即是最强的验证（eval + build + 运行时）。
#   代价是：**没有主机的组合在 HEAD 上没有任何覆盖**。改动共享模块或执行
#   nix flake update 把它弄坏时无人察觉，直到第一个选中它的用户装机失败。
#   本脚本就是覆盖这些「无人组合」的回归网。
#
# 它做什么：
#   为每个组合构造一台**合成主机**（不写入 hosts/，因此不会被 builtins.readDir
#   发现），然后只强制 config.system.build.toplevel.drvPath —— 完整求值并
#   instantiate，绝不做 realisation（不下载、不编译）。
#
# 什么时候跑：
#   - nix flake update 之后（nixpkgs / home-manager / wowtype 版本变动风险最高）
#   - 改动过 modules/desktops/*、home/common/{wm,hyprland,niri,theme-*,shell}.nix 之后
#   - 发版前
#
# 用法：
#   ./scripts/check-combos.sh                        # 跑全部四个组合
#   ./scripts/check-combos.sh hyprland-noctalia      # 只跑一个
#   ./scripts/check-combos.sh niri-dms hyprland-dms  # 跑指定几个
#
# 已知取舍（均为有意为之，并非遗漏）：
#   - 磁盘沿用 disk-qemu.nix 的布局：fileSystems 必须在求值期静态确定，
#     而合成主机没有 hardware-configuration.nix，因此借一份现成的布局
#   - inputMethodEngine 固定为 "pinyin"：避免为求值而拉取 WowType flake input。
#     IME 档位不影响 WM / shell 的接线，对矩阵结论没有影响
#   - home/common/apps.nix 里的 permittedInsecurePackages 写死了精确版本号
#     （qutebrowser-3.x.y）。nixpkgs 升级后该行会过期，使本检查失败 ——
#     这正是矩阵想捕获的漂移，改版本号即可
#   - 只证明「能求值 + 能 instantiate」，不证明运行时正确（合成器 / Shell 起不来、
#     键位冲突、插件加载失败都抓不到），后者只能靠真实装机验证
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1

read -r -d '' EXPR <<'NIXEXPR' || true
let
  flake = builtins.getFlake (toString ./.);
  inherit (flake.inputs.nixpkgs) lib;
  wm = builtins.getEnv "WM";
  desktopShell = builtins.getEnv "DESKTOP_SHELL";

  cfg = lib.nixosSystem {
    system = "x86_64-linux";
    specialArgs = { inherit (flake) inputs; };
    modules = [
      ./hosts/common/default.nix
      ./modules/hardware/disk-qemu.nix
      ./modules/desktops/desktop.nix
      flake.inputs.home-manager.nixosModules.home-manager
      {
        networking.hostName = "matrix-${wm}-${desktopShell}";

        desktop = {
          windowManager = wm;
          shell = desktopShell;
          enableInputMethod = true;
          inputMethodEngine = "pinyin";
        };

        users.users.matrix = {
          isNormalUser = true;
          extraGroups = [ "wheel" "networkmanager" "video" "audio" ];
        };

        # 与 install.sh 生成的主机保持同一组 HM import：
        # WM 由 wm.nix 从 desktop.windowManager 派生，这里不写死 niri/hyprland。
        home-manager.users.matrix = {
          imports = [
            ./home/common/default.nix
            ./home/common/apps.nix
            ./home/common/theme-gtk.nix
            ./home/common/wm.nix
          ];
        };

        home-manager.sharedModules = [
          { nixpkgs.config.allowUnfree = true; }
        ];
      }
    ];
  };
in
cfg.config.system.build.toplevel.drvPath
NIXEXPR

COMBOS=("$@")
if [ ${#COMBOS[@]} -eq 0 ]; then
  COMBOS=(niri-dms niri-noctalia hyprland-dms hyprland-noctalia)
fi

echo "eval-only 组合矩阵检查（只 instantiate，不构建）"
echo

fail=0
for combo in "${COMBOS[@]}"; do
  wm="${combo%%-*}"
  desktop_shell="${combo##*-}"

  case "$wm" in
    niri | hyprland) ;;
    *) echo "跳过未知组合: $combo（格式应为 <niri|hyprland>-<dms|noctalia>）" >&2; fail=1; continue ;;
  esac
  case "$desktop_shell" in
    dms | noctalia) ;;
    *) echo "跳过未知组合: $combo（格式应为 <niri|hyprland>-<dms|noctalia>）" >&2; fail=1; continue ;;
  esac

  printf '==> %s ... ' "$combo"
  # 每个组合各起一个 nix 进程：内存占用有界，单个组合失败也不会拖累其它组合
  if drv=$(WM="$wm" DESKTOP_SHELL="$desktop_shell" \
      nix eval --raw --impure --expr "$EXPR" 2>&1); then
    echo "OK"
    echo "    $drv"
  else
    echo "FAILED"
    printf '%s\n' "$drv" | sed 's/^/    /'
    fail=1
  fi
done

echo
if [ "$fail" -ne 0 ]; then
  echo "有组合求值失败。注意：这不一定是该组合本身的问题 ——" >&2
  echo "也可能是 nixpkgs 升级后某个包属性 / 选项改名（例如 apps.nix 里的" >&2
  echo "qutebrowser 版本号、或 dms-shell 更名 dux-shell）。按报错定位即可。" >&2
  exit 1
fi
echo "全部通过。"
