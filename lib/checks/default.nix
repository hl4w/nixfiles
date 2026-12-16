# checks 入口：把「每台主机真实产出的东西」翻译成 checks.<system>.<name>
#
# 为什么遍历主机而不是枚举「组合」:
#   四种组合（niri|hyprland × dms|noctalia）不是配置对象，而是
#   desktop.windowManager + desktop.shell 两个 option 的取值结果 ——
#   主机有几个，checks 就覆盖几个，组合维度由 option 自己决定。
#   没有对应主机时（例如只有 niri 主机却想验证 hyprland 组合），
#   需要另外造 eval-only 变体，而不是在这里加分支。
#
# 边界约束: 本文件只消费 nixosConfigurations / hostNames，不 import home/ 内部实现
#           （否则 flake 与 home/ 形成反向依赖，home/ 一重构就会牵动 flake）。
{ lib
, nixosConfigurations
, hostNames
, systems ? [ "x86_64-linux" ]
}:

let
  niri = import ./niri.nix;
  hyprland = import ./hyprland.nix;

  # 单台主机 → { <check 名> = derivation; }
  # 关注点按 desktop.windowManager 分派；新增关注点只需在这里多加一行 optionalAttrs。
  checksForHost = name: let
    cfg = nixosConfigurations.${name}.config;
    hostPkgs = nixosConfigurations.${name}.pkgs;   # 用主机自己的 niri/lua 版本
    ctx = { inherit name cfg hostPkgs lib; };
    wm = cfg.desktop.windowManager;
    hyprlandChecks = hyprland ctx;
  in
    lib.optionalAttrs (wm == "niri") (niri ctx)
    // lib.optionalAttrs (wm == "hyprland")
      # 标了 hyprland 却找不到 hyprland.lua：要么主机没走 HM 的 hyprland 模块，
      # 要么上游改了生成的文件名。这里发声，避免这个 check 静默消失。
      # 注意 warn 附在 {} 上：foldl' 的 // 会强制它，所以 eval 期就会打印。
      (if hyprlandChecks == { }
       then lib.warn ''
         ${name}: desktop.windowManager = "hyprland"，但没有找到 Home Manager 的
         xdg.configFile."hypr/hyprland.lua"（预期落盘 $XDG_CONFIG_HOME/hypr/hyprland.lua）。
         该主机因此不会产出 hyprland 配置校验；若上游改了文件名，请同步 lib/checks/hyprland.nix。''
         { }
       else hyprlandChecks);
in
  # systems 只用于满足 checks 的「按 system 分组」约定；具体取包走 hosts 自己的 pkgs。
  # 多 arch 时要按 cfg.nixpkgs.hostPlatform.system 分组，不能沿用这里。
  lib.genAttrs systems (_system:
    lib.foldl' (acc: name: acc // checksForHost name) { } hostNames)
