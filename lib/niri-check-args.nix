# niri 配置校验用的参数集合（只给 flake 的 checks / 其他校验场景使用）
#
# 为什么单独成文件:
#   home/common/niri-config.nix 是纯函数，Home Manager 侧用主机的真实配置喂它；
#   flake 侧过去是手工再写一遍同一批参数 —— 已经漂移过一次（demo 把 cornerRadius
#   改成 12.0 后，check 还在校验 8.0）。现在 flake 只从这里取，不再自带一份。
#
# 与 demo 实际配置的关系（逐项核对过）:
#   accentHex / inactiveHex  = modules/desktops/theme-options.nix 的默认值，
#                              demo 没有覆盖 → 与 demo 实际生成的 KDL 一致
#   apps.*                   = home/common/niri.nix 的默认值；其中 browser / editor
#                              是 demo 在 home/hosts/demo.nix 里显式设的值
#                              （terminal=foot、fileManager=nemo、
#                               launcher=rofi -show drun -replace -i、powerMenu=powermenu）
#   polkitAgent              = demo 的 desktop.polkitAgent 选型对应的可执行文件路径，
#                              写法与 home/common/niri.nix 的派生逻辑一致
#   imeArgs                  = demo 启用了 fcitx5 中文输入法，因此有 fcitx5 -d 自启项
#   cornerRadius             = home/common/niri.nix 的默认值，demo 不再单独覆盖
#   focusRingWidth / borderWidth = 同上，默认值
#   outputName / outputScale = demo 的 niri.outputName（VM 显示连接器），scale 用默认 1.0
#
# 注意: 这里刻意写成「全部 bind 都生成 + demo 的实际取值」的最大集合，
#       不依赖具体主机的 null 覆盖（例如别的 niri 主机会把 browser / editor 设为 null）。
{ pkgs }:
{
  accentHex = "#3584e4";
  inactiveHex = "#3d3d3d";

  apps = {
    terminal = "foot";
    fileManager = "nemo";
    launcher = "rofi -show drun -replace -i";
    browser = "firefox";
    editor = "foot -e nvim";
    powerMenu = "powermenu";
  };

  polkitAgent = "${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1";

  # 输入法自启也进校验：spawn-at-startup 的 KDL 写法交给 niri validate 兜底
  imeArgs = [ "fcitx5" "-d" ];

  cornerRadius = 12.0;
  focusRingWidth = 1.0;
  borderWidth = 1.0;

  outputName = "Virtual-1";
  outputScale = 1.0;
}
