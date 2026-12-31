# 用户级 CLI 工具配置模块
# 声明用户级安装的命令行工具及其相关配置
#
# 分档（按系统层开关裁剪，宿主可关）：
#   基础    — 搜索/文件/系统工具，任何主机都需要
#   开发    — devTools.enable：yazi/dust/duf/tokei/hyperfine/procs + home-manager CLI
#   取色    — desktop.wallpaperColor.enable：imagemagick（通用图像工具）
# demo 主机三个开关都关，只留基线段。
{ pkgs, lib, inputs, config, osConfig, ... }:

{
  # 用户级安装的 CLI 工具
  home.packages =
    # ===== 基础：搜索 / 文件 / 系统工具 =====
    (with pkgs; [
      # 搜索工具
      ripgrep  # 快速文本搜索工具
      fd       # 快速文件查找工具
      fzf      # 模糊搜索工具

      # 文件工具
      bat      # 增强版 cat（语法高亮）
      eza      # 增强版 ls（替代 exa）

      # 系统工具
      fastfetch # 快速系统信息展示工具
      btop     # 系统资源监控工具

      # 导航工具
      zoxide   # 智能目录导航
      starship # 跨 Shell 提示符
    ])
    # ===== 开发档（devTools.enable）=====
    ++ lib.optionals osConfig.devTools.enable (with pkgs; [
      yazi     # 快速终端文件管理器（用 Rust 编写）
      dust     # 磁盘使用分析工具
      duf      # 磁盘空间查看工具
      tokei    # 代码统计工具
      hyperfine # 命令性能测试工具
      procs    # 增强版 ps 命令

      # Home Manager 命令行
      # 取自 flake input 而非 nixpkgs，保证与 nixosModules.home-manager 版本严格一致。
      # 本仓库把 HM 作为 NixOS 模块集成（home-manager.users.<name>），
      # flake 未导出 homeConfigurations，因此激活 / 回滚应使用
      #   sudo nixos-rebuild switch --flake .#<hostname>
      # 而不是 home-manager switch —— 后者会报 "no homeConfigurations" 之类错误。
      inputs.home-manager.packages.${pkgs.stdenv.hostPlatform.system}.home-manager
    ])
    # ===== 取色档（desktop.wallpaperColor.enable）=====
    # server 主机没有 desktop 子树（不 import modules/desktops/desktop.nix），
    # 用 attrByPath 取默认 false，避免抛 attribute 'desktop' missing
    ++ lib.optionals (lib.attrByPath [ "desktop" "wallpaperColor" "enable" ] false osConfig) (with pkgs; [
      imagemagick # 图像处理（通用命令行工具，取色链路仍按档位安装）
    ]);

  # FZF 配置
  programs.fzf = {
    enable = true;                 # 启用 FZF
    enableZshIntegration = true;   # 启用 Zsh 集成
  };

  # Zoxide 配置
  programs.zoxide = {
    enable = true;                 # 启用 Zoxide
    enableZshIntegration = true;   # 启用 Zsh 集成
  };

  # Yazi 配置（yazi 包本身也在开发档里，关闭时不生成配置）
  programs.yazi = lib.mkIf osConfig.devTools.enable {
    enable = true;
    enableZshIntegration = true;
    # Yazi 自身配置（写入 yazi.toml）
    # Home Manager yazi 模块没有顶级 shell 选项，
    # shell 配置必须放在 settings 下（对应 yazi.toml 的 [shell] 段）
    settings = {
      shell = {
        enableZoxideIntegration = true;  # 按 Ctrl+G 然后 z 使用 zoxide 跳转
      };
    };
  };
}
