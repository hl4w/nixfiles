# SDDM 显示管理器配置（Wayland greeter，X 应用走 Xwayland）
#
# 登录界面的主题/壁纸/字体在本模块内配置；unified-theme.nix 只管 Qt/GTK/环境变量。
# 其他显示管理器（LightDM、GDM 等）请另建独立模块。
{ pkgs, lib, config, ... }:

let
  cfg = config.desktop;
  sddmCfg = config.desktop.sddm;

  # 取第一个普通用户推导家目录（builtins.attrNames 已排序，结果确定）；
  # 用户名由 install.sh 生成，各不相同，不能写死。
  normalUsers = lib.filter
    (u: (config.users.users.${u}.isNormalUser or false))
    (lib.attrNames config.users.users);
  desktopUser = if normalUsers == [ ] then "demo" else lib.head normalUsers;

  # 随机背景开启时指向 /run 里的符号链接（开机由 oneshot 原子替换），
  # 否则用 store 里的静态图片。
  rotateOn = sddmCfg.rotateBackground;
  backgroundValue =
    if rotateOn then "/run/sddm-wallpaper/current"
    else toString sddmCfg.background;

  # 登录表单底板色 = 跨层共享主色 desktop.accentHex，
  # 前缀 "80" 是 QML #AARRGGBB 的 alpha 通道。
  formBackgroundColor = "#80" + lib.removePrefix "#" config.desktop.accentHex;

  # sddm-astronaut 主题包定制：只用包自身的 override，不复制 /nix/store 里的主题目录。
  #   embeddedTheme → 改 metadata.desktop 里的 ConfigFile=Themes/<变体>.conf
  #   themeConfig   → 生成 Themes/<变体>.conf.user（同目录覆盖文件，只覆盖显式给出的键）
  # SDDM 的 option 里没有 themeConfig（那是包参数）：26.05 的 sddm 模块只有
  # enable/package/theme/settings/extraPackages/enableHidpi/autoNumlock/wayland.*/autoLogin.*。
  sddmTheme = pkgs.sddm-astronaut.override {
    embeddedTheme = sddmCfg.variant;
    themeConfig = {
      # 主题默认的 "Open Sans" 本仓库未安装会静默回落，这里跟随 fonts.nix 装的 Noto Sans
      Font = "Noto Sans";
      FontSize = toString sddmCfg.fontSize;

      # 日期/时间本地化（见 Components/Clock.qml）：
      #   toLocaleDateString(Qt.locale(config.Locale), DateFormat)
      # Locale 非空时 Qt 直接用该 locale 的 CLDR 数据格式化，不依赖 greeter 进程的
      # LANG/LC_*；留空才回落到 Qt 默认 locale（= i18n.defaultLocale + LOCALE_ARCHIVE）。
      # 因此显式写 Locale，取值跟随 nixfiles.locale，让登录页与系统语言一致。
      Locale = sddmCfg.locale;
      # DateFormat 是 Qt 日期格式串，不是 ShortFormat/LongFormat 枚举；
      # 只有值等于 "short" 或留空时主题才会改用 ShortFormat/LongFormat
      DateFormat = sddmCfg.dateFormat;

      # Background 是 QML Image.source 的绝对路径。主题不支持目录/随机/轮播，
      # 所以「随机」只能靠换 /run 里那个符号链接指向的文件
      # （theme.conf.user 在只读 store 里，改不了）。
      Background = backgroundValue;
      # 亮色壁纸（雪山长城）配白色文字，需要压暗才可读
      DimBackground = "0.5";

      # 表单区域「有底板」与「模糊」是两个独立开关（Main.qml）：
      #   HaveFormBackground 控制底板矩形，QML 里硬编码 opacity = PartialBlur ? 0.3 : 1
      #     （想半透明底板就把色值写成 #AARRGGBB）
      #   blurMask + MultiEffect 在表单区域盖一层模糊，默认 PartialBlur="true"，
      #     所以即使底板不可见，表单那块仍是一块磨砂面板
      # 两个都关掉才是真正的透明（直接露出壁纸）
      HaveFormBackground = lib.boolToString sddmCfg.formBackground;
      PartialBlur = lib.boolToString (sddmCfg.blur == "partial");
      FullBlur = lib.boolToString (sddmCfg.blur == "full");
    } // lib.optionalAttrs sddmCfg.formBackground {
      # 未开启底板时不写，避免覆盖变体自带的配色
      FormBackgroundColor = formBackgroundColor;
    };
  };
