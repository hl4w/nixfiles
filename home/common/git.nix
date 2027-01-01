# Git 全局配置（Home Manager）
# 所有值都用 mkDefault，允许每台主机在 home/hosts/<host>.nix 覆盖
# （install.sh 首次安装时往那里写真实姓名/邮箱/GPG key）
{ pkgs, lib, config, ... }:

{
  programs.git = {
    enable = true;
    signing = {
      key = lib.mkDefault "your-gpg-key-id";
      signByDefault = lib.mkDefault false;
    };
    # HM 26.05 起 userName/userEmail/extraConfig 已合并进 settings.submodule
    settings = {
      user = {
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
