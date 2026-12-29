{ pkgs, lib, ... }:

{
  boot = {
    plymouth = {
      enable = true;
      theme = "spinner";  # 使用 spinner 主题
      # 可选：自定义字体
      # font = "${pkgs.hack-font}/share/fonts/truetype/Hack-Regular.ttf";
      logo = ../../.gite/assets/logo-256.png;  # 仓库内图标，路径相对本文件
    };
    # NixOS 26.05 中 boot.initrd.systemd.enable 已成为默认值，无需显式设置
    # 但保留在此处作为文档说明，表明 Plymouth 需要 systemd initrd
  };
}