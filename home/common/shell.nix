{ pkgs, lib, osConfig, config, ... }:

let
  # server 主机不 import modules/desktops/desktop.nix，osConfig 里没有 desktop 子树；
  # 下面三项统一用 attrByPath 取默认值（默认值与 modules/desktops/theme-options.nix 一致），
  # 直接写 osConfig.desktop.* 会抛 attribute 'desktop' missing。

  # pywal 取色链路开关（系统层 desktop.wallpaperColor.enable）
  # demo 主机设 false：不装 pywal，shell 不生成 wp-* alias、starship 配色回退静态值
  wpEnabled = lib.attrByPath [ "desktop" "wallpaperColor" "enable" ] false osConfig;

  # 是否有桌面层（与 home/common/foot.nix 同一个判据）：
  # server 主机不 import modules/desktops/desktop.nix，osConfig 里没有 desktop 子树，
  # 壁纸目录播种随之整块失效 —— server 上没有任何壁纸消费者。
  hasDesktop = osConfig ? desktop;

  # wp-* alias 共用的脚本（从仓库 scripts/ 读取，不走 pkgs.wallpaper-color）
  wpScript = pkgs.writeScript "wallpaper-color" (builtins.readFile ./../../scripts/wallpaper-color.sh);

  # starship 配色：pywal 开启时读 colors.sh 的 $colorN 环境变量（运行时由 pywal export）；
  # 关闭时回退静态 Catppuccin Mocha 色系（starship 直接写 #hex 生效）
  # accentHex / inactiveHex 来自系统层 theme-options（跨层同源）
  accent = lib.attrByPath [ "desktop" "accentHex" ] "#3584e4" osConfig;   # 默认 #3584e4（NixOS blue）
  inactive = lib.attrByPath [ "desktop" "inactiveHex" ] "#3d3d3d" osConfig;  # 默认 #3d3d3d
in

{
  # 复制项目壁纸目录到用户目录（~/.wallpapers → ~/Pictures/Wallpapers，
  # 与 Noctalia 的 wallpaper.directory / WALLPAPER_DIR / 取色脚本保持同一路径）。
  # 只有桌面主机才播种：没有 desktop 子树的主机（server）不 import 桌面模块，
  # 也就没有 SDDM / niri / Noctalia 任何一个消费者，装一份没人看的壁纸没有意义。
  home.file = lib.mkIf hasDesktop {
    "Pictures/Wallpapers".source = ./../../wallpapers;
    "Pictures/Wallpapers".recursive = true;
  };

  # Bash 配置
  programs.bash = {
    enable = true;
    initExtra = ''
      export PATH="$HOME/.local/bin:$PATH"
      export EDITOR="nvim"
      export VISUAL="nvim"

      # pywal 颜色初始化 - 从壁纸提取的配色
      # 关掉 wallpaperColor 时 pywal 不装、colors.sh 不存在 —— if 自然跳过
      if [ -f "$HOME/.cache/wal/colors.sh" ]; then
          source "$HOME/.cache/wal/colors.sh"
      fi
      ${lib.optionalString wpEnabled ''

      # 壁纸取色命令别名（受 wallpaperColor 开关 gating）
      alias wp-color='${wpScript}'
      alias wp-random='${wpScript} -d'
      alias wp-apply='${wpScript} -a'
      alias wp-list='${wpScript} -l'
      ''}
    '';
  };

  programs.zsh = {
    enable = true;
    oh-my-zsh = {
      enable = true;
      theme = "robbyrussell";
    };
    # 提示符由下面的 programs.starship 接管（enableZshIntegration），
    # Home Manager 的 zsh 模块没有 prompt 选项
    # Home Manager 26.05: zsh.initExtra 已废弃，改用 initContent
    initContent = ''
      export PATH="$HOME/.local/bin:$PATH"
      export EDITOR="nvim"
      export VISUAL="nvim"

      # pywal 颜色初始化 - 从壁纸提取的配色
      if [ -f "$HOME/.cache/wal/colors.sh" ]; then
          source "$HOME/.cache/wal/colors.sh"
      fi
      ${lib.optionalString wpEnabled ''

      # 壁纸取色命令别名（受 wallpaperColor 开关 gating）
      alias wp-color='${wpScript}'
      alias wp-random='${wpScript} -d'
      alias wp-apply='${wpScript} -a'
      alias wp-list='${wpScript} -l'
      ''}

      # 首次打开终端时展示系统信息（fastfetch）
      # 用 XDG_RUNTIME_DIR 下的标记文件判断：该目录按登录会话创建、
      # 注销时由 logind 清理，因此每次登录只有第一个终端窗口会显示，
      # 之后再开新窗口或嵌套子 shell 都不会重复打印。
      _ff_stamp="''${XDG_RUNTIME_DIR:-/tmp}/.fastfetch-shown-$(id -u)"
      if command -v fastfetch >/dev/null 2>&1 && [[ ! -e "$_ff_stamp" ]]; then
        fastfetch
        : > "$_ff_stamp"
      fi
      unset _ff_stamp
    '';
  };

  programs.starship = {
    enable = true;
    enableBashIntegration = true;
    enableZshIntegration = true;
    settings = {
      # pywal colors.sh export 16 个变量 $color1..$color16（取色板）。
      # 关掉 wallpaperColor 时 pywal 不跑、$color* 变量不存在 —— starship
      # 读不到会渲染空字符串。两档在求值期就分叉：
      #   开启 → `($color2)` 运行时读 pywal export 的环境变量
      #   关闭 → 直接写 #hex 静态颜色（Catppuccin Mocha + accentHex）
      # character 块：成功/失败符号颜色
      character = {
        success_symbol = if wpEnabled then "[➜]($color2)" else "[➜](${accent})";
        error_symbol   = if wpEnabled then "[✗]($color1)" else "[✗](#f38ba8)";
      };
      git_branch = {
        symbol = " ";
        style  = if wpEnabled then "bold $color4" else "bold ${accent}";
      };
      git_status = {
        staged  = if wpEnabled then "[✓]($color2)" else "[✓](#a6e3a1)";
        modified = if wpEnabled then "[✗]($color1)" else "[✗](#f38ba8)";
      };
      directory = {
        style = if wpEnabled then "bold $color6" else "bold #89b4fa";
      };
      package = {
        style = if wpEnabled then "bold $color5" else "bold #cba6f7";
      };
    };
  };

  home.shellAliases = {
    ls = "eza --icons";
    ll = "eza --icons -la";
    la = "eza --icons -a";
    grep = "grep --color=auto";
    vim = "nvim";
    vi = "nvim";
    cat = "bat";
    # 属性名含点号 / 省略号，不是合法的 Nix 标识符，必须写成字符串形式
    "cd.." = "cd ..";
    ".." = "cd ..";
    "..." = "cd ../..";
  };
}