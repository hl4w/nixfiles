# 系统级公共配置模块：汇总所有主机类型共享的基础系统配置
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

  options.nixfiles.cache.region = lib.mkOption {
    type = lib.types.enum [ "cn" "global" ];
    default = "cn";
    description = ''
      二进制缓存源分档。决定 nix.settings.substituters 用哪一份清单：

        "cn"     → lib/cache.nix 的 substitutersCN（中科大 + 清华 + 官方）
        "global" → lib/cache.nix 的 substitutersGlobal（只留官方）

      为什么需要分档：Nix 对每个缺失路径按 substituters 顺序查 narinfo，
      第一个返回的源就是 NAR 的来源。国内镜像在境外基本只能走跨境链路，
      排在前面意味着每个路径都要先付一次往返（不可达时还要先耗掉
      connect-timeout），所以海外主机应切到 "global"。

      判定依据通常是装机时的实测延迟，由 install.sh 的 --cache-region
      写入本项（安装脚本只在生成/重写主机配置时注入，不会改既有文件）。
      网络环境变化后手动改这一行即可。
    '';
  };

  options.nixfiles.locale = lib.mkOption {
    type = lib.types.enum [ "en_US" "zh_CN" ];
    default = "en_US";
    description = ''
      目标系统的界面语言。取值是 glibc locale 基名，模块内部拼成 "<locale>.UTF-8"。

      为什么用一个 option 而不是分别赋值 i18n.defaultLocale / fonts.* /
      desktop.enableInputMethod / SDDM 日期格式：这四件事必须同时一致，分开写
      就能表达出「中文 locale + 没有 CJK 字体 = 候选窗全是方块」「英文界面 +
      fcitx5 自启 = 白装一个守护进程」这类错配。单一开关让错配无法表达。

      默认值是 "en_US"：全新安装不选语言即为英文。**这是相对旧版本的行为翻转**
      ——旧版模块把 zh_CN 写死在 i18n.defaultLocale / environment.variables 里，
      因此不写本项的老主机会变成英文；要恢复中文，在主机配置里补一行：

        nixfiles.locale = "zh_CN";

      （仓库自带的 demo 主机刻意不写本项，因此是英文、无输入法、无 CJK 字体，
      用于把装机下载量压到最小。）

      由 install.sh / install_cn.sh 的 --locale 写入。注意：脚本自身的提示语言与
      本项无关——英文入口始终全英文、_cn 入口始终中文。
    '';
  };

  imports = [
    ./fonts.nix
  ];

  config = {
    environment.systemPackages =
      (with pkgs; [
        git
        wget
        curl
        tmux
        bash
        zsh
        tree
      ])
      # 开发工具：nil (Nix LSP) / nixpkgs-fmt / highlight
      ++ lib.optionals config.devTools.enable (with pkgs; [
        highlight
        nixpkgs-fmt
        nil
      ]);

    programs.bash.enable = true;
    programs.zsh.enable = true;
    programs.git.enable = true;

    # 使用 Lix 作为 Nix 实现（比原生 Nix 更快，兼容所有功能）
    nix = {
      package = pkgs.lix;
      settings = {
        # 二进制缓存源（从 flake 继承；fallback 仅在不经 flake 引用本模块时生效）。
        # 清单唯一事实来源: lib/cache.nix（与 scripts/lib/nix-cache{,_cn}.sh 同步）。
        #
        # 必须 mkForce：nixpkgs 的 nixos/modules/config/nix.nix 用
        #   substituters = mkAfter [ "https://cache.nixos.org/" ];
        # 参与合并 —— mkAfter 优先级仍是 100，而 listOf str 的合并是拼接，
        # 结果就是官方源出现两次（一次带尾斜杠）。mkForce（priority 50）压掉那条，
        # 我们的清单本身已含 cache.nixos.org，不会因此丢源。
        #
        # 三支的优先级有意如此：region = "global" 时不看 flake 传入的国内档清单
        # （海外主机用它每个路径都要先跨境往返一次）；其次用 specialArgs 下发的
        # nixSubstituters；最后才 fallback。
        #
        # 本项只能有这一个 mkForce 定义：主机侧再写
        # nix.settings.substituters = lib.mkForce [...] 会因 listOf 拼接而不报错地
        # 产生重复项。切档请用 nixfiles.cache.region，不要直接覆盖 substituters。
        substituters = lib.mkForce (
          if config.nixfiles.cache.region == "global" then
            (import ../../lib/cache.nix).substitutersGlobal
          else if nixSubstituters != null then nixSubstituters
          else (import ../../lib/cache.nix).substitutersCN
        );
        # 同理必须 mkForce：nixpkgs 在同一处普通定义了 cache.nixos.org-1，
        # 不压掉的后果是公钥重复（功能无害，但 /etc/nix/nix.conf 不干净）。
        trusted-public-keys = lib.mkForce (
          if nixTrustedPublicKeys != null then nixTrustedPublicKeys
          else (import ../../lib/cache.nix).trusted-public-keys
        );
        # 建连超时（秒）。Lix 默认 0 = 无限等待：国内镜像被墙/黑洞时，每个缺失路径
        # 的 narinfo 查询都会挂到内核 TCP 超时（分钟级），表现是"nix 卡住不动"。
        # 10s 让不可达的 substituter 立刻让位给后面的源。
        # install.sh 里的 --option connect-timeout 60 是给 flake 输入（github tarball）
        # 的客户端参数，与此处无关。
        connect-timeout = 10;
        auto-optimise-store = true;
        experimental-features = [ "nix-command" "flakes" ];
      };
      gc = {
        automatic = true;
        dates = "weekly";
        options = "--delete-older-than 7d";
      };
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

    nixpkgs.config.allowUnfree = true;

    environment.shellAliases = {
      ls = "eza --icons";
      ll = "eza --icons -la";
      grep = "grep --color=auto";
    };

    # 系统本地化配置
    #
    # 语言只有一个事实来源：nixfiles.locale。i18n 模块会据此写 /etc/locale.conf
    # 并把 LANG 注入 environment.sessionVariables；默认 locale 会自动进入
    # i18n.supportedLocales → glibcLocales.override，需要额外 locale 时（例如
    # 「英文界面 + 中文时间」用 extraLocaleSettings 指定 LC_TIME）nixpkgs 也会
    # 自动构建。所以不要手写 i18n.extraLocales，也不要在 environment.variables 里
    # 另写 LANG / LC_*：LC_ALL 会压倒一切 LC_* 分类，混排分类请用 extraLocaleSettings。
    #
    # 时区由 install.sh / install_cn.sh 的 --timezone 写入主机配置（默认取部署环境
    # 当前时区，Live ISO 通常是 UTC）。mkDefault 优先级低于主机里的普通定义，
    # 所以主机那一行直接生效，不需要 mkForce；没有主机行时显式回落到 UTC。
    time.timeZone = lib.mkDefault "UTC";
    i18n = {
      defaultLocale = "${config.nixfiles.locale}.UTF-8";
    };

    console = {
      # 控制台字体（拉丁字形）。中文选项不换它：vconsole 没有 fontconfig fallback，
      # 一个 PSF 必须自带全部字形，而 nixpkgs 没有开箱可用的中文 PSF
      # （pkgs.unifont 只装 share/fonts；pkgs.uni-vga 的 PSF 由拉丁/西里尔字形映射
      # bdf2psf 生成）。tty 下的中文显示因此不支持，中文场景请用图形会话。
      # 详见 docs/faq_cn.md 的「控制台（tty）为什么显示不了中文」。
      font = "Lat2-Terminus16";
      # 控制台 keymap 统一从 services.xserver.xkb 派生（唯一来源：
      # modules/desktops/desktop.nix）。ckbcomp 生成的 keymap 对多布局（如 "us,cn"）
      # 不一定被 loadkeys 接受；真要多布局 tty 时再改回显式 console.keyMap。
      useXkbConfig = true;
    };

    # systemd-boot 自动限制引导条目数量。
    # 不要用 tmpfiles 干预 /boot/loader/entries：age 字段默认为秒，每次开机都会删掉
    # 系统刚写入的所有引导条目，轻则菜单空、重则无法引导。
    boot.loader.systemd-boot.configurationLimit = 3;
  };
}
