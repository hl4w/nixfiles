# Noctalia-Shell 配置模块
# 现代化桌面集成 Shell，提供完整的桌面体验
# 命名说明: nixos-26.05 中 noctalia-shell(v4 legacy) 与 noctalia(v5) 同时存在，
#           上游 v5 不是改名替换，而是全新实现（配置文件不迁移）
{ pkgs, lib, config, ... }:

let
  cfg = config.desktop.noctalia;
in
{
  options.desktop.noctalia = {
    enableBluetooth = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        是否启用 Blueman（Noctalia 的蓝牙面板依赖它）。
        VM/demo 没有蓝牙适配器，开启只会让 applet 空转报错，可按主机关闭。
      '';
    };

    enablePowerManagement = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        是否启用 upower / power-profiles-daemon / powerManagement 钩子。
        这些是 Noctalia 电量与电源面板的依赖；没有电池的 VM 可以关闭。
      '';
    };
  };

  config = lib.mkIf (config.desktop.shell == "noctalia") {
    environment.systemPackages = with pkgs; [
      # ===== 必需依赖 =====
      # noctalia-shell 4.x 已在包内包装了 brightnessctl / cliphist / ddcutil /
      # wlsunset / wl-clipboard / wlr-randr / imagemagick / bluez 等运行时依赖
      noctalia-shell         # Noctalia-Shell 主程序（v4 legacy，Quickshell 版）

      # ===== 托盘支持 =====
      # 不再装 networkmanagerapplet / pavucontrol：Noctalia 自带网络/音量面板，
      # 两套 applet 同时存在只会在托盘里重复出图标
      libayatana-appindicator  # GTK 托盘图标支持（libappindicator-gtk3 已从 nixpkgs 移除）
    ];

    # 启用必需的系统服务（依据 Noctalia 官方 NixOS 文档）
    # 注意: 不再显式设置 services.dbus.enable = true —— 26.05 里桌面环境模块
    # 会自动拉取 dbus，显式设置反而可能产生 type mismatch
    powerManagement.enable = cfg.enablePowerManagement;                 # 电源管理（挂起/休眠钩子）
    # blueman 用 mkDefault：modules/hardware/bluetooth.nix 也会把同一个选项设成 true，
    # 两边都用普通优先级会报 conflicting definition；这里让位给显式导入蓝牙模块的主机
    services.blueman.enable = lib.mkDefault cfg.enableBluetooth;        # 蓝牙图形管理
    services.power-profiles-daemon.enable = cfg.enablePowerManagement;  # 电源配置服务
    services.upower.enable = cfg.enablePowerManagement;                 # 电量/电源信息（Noctalia 必需）
  };
}
