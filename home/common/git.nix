# Git 全局配置（Home Manager）
# 所有值都用 mkDefault，允许每台主机通过 home-manager.users.<host>.nix 覆盖
# 新用户首次安装由 install_cn.sh 在 home/hosts/<host>.nix 里写真实值
{ pkgs, lib, config, ... }:

{
  programs.git = {
    enable = true;
    signing = {
      key = lib.mkDefault "your-gpg-key-id";
      signByDefault = lib.mkDefault false;
    };
    # Home Manager 26.05: userName/userEmail/extraConfig 已合并进 settings.submodule
    settings = {
      user = {
        # mkDefault 让主机级模块可以覆盖真实名/邮箱
        # （install_cn.sh 在 home/hosts/<host>.nix 里写 programs.git.settings.user = {...} 来覆盖）
        name = lib.mkDefault "Your Name";
        email = lib.mkDefault "your.email@example.com";
      };
      core = {
        editor = "nvim";
        pager = "less -FRX";
      };
      pull = {
        rebase = false;
      };
      push = {
        default = "simple";
      };
      color = {
        ui = "auto";
      };
    };
  };
}
