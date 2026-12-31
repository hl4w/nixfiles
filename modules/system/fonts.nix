# 系统字体配置模块
# 统一管理系统级字体安装，独立于主题配色配置
# 适用于所有主机类型（桌面、笔记本、服务器）
# 针对 WPS Office CN 中国版做了专门适配（仅 cjk = true 时生效）
# fonts.minimal = true 时只装桌面最小集，供 VM / 精简演示主机使用
{ config, pkgs, lib, ... }:

let
  inherit (lib) mkOption types optionalString optionalAttrs;

  minimal = config.fonts.minimal;

  # 是否安装中日韩字体。两个触发条件：
  #   1) 目标系统语言是中文（nixfiles.locale = "zh_CN"）—— 界面/菜单/输入法候选窗都要 CJK 字形
  #   2) 显式启用了输入法 —— 「英文界面 + 中文输入」是常见组合，此时系统消息是英文，
  #      但候选窗仍需要 CJK 字体，缺了就是一片方块
  # 用 lib.attrByPath 而不是 `config.desktop.enableInputMethod or false`：
  # server 主机根本不 import modules/desktops/desktop.nix，没有 desktop 子树，
  # 后者会抛 attribute 'desktop' missing。
  cjk = config.nixfiles.locale == "zh_CN"
    || lib.attrByPath [ "desktop" "enableInputMethod" ] false config;

  # 最小集：中文显示 + Emoji + 终端图标
  # 英文最小集不含任何 Noto CJK 包，因此补 noto-fonts 提供拉丁正文字体
  # （fontconfig 的 sansSerif / serif 别名要指向实际安装了的字族）
  minimalPackages = with pkgs; [
    noto-fonts-color-emoji      # 彩色 Emoji
    nerd-fonts.jetbrains-mono   # 终端 / 状态栏图标
    inter                       # Inter（比例 UI 无衬线，anyrun style.css 的字体族第一顺位）
  ]
  ++ lib.optionals cjk [
    noto-fonts-cjk-sans         # 中日韩无衬线（含中文字形）
  ]
  ++ lib.optionals (!cjk) [
    noto-fonts                  # 拉丁正文（Noto Sans / Noto Serif）
  ];

  # 完整集：额外提供衬线、思源、文泉驿、多款编程字体
  # CJK 相关条目全部由 cjk 条件控制：英文主机装它们是纯体积浪费
  fullPackages = with pkgs; [
    noto-fonts                  # Noto 基础字体
    noto-fonts-color-emoji      # 彩色 Emoji（已替换 noto-fonts-emoji）
    cantarell-fonts             # Cantarell（GNOME 默认）
    inter                       # Inter（比例 UI 无衬线，GTK 界面首选）
    liberation_ttf              # Liberation（替代微软字体，26.05 改名 liberation_ttf）
    jetbrains-mono              # JetBrains Mono
    nerd-fonts.jetbrains-mono   # JetBrains Mono Nerd Font（终端/编辑器图标）
    fira-code                   # Fira Code（连字）
    source-code-pro             # Source Code Pro
    iosevka                     # Iosevka
    font-awesome                # Font Awesome 图标字体
  ]
  ++ lib.optionals cjk [
    noto-fonts-cjk-sans         # Noto CJK 无衬线（已替换 noto-fonts-cjk）
    noto-fonts-cjk-serif        # Noto CJK 衬线
    wqy_microhei                # 文泉驿微米黑
    wqy_zenhei                  # 文泉驿正黑
    source-han-sans             # 思源黑体
    source-han-serif            # 思源宋体
    source-han-mono             # 思源等宽
    ipaexfont                   # IPA（日文支持）
  ];
in

