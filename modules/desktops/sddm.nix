# SDDM 显示管理器配置模块
# Simple Desktop Display Manager - 现代化 Qt 显示管理器
# 仅支持 Wayland 显示服务器，使用 Xwayland 兼容 X 应用
#
# 本文件只负责 SDDM 配置。
# 未来如需添加其他显示管理器（LightDM、GDM 等），请另建独立模块：
# - lightdm.nix
# - gdm.nix
#
# 登录界面的主题/壁纸/字体在本模块内配置（unified-theme.nix 负责 Qt/GTK/环境变量）
{ pkgs, lib, config, ... }:

let
  cfg = config.desktop;
  sddmCfg = config.desktop.sddm;

  # 「第一个普通用户」推导家目录（builtins.attrNames 已排序，结果确定）。
  # 不写死用户名：install.sh 生成的主机用户名各不相同。
  normalUsers = lib.filter
    (u: (config.users.users.${u}.isNormalUser or false))
    (lib.attrNames config.users.users);
  desktopUser = if normalUsers == [ ] then "demo" else lib.head normalUsers;

  # 随机背景开启时，Background 固定指向 /run 里的符号链接（开机由 oneshot 原子替换）；
  # 关闭时保持原样 —— store 里的静态图片，行为与引入该功能前完全一致。
  rotateOn = sddmCfg.rotateBackground;
  backgroundValue =
    if rotateOn then "/run/sddm-wallpaper/current"
    else toString sddmCfg.background;

  # 登录表单底板色 = 跨层共享的主色（desktop.accentHex）。
  # 前缀 "80" 是 QML #AARRGGBB 的 alpha 通道；只在 formBackground = true 时写进
  # 主题配置，关闭底板时保持主题变体自带的配色，不做无意义的覆盖。
  formBackgroundColor = "#80" + lib.removePrefix "#" config.desktop.accentHex;

  # sddm-astronaut 主题包定制
  #
  # 只用包自身的 override（README 的 NixOS 用法），不复制 /nix/store 里的主题目录：
  #   - embeddedTheme → 改 metadata.desktop 里的 ConfigFile=Themes/<变体>.conf
  #   - themeConfig   → 生成 Themes/<变体>.conf.user（同目录的覆盖文件）
  # 两者都是「覆盖」语义：conf.user 只覆盖显式给出的键，其余键沿用变体自带的
  # astronaut.conf / black_hole.conf 等，不需要 sed 或 patch 原文件。
  #
  # SDDM 的 option 里没有 themeConfig（那是包参数，不是
  # services.displayManager.sddm 的 option）：26.05 的 sddm 模块只有
  # enable/package/theme/settings/extraPackages/enableHidpi/autoNumlock/
  # wayland.*/autoLogin.*。
  sddmTheme = pkgs.sddm-astronaut.override {
    embeddedTheme = sddmCfg.variant;
    themeConfig = {
      # 系统字体在 modules/system/fonts.nix 里装的是 Noto Sans；
      # 主题默认值 "Open Sans" 本仓库未安装，会静默回落到 fontconfig 默认字体
      Font = "Noto Sans";
      FontSize = toString sddmCfg.fontSize;

      # 日期/时间的本地化来源（见 Components/Clock.qml）：
      #   toLocaleDateString(Qt.locale(config.Locale), DateFormat)
      # Locale 非空时，Qt 直接用该 locale 的 CLDR 数据做格式化，不依赖进程 locale；
      # Locale 留空才会回落到 Qt 默认 locale（= greeter 进程的 LANG/LC_*，
      # 由 SDDM daemon 从 systemd 环境透传，最终取决于 i18n.defaultLocale）。
      # 因此这里仍显式写 Locale，只是取值改为跟随 nixfiles.locale，
      # 让登录页与系统语言一致，同时绕开系统 locale/LOCALE_ARCHIVE 的不确定性。
      Locale = sddmCfg.locale;
      # DateFormat 是 Qt 日期格式串（不是 Locale.ShortFormat/LongFormat 枚举；
      # 只有值等于 "short" 或留空时主题才会改用 ShortFormat/LongFormat）
      DateFormat = sddmCfg.dateFormat;

      # Background 是 QML Image.source 的绝对路径。两种模式：
      #   rotateBackground = false → store 里的静态图片（原行为，零变化）
      #   rotateBackground = true  → /run/sddm-wallpaper/current，开机 oneshot 替换的符号链接
      # 主题自身不支持目录/随机/轮播（QML 里就是一个 Image.source），
      # 所以「随机」只能靠换这个链接指向的文件，改不了 theme.conf.user（它在只读 store 里）。
      Background = backgroundValue;
      # 亮色壁纸（雪山长城）配白色文字，需要压暗才可读
      DimBackground = "0.5";

      # 表单区域是否「有底板」由两个独立开关决定（Main.qml）：
      #   formBackground 矩形：visible = HaveFormBackground，色值 FormBackgroundColor，
      #     QML 里硬编码 opacity = PartialBlur ? 0.3 : 1（想半透明底板就把色值写成
      #     #AARRGGBB，例如 "#8021222C"）
      #   blurMask + MultiEffect：visible = FullBlur || PartialBlur，在表单区域盖一层
      #     模糊 —— 默认 PartialBlur="true"，所以即使底板不可见，表单那块仍是一块
      #     磨砂面板，看起来就是「挡住了壁纸」
      # 两个都关掉才是真正的透明（直接露出壁纸）
      HaveFormBackground = lib.boolToString sddmCfg.formBackground;
      PartialBlur = lib.boolToString (sddmCfg.blur == "partial");
      FullBlur = lib.boolToString (sddmCfg.blur == "full");
    } // lib.optionalAttrs sddmCfg.formBackground {
      # 底板色跟随 desktop.accentHex（未开启底板时不写，避免覆盖变体配色）
      FormBackgroundColor = formBackgroundColor;
    };
  };
