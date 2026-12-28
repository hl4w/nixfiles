# 系统级公共配置模块
# 汇总所有主机类型共享的基础系统配置
#
# 本文件同时声明 options 和 config，因此所有配置项必须收进显式 config 属性；
# imports 仍放在顶层（imports 不能出现在 config 里）。
{ pkgs, lib, config, nixSubstituters ? null, nixTrustedPublicKeys ? null, ... }:

{
  options.devTools.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      是否安装开发工具链（nil / nixpkgs-fmt / highlight）。
      体验型主机（demo）设为 false：这些包只在写 Nix 代码或看源码时有用，
      关掉能显著缩小闭包。系统级的 zsh/git/curl 等基础工具不受影响。
    '';
  };

  # 导入子模块
  imports = [
    ./fonts.nix  # 字体配置模块
  ];

  config = {
    # 系统级安装的工具 - 所有用户均可使用
    environment.systemPackages =
      (with pkgs; [
        git          # 版本控制工具
        wget         # 命令行下载工具
        curl         # 命令行下载工具
        tmux         # 终端复用工具
        bash         # Bash shell
        zsh          # Z shell
        tree         # 目录树显示
      ])
      # 开发工具：nil (Nix LSP) / nixpkgs-fmt / highlight（代码高亮）
      ++ lib.optionals config.devTools.enable (with pkgs; [
        highlight
        nixpkgs-fmt
        nil
      ]);

    # 启用系统级程序配置
    programs.bash.enable = true;   # 启用 Bash 配置支持
    programs.zsh.enable = true;    # 启用 Zsh 配置支持
    programs.git.enable = true;    # 启用 Git 配置支持

    # Nix 配置
    # 使用 Lix 作为 Nix 实现（比原生 Nix 更快，兼容所有功能）
    nix = {
      package = pkgs.lix;
      settings = {
        # 二进制缓存源（从 flake 继承；这里的 fallback 仅在不经 flake 引用本模块时生效）
        # 清单唯一事实来源: lib/cache.nix（与 scripts/lib/nix-cache.sh 同步）
        #
        # 必须 mkForce：nixpkgs 的 nixos/modules/config/nix.nix 用
        #   substituters = mkAfter [ "https://cache.nixos.org/" ];
        # 参与合并 —— mkAfter 不是 mkDefault，优先级仍是 100，而
        # listOf str 的合并是拼接，结果就是官方源出现两次（一次带尾斜杠）。
        # mkForce（priority 50）压掉 nixpkgs 那条定义，最终值完全由下面决定；
        # 我们的清单本身已含 cache.nixos.org，不会因此丢源。
        substituters = lib.mkForce (
          if nixSubstituters != null then nixSubstituters
          else (import ../../lib/cache.nix).substituters
        );
        # 信任的公钥（从 flake 继承；fallback 同上）
        # 同理必须 mkForce：nixpkgs 在同一处普通定义了 cache.nixos.org-1，
        # 不压掉的后果是公钥重复（功能无害，但 /etc/nix/nix.conf 不干净）。
        trusted-public-keys = lib.mkForce (
          if nixTrustedPublicKeys != null then nixTrustedPublicKeys
          else (import ../../lib/cache.nix).trusted-public-keys
        );
        # 建连超时（秒）。Lix 的默认值是 0 = 无限等待：国内镜像被墙/黑洞时，
        # 每个缺失路径的 narinfo 查询都会挂到内核 TCP 超时（分钟级），
        # 表现就是"nix 卡住不动"而不是"快速失败换下一个源"。
        # 10s 让不可达的 substituter 立刻让位给后面的源。
        # 注意 install.sh 里另传了一份 --option connect-timeout 60，那是给
        # flake 输入（github tarball）的客户端参数，与此处的镜像查询无关。
        connect-timeout = 10;
        auto-optimise-store = true;          # 自动优化 Nix store
        experimental-features = [ "nix-command" "flakes" ];  # 启用 Nix 命令和 Flakes
      };
      gc = {
        # 自动垃圾回收配置
        automatic = true;                      # 启用自动垃圾回收
        dates = "weekly";                      # 每周执行一次
        options = "--delete-older-than 7d";    # 删除 7 天前的旧版本
      };
      # 保留最近 3 个系统版本（并开启 keep-derivations / keep-outputs）
      extraOptions = ''
        keep-derivations = true
        keep-outputs = true
      '';
    };
    # 使用 overlay 确保依赖 Nix 的工具也使用 Lix
    nixpkgs.overlays = [
      (final: prev: {
        nixpkgs-review = prev.lixPackages.nixpkgs-review;
        nix-eval-jobs = prev.lixPackages.nix-eval-jobs;
      })
    ];

    # 允许 unfree 包（steam、discord 等非自由软件）
    nixpkgs.config.allowUnfree = true;

    # 系统环境变量和别名
    environment.shellAliases = {
      ls = "eza --icons";       # 使用 eza 替代 ls
      ll = "eza --icons -la";   # 详细列表显示
      grep = "grep --color=auto";  # 彩色 grep 输出
    };

    # 系统本地化配置 - 完整中文支持
    time.timeZone = "Asia/Shanghai";    # 时区：上海
    i18n = {
      defaultLocale = "zh_CN.UTF-8";    # 默认语言：中文
      # NixOS 24.11+ 已移除 i18n.locales，改用 extraLocales
      # 每个条目必须是 "locale/charmap" 格式（如 "en_US.UTF-8/UTF-8"）；
      # 裸写 "en_US.UTF-8" 会导致 glibc-locales 构建失败：
      #   "Error: unsupported locales detected: en_US.UTF-8 ..."
      extraLocales = [                  # 额外构建的语言环境
        "zh_CN.UTF-8/UTF-8"
        "en_US.UTF-8/UTF-8"
      ];
    };

    # 控制台字体和键盘
    console = {
      font = "Lat2-Terminus16";         # 控制台字体（英文）
      # 控制台键盘布局不再单独定义，统一从 services.xserver.xkb 派生
      # （唯一来源：modules/desktops/desktop.nix）。
      # ckbcomp 生成的 keymap 对多布局（如 "us,cn"）不一定被 loadkeys 接受；
      # 真要多布局 tty 时再改回显式 console.keyMap。
      useXkbConfig = true;
    };

    # 系统环境变量
    environment.variables = {
      LANG = "zh_CN.UTF-8";             # 语言环境变量
      LC_ALL = "zh_CN.UTF-8";           # 所有本地化设置
      LC_TIME = "zh_CN.UTF-8";          # 时间格式
      LC_MESSAGES = "zh_CN.UTF-8";      # 消息语言
    };

    # systemd-boot 自动限制配置数量
    # 保留最近 3 个系统版本的引导条目，由 systemd-boot 自身管理
    # 不要用 tmpfiles 干预 /boot/loader/entries：age 字段默认为秒，
    # 每次开机都会删掉系统刚写入的所有引导条目，轻则菜单空、重则无法引导
    boot.loader.systemd-boot.configurationLimit = 3;
  };
}
