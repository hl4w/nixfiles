# Noctalia-Shell 配置模块
#
# 命名说明: nixos-26.05 中 noctalia-shell(v4 legacy) 与 noctalia(v5) 同时存在，
# 上游 v5 不是改名替换，而是全新实现（配置文件不迁移）。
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
      # noctalia-shell 4.x 已在包内包装了 brightnessctl / cliphist / ddcutil /
      # wlsunset / wl-clipboard / wlr-randr / imagemagick / bluez 等运行时依赖
      noctalia-shell         # v4 legacy，Quickshell 版

      # 不装 networkmanagerapplet / pavucontrol：Noctalia 自带网络/音量面板，
      # 两套 applet 同时存在只会在托盘里重复出图标
      libayatana-appindicator  # GTK 托盘图标（libappindicator-gtk3 已从 nixpkgs 移除）
    ];

    # 依据 Noctalia 官方 NixOS 文档启用必需服务。
    # 不显式设 services.dbus.enable = true：26.05 的桌面环境模块会自动拉取，
    # 显式设置反而可能产生 type mismatch。
    powerManagement.enable = cfg.enablePowerManagement;
    # 用 mkDefault 让位：modules/hardware/bluetooth.nix 也会把同一选项设成 true，
    # 两边都用普通优先级会报 conflicting definition
    services.blueman.enable = lib.mkDefault cfg.enableBluetooth;
    services.power-profiles-daemon.enable = cfg.enablePowerManagement;
    services.upower.enable = cfg.enablePowerManagement;   # Noctalia 电量面板必需
  };
}