in
{
  # SDDM 登录界面的可调项（host configuration.nix 可覆盖）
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
      # 默认跟随跨层共享壁纸（desktop.wallpaperPath），主机可单独覆盖
      default = config.desktop.wallpaperPath;
      description = "登录界面背景壁纸（默认取 desktop.wallpaperPath；静态引用，不随运行时壁纸变化）";
    };

    # ==================== 开机随机背景 ====================
    # 家目录保持 0700：sddm 用户无法遍历 /home/<user>，所以 greeter 读的**不是**源目录，
    # 而是开机时由 root 服务同步出来的副本（rotateBackgroundDir，0755）。
    rotateBackground = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "每次开机从源目录随机选一张作为 SDDM 登录背景";
    };

    rotateBackgroundSourceDir = lib.mkOption {
      type = lib.types.str;
      # 必须是 str 而不是 path：这是运行时目录，求值期不存在，也不能被拷进 store
      # （否则用户新丢的图永远进不来）。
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
      # 默认跟随 nixfiles.locale（"en_US" / "zh_CN"）。不再钉死 zh_CN：
      # 英文目标系统如果这里仍是中文，开机第一屏就是"2026年12月28日 星期一"，
      # 与系统语言明显不一致。主机仍可单独覆盖（例如英文系统要中文日期）。
      default = config.nixfiles.locale;
      description = "登录界面日期/时间的 locale（主题 config 的 Locale，交给 Qt.locale() 解析）";
    };

    dateFormat = lib.mkOption {
      type = lib.types.str;
      # 默认跟随 nixfiles.locale：中文用"年月日 + 星期"，英文用 ISO 风格。
      # 这是 Qt 日期格式串，换 locale 时两者要一起看。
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

  # 顶层已经出现 options，因此所有配置项必须收进显式 config 属性，
  # 否则模块系统会报 "has an unsupported attribute 'environment'"
  config = {
    # 禁用完整的 X11 服务器（使用 Xwayland 兼容 X 应用）
    services.xserver.enable = false;

    # 启用显示管理器
    # NixOS 的选项路径是 services.displayManager（驼峰命名）；
    # display-manager 含连字符，不是合法的 Nix 标识符，会导致解析错误
    services.displayManager = {
      enable = true;
      # 默认会话根据窗口管理器选择动态设置
      defaultSession = lib.mkDefault (
        if cfg.windowManager == "hyprland" then "hyprland"
        else if cfg.windowManager == "niri" then "niri"
        else "hyprland"
      );
    };

    # SDDM 配置 - Simple Desktop Display Manager
    # SDDM 的选项路径是 services.displayManager.sddm；
    # services.sddm 在 NixOS 中不存在，会导致求值失败
    services.displayManager.sddm = {
      enable = true;                    # 启用 SDDM
      wayland.enable = true;            # 以 Wayland 方式运行 greeter
      package = pkgs.kdePackages.sddm;  # 使用 Qt6 版本的 SDDM（NixOS 26.05）

      # 用绝对路径指向定制后的主题，避免依赖 share/sddm/themes/ 下的同名目录
      theme = "${sddmTheme}/share/sddm/themes/sddm-astronaut-theme";

      # extraPackages 注入到 SDDM greeter 的 Qt/QML 运行时环境
      # 按 NixOS Wiki（SDDM Themes）：主题包除了 systemPackages 也要放进 extraPackages，
      # 否则 greeter 环境里找不到主题依赖的 QML 模块/资源
      extraPackages = with pkgs.kdePackages; [
        sddmTheme
        qtmultimedia      # QML QtMultimedia（sddm-astronaut 硬依赖）
        qtsvg              # SVG 图标/图片渲染
        qtvirtualkeyboard  # 虚拟键盘支持
      ];

      # 登录界面默认开启小键盘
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
    # 依赖顺序：wallpaper-sync → wallpaper-pick → display-manager
    #   sync：root 读 0700 家目录，把图片同步到 0755 的副本目录（greeter 可读）
    #   pick：从副本目录随机选一张，原子替换 /run/sddm-wallpaper/current
    # 只在 rotateBackground = true 时生成这两个 unit；关闭时行为与之前完全一致。
    systemd.services.sddm-wallpaper-sync = lib.mkIf rotateOn {
      description = "Synchronize user wallpapers to a greeter-readable directory";
      wantedBy = [ "display-manager.service" ];
      before = [ "sddm-wallpaper-pick.service" ];
      # 等 home-manager 激活创建 ~/Pictures/Wallpapers 后再同步（否则首次开机
      # 会看到源目录不存在）；该 unit 不存在时 systemd 只忽略这条顺序约束。
      after = [ "local-fs.target" "home-manager-${desktopUser}.service" ];
      path = [ pkgs.coreutils pkgs.findutils pkgs.rsync ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = pkgs.writeShellScript "sddm-wallpaper-sync" ''
          set -uo pipefail
          src=${lib.escapeShellArg sddmCfg.rotateBackgroundSourceDir}
          dst=${lib.escapeShellArg sddmCfg.rotateBackgroundDir}

          # 源不存在（含首次开机 HM 还没激活）：保留上一次的副本，正常退出（绝不阻断开机）
          if [ ! -d "$src" ]; then
            echo "源目录不存在，保留旧副本: $src"
            exit 0
          fi

          # staging + 原子替换：中途失败时旧副本仍完整可用，不会出现半套图片。
          # -L 解引用：源目录里的图片是 home.file 建出来的 store 符号链接，
          # 拷成真实文件后 greeter 不再依赖符号链接链，chmod 也才真正有意义。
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
          # 两步 mv 之间没有空窗；任何一步失败都回滚到旧副本（set 已放宽为 -uo，
          # 必须显式判错，否则 mv 失败会把 staging 挪进旧目录里形成嵌套）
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

          # -L：副本若仍是符号链接（旧版本遗留或用户手动放进来的链接）也能识别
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
          # 先建临时名再 mv -Tf，避免出现「链接短暂不存在」的空窗
          ln -sfn -- "$pick" /run/sddm-wallpaper/.current.tmp
          mv -Tf /run/sddm-wallpaper/.current.tmp /run/sddm-wallpaper/current
          echo "本次登录背景: $pick"
        '';
      };
    };

    # 同步目标目录由 tmpfiles 保证存在且为 0755：sync 提前退出（源为空 /
    # 首次开机 HM 还没激活）时也不会出现「目录不存在」，pick 与 greeter 始终有路径可读。
    systemd.tmpfiles.rules = lib.mkIf rotateOn [
      "d ${sddmCfg.rotateBackgroundDir} 0755 root root -"
    ];

    # 主题包 —— 保留在 systemPackages 里，让 /run/current-system/sw/share/sddm/themes/
    # 下也有同名目录，便于 sddm-greeter-qt6 --test-mode 直接预览
    environment.systemPackages = [
      sddmTheme
    ];
  };
}