in
{
  # 登录界面可调项（host configuration.nix 可覆盖）
  options.desktop.sddm = {
    variant = lib.mkOption {
      type = lib.types.enum [
        "astronaut"
        "black_hole"
        "cyberpunk"
        "hyprland_kath"
        "jake_the_dog"
        "japanese_aesthetic"
        "pixel_sakura"
        "pixel_sakura_static"
        "post-apocalyptic_hacker"
        "purple_leaves"
      ];
      default = "astronaut";
      description = "sddm-astronaut 主题变体（对应主题包 Themes/<variant>.conf）";
    };

    background = lib.mkOption {
      type = lib.types.path;
      default = config.desktop.wallpaperPath;
      description = "登录界面背景壁纸（默认取 desktop.wallpaperPath；静态引用，不随运行时壁纸变化）";
    };

    # ==================== 开机随机背景 ====================
    # 家目录保持 0700，sddm 用户无法遍历 /home/<user>，所以 greeter 读的不是源目录，
    # 而是开机时由 root 服务同步出来的副本（rotateBackgroundDir，0755）。
    rotateBackground = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "每次开机从源目录随机选一张作为 SDDM 登录背景";
    };

    rotateBackgroundSourceDir = lib.mkOption {
      type = lib.types.str;
      # 必须是 str 不是 path：这是运行时目录，求值期不存在，拷进 store 后
      # 用户新丢的图就永远进不来了。
      default = "/home/${desktopUser}/Pictures/Wallpapers";
      description = "随机背景的候选来源目录（用户可随时往里丢图，无需 rebuild）";
    };

    rotateBackgroundDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/sddm-wallpapers";
      description = "同步目标目录：root 服务每次开机把源目录的图片同步到这里（0755，greeter 可读）";
    };

    fontSize = lib.mkOption {
      type = lib.types.int;
      default = 14;
      description = "登录界面字号（pt）";
    };

    locale = lib.mkOption {
      type = lib.types.str;
      # 跟随 nixfiles.locale（"en_US" / "zh_CN"）：钉死 zh_CN 会让英文机器的开机
      # 第一屏显示「2026年12月28日 星期一」，与系统语言明显不一致。
      # 主机仍可单独覆盖（例如英文系统要中文日期）。
      default = config.nixfiles.locale;
      description = "登录界面日期/时间的 locale（主题 config 的 Locale，交给 Qt.locale() 解析）";
    };

    dateFormat = lib.mkOption {
      type = lib.types.str;
      # 中文用「年月日 + 星期」，英文用 ISO 风格；这是 Qt 日期格式串，换 locale 时两者要一起看
      default =
        if config.nixfiles.locale == "zh_CN"
        then "yyyy年M月d日 dddd"
        else "yyyy-MM-dd dddd";
      description = "登录界面日期格式（Qt 日期格式串；默认随 nixfiles.locale 取值，可覆盖）";
    };

    blur = lib.mkOption {
      type = lib.types.enum [ "none" "partial" "full" ];
      default = "none";
      description = ''
        表单区域模糊：none（不模糊，直接露出壁纸）/ partial（只模糊表单区域）/ full（全屏模糊）
      '';
    };

    formBackground = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        是否显示表单底板色块（主题 config 的 HaveFormBackground）；
        开启后底色取主题 FormBackgroundColor，需要半透明可把该色值写成 #AARRGGBB
      '';
    };
  };

  # 出现 options 后，所有配置项必须收进显式 config 属性，
  # 否则模块系统会报 "has an unsupported attribute 'environment'"
  config = {
    # 完整 X11 服务器关闭，X 应用走 Xwayland
    services.xserver.enable = false;

    # 选项路径是 services.displayManager（驼峰）；display-manager 含连字符，
    # 不是合法的 Nix 标识符，会导致解析错误
    services.displayManager = {
      enable = true;
      defaultSession = lib.mkDefault (
        if cfg.windowManager == "hyprland" then "hyprland"
        else if cfg.windowManager == "niri" then "niri"
        else "hyprland"
      );
    };

    # 选项路径是 services.displayManager.sddm（services.sddm 不存在，会求值失败）
    services.displayManager.sddm = {
      enable = true;
      wayland.enable = true;
      package = pkgs.kdePackages.sddm;  # Qt6 版

      # 用绝对路径指向定制后的主题，避免依赖 share/sddm/themes/ 下的同名目录
      theme = "${sddmTheme}/share/sddm/themes/sddm-astronaut-theme";

      # 主题包除了 systemPackages 也要进 extraPackages，
      # 否则 greeter 环境里找不到主题依赖的 QML 模块/资源
      extraPackages = with pkgs.kdePackages; [
        sddmTheme
        qtmultimedia      # QML QtMultimedia（sddm-astronaut 硬依赖）
        qtsvg
        qtvirtualkeyboard
      ];

      autoNumlock = true;

      # [Theme] 段（与模块默认值 recursiveUpdate 合并，不会覆盖 Current/ThemeDir）
      settings.Theme = {
        # HiDPI 屏幕上光标过小的常见修法
        CursorTheme = "Adwaita";
        CursorSize = 32;
        # 头像扫描会遍历家目录（慢，且 NFS/大目录更明显）；主题本身也不显示头像
        EnableAvatars = false;
      };
    };

    # ==================== 开机随机登录背景（两个 oneshot） ====================
    # 顺序 wallpaper-sync → wallpaper-pick → display-manager：
    #   sync 以 root 读 0700 家目录，同步到 0755 的副本目录；pick 随机选一张，
    #   原子替换 /run/sddm-wallpaper/current。只在 rotateBackground 时生成。
    systemd.services.sddm-wallpaper-sync = lib.mkIf rotateOn {
      description = "Synchronize user wallpapers to a greeter-readable directory";
      wantedBy = [ "display-manager.service" ];
      before = [ "sddm-wallpaper-pick.service" ];
      # 等 HM 激活创建 ~/Pictures/Wallpapers 后再同步（否则首次开机会看到源目录
      # 不存在）；该 unit 不存在时 systemd 只忽略这条顺序约束。
      after = [ "local-fs.target" "home-manager-${desktopUser}.service" ];
      path = [ pkgs.coreutils pkgs.findutils pkgs.rsync ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "sddm-wallpaper-sync" ''
          set -uo pipefail
          src=${lib.escapeShellArg sddmCfg.rotateBackgroundSourceDir}
          dst=${lib.escapeShellArg sddmCfg.rotateBackgroundDir}

          # 源不存在（含首次开机 HM 未激活）：保留旧副本，正常退出，绝不阻断开机
          if [ ! -d "$src" ]; then
            echo "源目录不存在，保留旧副本: $src"
            exit 0
          fi

          # staging + 原子替换：中途失败时旧副本仍完整可用，不会出现半套图片。
          # -L 解引用 home.file 建出来的 store 符号链接，拷成真实文件后 chmod 才有意义。
          # --exclude='*/' 不递归子目录，与 pick 端的 -maxdepth 1 保持一致。
          rm -rf "$dst.new"
          mkdir -p "$dst.new"
          if ! rsync -aL --delete --exclude='*/' \
              --include='*.jpg' --include='*.jpeg' --include='*.png' --include='*.webp' \
              --exclude='*' \
              "$src/" "$dst.new/"; then
            rm -rf "$dst.new"
            echo "同步失败，保留旧副本: $dst"
            exit 0
          fi

          # 判定必须放在拷贝之后：源侧条目是符号链接，-type f 在源目录上恒为 0。
          count=$(find "$dst.new" -maxdepth 1 -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | wc -l)
          count=''${count:-0}
          if [ "$count" -eq 0 ]; then
            rm -rf "$dst.new"
            echo "源目录没有图片，保留旧副本: $src"
            exit 0
          fi

          chmod 0755 "$dst.new"
          chmod -R a+rX "$dst.new"
          rm -rf "$dst.old"
          # 两步 mv 之间没有空窗；set 已放宽为 -uo，必须显式判错 ——
          # 否则 mv 失败会把 staging 挪进旧目录里形成嵌套
          if [ -d "$dst" ] && ! mv "$dst" "$dst.old"; then
            rm -rf "$dst.new"
            echo "无法移走旧副本，保留原样: $dst"
            exit 0
          fi
          if ! mv "$dst.new" "$dst"; then
            rm -rf "$dst"
            if [ -d "$dst.old" ]; then mv "$dst.old" "$dst"; fi
            echo "替换失败，已回滚旧副本: $dst"
            exit 0
          fi
          rm -rf "$dst.old"
          echo "已同步 $count 张图片到 $dst"
        '';
      };
    };

    systemd.services.sddm-wallpaper-pick = lib.mkIf rotateOn {
      description = "Pick a random wallpaper for the SDDM greeter";
      wantedBy = [ "display-manager.service" ];
      after = [ "sddm-wallpaper-sync.service" ];
      requires = [ "sddm-wallpaper-sync.service" ];
      before = [ "display-manager.service" ];
      path = [ pkgs.coreutils pkgs.findutils ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        RuntimeDirectory = "sddm-wallpaper";
        RuntimeDirectoryMode = "0755";
        ExecStart = pkgs.writeShellScript "sddm-wallpaper-pick" ''
          set -euo pipefail
          dir=${lib.escapeShellArg sddmCfg.rotateBackgroundDir}
          fallback=${toString sddmCfg.background}

          # -L：副本若仍是符号链接（遗留或用户手动放进来）也能识别
          mapfile -t files < <(find -L "$dir" -maxdepth 1 -type f \
            \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) | sort)
          if [ "''${#files[@]}" -eq 0 ]; then
            # 没有可用副本：回落到静态壁纸，避免 Background 指向不存在的路径
            # （首次开机源目录为空时，登录界面至少还有主题默认背景那张图）
            ln -sfn -- "$fallback" /run/sddm-wallpaper/.current.tmp
            mv -Tf /run/sddm-wallpaper/.current.tmp /run/sddm-wallpaper/current
            echo "没有可用图片，回落到静态壁纸: $fallback"
            exit 0
          fi
          pick="''${files[RANDOM % ''${#files[@]}]}"
          # 先建临时名再 mv -Tf，避免「链接短暂不存在」的空窗
          ln -sfn -- "$pick" /run/sddm-wallpaper/.current.tmp
          mv -Tf /run/sddm-wallpaper/.current.tmp /run/sddm-wallpaper/current
          echo "本次登录背景: $pick"
        '';
      };
    };

    # tmpfiles 保证目标目录存在且为 0755：sync 提前退出时也不会出现「目录不存在」，
    # pick 与 greeter 始终有路径可读。
    systemd.tmpfiles.rules = lib.mkIf rotateOn [
      "d ${sddmCfg.rotateBackgroundDir} 0755 root root -"
    ];

    # 保留在 systemPackages 里，让 /run/current-system/sw/share/sddm/themes/ 下也有
    # 同名目录，便于 sddm-greeter-qt6 --test-mode 直接预览
    environment.systemPackages = [
      sddmTheme
    ];
  };
}
