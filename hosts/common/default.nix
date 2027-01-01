# 主机公共配置模块：汇总所有主机类型共享的基础配置
# 用户声明（users.users.<name> + home-manager.users.<name>）在各主机自己的
# configuration.nix 里，由 install.sh 生成新主机时写入。
{ pkgs, ... }:

{
  imports = [
    ./hardware-common.nix         # 硬件公共配置（显卡、内核、音频等）
    ./desktop-common.nix          # 桌面公共配置
    ../../modules/hardware/mouse.nix    # 鼠标配置（侧键支持）
    ../../modules/boot/default.nix   # 启动配置（UEFI、systemd-boot）
    ../../modules/system/default.nix  # 系统级公共配置
    ../../modules/services/default.nix # 服务配置（网络、安全、虚拟化）
  ];

  # NixOS 状态版本（保持兼容性）
  system.stateVersion = "26.05";
}
