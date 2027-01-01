# 用户级 CLI 工具（按系统层开关分档，宿主可关）
#   基础 — 搜索/文件/系统工具，任何主机都需要
#   开发 — devTools.enable：yazi/dust/duf/tokei/hyperfine/procs + home-manager CLI
#   取色 — desktop.wallpaperColor.enable：imagemagick（通用图像工具）
# demo 主机三个开关都关，只留基线段。
{ pkgs, lib, inputs, config, osConfig, ... }:

{
  home.packages =
    (with pkgs; [
      ripgrep
      fd
      fzf

      bat
      eza

      fastfetch
      btop

      zoxide
      starship
    ])
    ++ lib.optionals osConfig.devTools.enable (with pkgs; [
      yazi
      dust
      duf
      tokei
      hyperfine
      procs

      # 取自 flake input 而非 nixpkgs，保证与 nixosModules.home-manager 版本一致。
      # 本仓库把 HM 作为 NixOS 模块集成（home-manager.users.<name>），flake 未导出
      # homeConfigurations，因此激活/回滚用 sudo nixos-rebuild switch --flake .#<hostname>
      # 而不是 home-manager switch（后者会报 "no homeConfigurations"）。
      inputs.home-manager.packages.${pkgs.stdenv.hostPlatform.system}.home-manager
    ])
    # server 主机没有 desktop 子树（不 import modules/desktops/desktop.nix），
    # 用 attrByPath 取默认 false，避免抛 attribute 'desktop' missing
    ++ lib.optionals (lib.attrByPath [ "desktop" "wallpaperColor" "enable" ] false osConfig) (with pkgs; [
      imagemagick
    ]);

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableZshIntegration = true;
  };

  # yazi 包本身也在开发档里，关闭时不生成配置
  programs.yazi = lib.mkIf osConfig.devTools.enable {
    enable = true;
    enableZshIntegration = true;
    # HM yazi 模块没有顶级 shell 选项，只能放 settings 下（对应 yazi.toml 的 [shell] 段）
    settings = {
      shell = {
        enableZoxideIntegration = true;  # Ctrl+G 再 z 用 zoxide 跳转
      };
    };
  };
}