{
  options.fonts.minimal = mkOption {
    type = types.bool;
    default = false;
    description = ''
      只安装最小字体集（Emoji + Nerd Font，中文系统再加 Noto CJK 无衬线），
      用于 VM 与精简演示主机。是否含 CJK 由 nixfiles.locale 与
      desktop.enableInputMethod 共同决定，本开关只控制"最小 / 完整"。
    '';
  };

  config = {
    # 拼写检查器（系统级安装）
    # 用 nuspell 替代 hunspell，更快且兼容 Hunspell 词典格式
    # 其分词基于空格与字母边界，不支持中文；中文拼写检查需 LanguageTool 等工具
    environment.systemPackages = with pkgs; [
      nuspell
      hunspellDicts.en-us
      hunspellDicts.en-gb-ise
    ];

    fonts = {
      # 字体包必须放在 fonts.packages，而不是 environment.systemPackages
      packages = if minimal then minimalPackages else fullPackages;

      enableDefaultPackages = true;  # 启用默认字体配置

      fontconfig = {
        enable = true;

        # 字体别名：最小集没有 Noto Sans / Noto Serif，直接指向 CJK 字族
        defaultFonts = {
          sansSerif = if (minimal && cjk) then [ "Noto Sans CJK SC" ] else [ "Noto Sans" ];
          serif = if (minimal && cjk) then [ "Noto Sans CJK SC" ] else [ "Noto Serif" ];
          monospace = if minimal then [ "JetBrainsMono Nerd Font" ] else [ "JetBrains Mono" ];
          emoji = [ "Noto Color Emoji" ];
        };

        # WPS Office CN 字体别名映射（Windows 常见字体名 → 系统字体）
        # 这些别名全部指向 CJK 字族，最小集与非中文系统都不装它们，
        # 因此整段只在「完整集 + cjk」时生成，避免留下指向不存在字族的死别名
        localConf = optionalString (!minimal && cjk) ''
          <?xml version="1.0"?>
          <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
          <fontconfig>
            <!-- Windows 字体别名 -> 系统字体映射 -->
            <alias binding="strong">
              <family>SimSun</family>
              <prefer><family>Noto Serif CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>SimHei</family>
              <prefer><family>Noto Sans CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>Microsoft YaHei</family>
              <prefer><family>Noto Sans CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>Microsoft JhengHei</family>
              <prefer><family>Noto Sans CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>KaiTi</family>
              <prefer><family>Noto Serif CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>FangSong</family>
              <prefer><family>Noto Serif CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>STSong</family>
              <prefer><family>Noto Serif CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>STHeiti</family>
              <prefer><family>Noto Sans CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>STKaiti</family>
              <prefer><family>Noto Serif CJK SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>STFangsong</family>
              <prefer><family>Noto Serif CJK SC</family></prefer>
            </alias>

            <!-- 思源字体别名 -->
            <alias binding="strong">
              <family>Source Han Sans SC</family>
              <prefer><family>Source Han Sans SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>Source Han Serif SC</family>
              <prefer><family>Source Han Serif SC</family></prefer>
            </alias>
            <alias binding="strong">
              <family>Source Han Mono SC</family>
              <prefer><family>Source Han Mono SC</family></prefer>
            </alias>

            <!-- 文泉驿字体别名 -->
            <alias binding="strong">
              <family>WenQuanYi Micro Hei</family>
              <prefer><family>WenQuanYi Micro Hei</family></prefer>
            </alias>
            <alias binding="strong">
              <family>WenQuanYi Zen Hei</family>
              <prefer><family>WenQuanYi Zen Hei</family></prefer>
            </alias>
          </fontconfig>
        '';
      };
    };

    # 字体相关环境变量（WPS 优化）
    # XDG_DATA_DIRS 必须是列表：display-manager 模块也以列表定义，列表会自动合并，
    # 字符串形式会因重复定义而冲突
    # 中文系统才追加 CJK / 思源字体目录；英文系统只保留 /usr/share
    environment.sessionVariables = {
      FONTCONFIG_PATH = "/etc/fonts/conf.d";
      XDG_DATA_DIRS =
        if !cjk then [ "/usr/share" ]
        else if minimal then [ "${pkgs.noto-fonts-cjk-sans}/share" "/usr/share" ]
        else [
          "${pkgs.noto-fonts-cjk-sans}/share"
          "${pkgs.noto-fonts-cjk-serif}/share"
          "${pkgs.source-han-sans}/share"
          "/usr/share"
        ];
    } // optionalAttrs (!minimal && cjk) {
      WPS_FONT_ROOT = "${pkgs.wqy_zenhei}/share/fonts";
    };
  };
}
