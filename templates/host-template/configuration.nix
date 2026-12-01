# ========================================================================
# 主机配置模板（手动新建主机时参考）
# install.sh 会自动生成对应模板，本文件仅作手动创建时的参考
# ========================================================================
#
# 手动新建主机的步骤：
#   1. 复制本模板: cp -r templates/host-template hosts/<新主机名>
#   2. 重命名: mv hosts/<新主机名>/configuration.template.nix hosts/<新主机名>/configuration.nix
#      或者直接创建 hosts/<新主机名>/configuration.nix 并参考本文件结构
#   3. 修改 networking.hostName、users.users.<你的用户名>、home-manager.users.<你的用户名>
#   4. 创建 home/hosts/<新主机名>.nix（参考 install.sh 生成的内容）
#   5. 无需修改 flake.nix —— builtins.readDir 自动发现新目录
#   6. 如果有私有硬件配置，运行 sudo nixos-generate-config --show-hardware-config
#      并将输出加入 imports 列表（与 install.sh 保持一致的可选行为）
# ========================================================================

{ config, lib, pkgs, ... }:

let
  # 主机名会在 flake.nix mkHost 自动推断，这里覆盖也可
  hostName = "your-hostname";

  # ====== 用户声明（改为你的真实用户名，与 home-manager.users 保持一致）======
  # install.sh 生成的主机直接用脚本输入的 -U 用户名替换两处 <YOUR_USERNAME>
  username = "youruser";
in
{
  # ====== 必须的导入 ======
  imports = [
    # 通用系统配置（default + hardware-common 通用驱动 + desktop-common）
    ../common/default.nix

    # ====== 主机类型模块（按需添加）======
    # 桌面/笔记本 + 桌面环境
    ../../modules/desktops/desktop.nix

    # 笔记本额外: WiFi 省电 / 电源管理 / 蓝牙
    # ../../modules/hardware/bluetooth.nix

    # NVIDIA 显卡（RTX 30/40 推荐 open-kernel-module，40+ 自动用它）
    # ../../modules/hardware/nvidia.nix

    # ====== 可选: 私有硬件配置 ======
    # sudo nixos-generate-config --show-hardware-config > hosts/<host>/hardware-configuration.nix
    # 然后取消下一行注释
    # ./hardware-configuration.nix
  ];

  networking.hostName = hostName;

  # ====== 用户声明下沉到每台主机 ======
  # 预置 demo 主机用 users.users.demo; 真实主机请改为自己的用户名
  users.users.${username} = {
    isNormalUser = true;
    extraGroups = [ "wheel" "networkmanager" "docker" "video" "audio" ];
    shell = pkgs.zsh;
  };

  # ====== Home Manager 绑定 ======
  # 每台主机自己声明，mkHost 不再硬编码 USERNAME
  home-manager.users.${username} = import ../../home/hosts/${hostName}.nix;

  # ====== 硬件内核参数（GPU 自动检测示例）======
  # NVIDIA (legacy proprietary: RTX < 30)
  # boot.kernelParams = [ "nvidia_drm.modeset=1" "fbdev=1" ];

  # AMD (gcn2/gcn3 + gcn4+)
  # boot.kernelParams = [ "amdgpu.si_support=1" "amdgpu.cik_support=1" ];
}
