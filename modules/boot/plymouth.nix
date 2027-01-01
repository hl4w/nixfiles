{ pkgs, lib, ... }:

{
  boot = {
    plymouth = {
      enable = true;
      theme = "spinner";
      # 可选：自定义字体
      # font = "${pkgs.hack-font}/share/fonts/truetype/Hack-Regular.ttf";
      logo = ../../.gite/assets/logo-256.png;  # 仓库内图标，路径相对本文件
    };
    # Plymouth 需要 systemd initrd，而 26.05 里 boot.initrd.systemd.enable 已是默认值
  };
}