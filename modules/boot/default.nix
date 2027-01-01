{ pkgs, lib, ... }:

{
  imports = [
    ./plymouth.nix
  ];

  boot = {
    loader = {
      # EFI 相关选项位于 boot.loader.efi（不存在 boot.efi）
      efi = {
        canTouchEfiVariables = true;
        efiSysMountPoint = "/boot";
      };
      systemd-boot = {
        enable = true;
        configurationLimit = 3;
      };
      timeout = 0;  # 隐藏引导菜单，按任意键可显示
      grub.enable = false;
      generic-extlinux-compatible.enable = false;
    };
    # NixOS 26.05 中 boot.initrd.systemd.enable 已成为默认值，无需显式设置
    consoleLogLevel = 3;
    initrd.verbose = false;
    kernelParams = [
      "quiet"
      "splash"
      "rd.udev.log_level=3"          # 限制 udev 日志级别
      "rd.systemd.show_status=auto"
    ];
  };
}