# checks 入口：把「每台主机实际产出的东西」映射为 checks.<system>.<name>
#
# 为什么遍历主机而不是枚举「组合」: 四种组合（niri|hyprland × dms|noctalia）不是
#   配置对象，而是 desktop.windowManager + desktop.shell 两个 option 的取值结果 ——
#   主机有几个，checks 就覆盖几个。没有对应主机时（例如只有 niri 主机却想验证
#   hyprland 组合），需要另外构造 eval-only 变体，而不是在这里加分支。
#
# 边界约束: 本文件只消费 nixosConfigurations / hostNames，不 import home/ 内部实现
#           （否则 flake 与 home/ 形成反向依赖，home/ 一重构就会牵动 flake）。
#
# pkgsFor: 与主机无关的 check（如清单一致性）需要有，且不能借某台主机的 pkgs ——
#           那些 check 在主机数为 0 时也应能跑。
{ lib
, pkgsFor
, nixosConfigurations
, hostNames
, systems ? [ "x86_64-linux" ]
}:

let
  niri = import ./niri.nix;
  hyprland = import ./hyprland.nix;
  cacheSync = import ./cache-sync.nix;

  # 单台主机 → { <check 名> = derivation; }
  # 新增关注点只需在这里多加一行 optionalAttrs。
  #
  # 非桌面主机（server 只 import modules/desktops/desktop-common 之外的基础模块，
  # 不 import modules/desktops/desktop.nix）根本没有 desktop.* 这组 option，
  # 所以必须先探测「option 是否已声明且已定义」，不能直接读 cfg.desktop.windowManager
  # —— 直接读会抛 "option does not exist" / "is used but not defined"，
  # 让整个 nix flake check 失败。isDefined 不强制取值，对「漏写」的主机同样安全。
  checksForHost = name: let
    evaled = nixosConfigurations.${name};
    cfg = evaled.config;
    hostPkgs = evaled.pkgs;   # 用主机自己的 niri/lua 版本
    ctx = { inherit name cfg hostPkgs lib; };
    desktopOpts = evaled.options.desktop or { };
    wmDefined = (desktopOpts ? windowManager) && desktopOpts.windowManager.isDefined;
    wm = if wmDefined then cfg.desktop.windowManager else null;
    hyprlandChecks = hyprland ctx;
  in
    lib.optionalAttrs (wm == "niri") (niri ctx)
    // lib.optionalAttrs (wm == "hyprland")
      # 标了 hyprland 却找不到 hyprland.lua：要么主机没走 HM 的 hyprland 模块，
      # 要么上游改了生成的文件名。这里主动发声，避免该 check 静默消失。
      # lib.warn 挂在 {} 上：foldl' 的 // 会强制求值它，因此求值期就会打印。
      (if hyprlandChecks == { }
       then lib.warn ''
         ${name}: desktop.windowManager = "hyprland"，但没有找到 Home Manager 的
         xdg.configFile."hypr/hyprland.lua"（预期落盘 $XDG_CONFIG_HOME/hypr/hyprland.lua）。
         该主机因此不会产出 hyprland 配置校验；若上游改了文件名，请同步 lib/checks/hyprland.nix。''
         { }
       else hyprlandChecks)
    // lib.optionalAttrs (wm == null)
      (lib.warn ''
        ${name}: 没有定义 desktop.windowManager（不是桌面主机，或主机配置漏写了该 option），
        跳过该主机的桌面配置文件校验。如果它是桌面主机，请在 configuration.nix 里显式设置
        desktop.windowManager = "niri" 或 "hyprland"。'' { });
in
  # systems 只用于满足 checks 的「按 system 分组」约定；具体取包走 hosts 自己的 pkgs。
  # 多 arch 时要按 cfg.nixpkgs.hostPlatform.system 分组，不能沿用这里。
  #
  # 与主机无关的 check（cache-sync）在这里并入而不是放进 checksForHost：
  # 它校验的是仓库内几个文件的一致性，与有没有主机无关。
  lib.genAttrs systems (system:
    (cacheSync { inherit lib; pkgs = pkgsFor system; })
    // lib.foldl' (acc: name: acc // checksForHost name) { } hostNames)
