# NVIDIA 显卡驱动（可选启用）
# 默认关闭（NVIDIA 需要专有驱动，硬件探测后按需启用）
# 启用方式: 在主机 configuration.nix 的 imports 里加入本模块，或直接覆盖
# 详细选项见 https://nixos.org/manual/nixos/unstable/#nixos-optional-hardware-nvidia
{ pkgs, lib, ... }:

{
  hardware.nvidia = {
    enable = lib.mkDefault false;
    modesetting.enable = lib.mkDefault true;
    powerManagement.enable = lib.mkDefault true;
    powerManagement.finegrained = lib.mkDefault true;
    # open = true: 使用开源内核模块（RTX 40+ 推荐）
    # open = false: 使用专有内核模块（30xx 及以前推荐）
    open = lib.mkDefault false;
  };
}
