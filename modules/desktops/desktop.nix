# 桌面环境配置模块
# 支持动态选择窗口管理器和桌面 shell
{ pkgs, lib, config, options, ... }:

let
  cfg = config.desktop;
in

{
  options.desktop = {
    # 这两个 option 故意不设默认值：必须由主机配置显式声明。
    #   - install.sh 生成的主机配置总会写入（不依赖默认值）
    #   - 模板 templates/host-template 里也写死
    # 不给默认值是为了让「漏写」在 eval 期直接失败，而不是静默跑成某个组合
    # （例如以为自己是 hyprland，实际 NixOS 侧跑了 niri）。
    # 漏写时的报错见下方 assertions（用 options.*.isDefined 探测）。
    windowManager = lib.mkOption {
      type = lib.types.enum [ "hyprland" "niri" ];
      description = "窗口管理器，必填：\"niri\" 或 \"hyprland\"（无默认值）";
    };

    shell = lib.mkOption {
      type = lib.types.enum [ "dms" "noctalia" ];
      description = "桌面 shell，必填：\"noctalia\" 或 \"dms\"（无默认值）";
    };

    enableInputMethod = lib.mkOption {
      type = lib.types.bool;
      # 默认跟随目标系统语言：中文装 fcitx5（WowType 引擎见
      # modules/input-method/default.nix），英文整块跳过 —— 英文桌面机上
      # fcitx5 内核 + GTK/Qt IM 模块 + configtool 是纯体积浪费，还会被
      # niri / Hyprland 的 spawn-at-startup 拉起一个用不到的守护进程。
      # 显式覆盖仍有效：「英文界面 + 中文输入」是常见组合，此时写
      # enableInputMethod = true 即可；modules/system/fonts.nix 的 cjk 派生量
      # 会一并补上 CJK 字体，不会出现候选窗全是方块。
      default = config.nixfiles.locale == "zh_CN";
      description = "是否启用输入法（默认跟随 nixfiles.locale；可显式覆盖）";
    };

    polkitAgent = lib.mkOption {
      type = lib.types.enum [ "kde" "hyprland" ];
      default = "kde";
      description = "选择 polkit 代理：kde (polkit-kde-agent-1) 或 hyprland (hyprpolkitagent)";
    };

    lockCommand = lib.mkOption {
      type = lib.types.str;
      default =
        let
          # 两个 shell 都自带锁屏，命令名来自包内源码（不是约定俗成）：
          #   noctalia 4.7.6: Services/Control/IPCService.qml 里
          #     IpcHandler { target: "lockScreen"; function lock() }
          #   dms 1.4.6: quickshell/Modules/Lock/Lock.qml 里
          #     IpcHandler { target: "lock"; function lock() }
          commands = {
            noctalia = "noctalia-shell ipc call lockScreen lock";
            dms = "dms ipc call lock lock";
          };
        in
        commands.${config.desktop.shell} or (throw ''
          没有为 desktop.shell = "${config.desktop.shell}" 登记锁屏命令。
          请在 modules/desktops/desktop.nix 的 desktop.lockCommand 查表 commands 里补一条
          （IPC target/function 要从对应 shell 包的 QML 源码里核实，不能猜），
          否则 niri / Hyprland 的锁屏键与 anyrun 电源项都会指向不存在的命令。
        '');
      description = ''
        锁屏命令：由 niri.apps.lock / hyprland.apps.lock 的默认值与 anyrun 电源项
        （~/.local/share/applications/power-*.desktop）共用，
        保证锁屏快捷键与启动器里的「锁屏」项调用同一个 shell 自带锁屏，不需要额外装
        hyprlock / swaylock。新增 desktop.shell 档位时，这里的查表必须同步补命令，
        否则求值期直接 throw（而不是静默落到某一条默认命令）。
      '';
    };
  };

  # imports 必须与 config 无关：imports 在选项合并之前求值，
  # 引用 cfg 会导致 infinite recursion（正是 NixOS 报错提示的场景）。
  # 因此这里无条件导入所有桌面模块，把条件逻辑下放到各模块内部的 lib.mkIf。
  imports = [
    ./sddm.nix
    ./unified-theme.nix              # 系统级主题（Qt/SDDM/环境变量）
    ./hyprland.nix                   # 内部按 windowManager == "hyprland" 生效
    ./niri.nix                       # 内部按 windowManager == "niri" 生效
    ./shell-dms.nix                  # 内部按 shell == "dms" 生效
    ./shell-noctalia.nix             # 内部按 shell == "noctalia" 生效
    ../input-method/default.nix      # 内部按 enableInputMethod 生效
  ];

  config = {
    # ==================== 语义不变量（求值期断言） ====================
    # 只放「类型系统抓不到、但一旦违反必然导致静默故障」的规则：
    #   1. 取色链路关掉后仍引用 pywal 产物 → 命令找不到 / 提示符渲染成空
    #   2. TUI 编辑器没被终端包一层 → 从 GUI 会话 exec 不会出现在任何窗口里
    #
    # 断言随每次 nixos-rebuild 求值运行，零额外构建成本，报错定位到具体用户。
    #
    # 读取 Home Manager 配置的方式：NixOS 的 home-manager.users.<user> 就是 HM 的
    # config 树，与 lib/checks 用的是同一条读取路径。这里只读叶子 option，
    # 不读 osConfig 的 assertions，因此不会形成求值环。
    assertions =
      let
        # ==================== 必填项（无默认值） ====================
        # 只读 options.*.isDefined，绝不能读 config.*：option 未定义时读 config.*
        # 会先抛 "is used but not defined"，这些友好报错就永远显示不出来。
        # assertions 在 system.build.toplevel 最外层先求值，因此这条会优先于
        # 各模块 mkIf 里对同一 option 的读取。
        mandatoryAssertions = [
          {
            assertion = options.desktop.windowManager.isDefined;
            message = ''
              本主机没有设置 desktop.windowManager —— 该选项没有默认值，必须显式声明。
              请在 hosts/你的主机名/configuration.nix 里二选一：

                desktop.windowManager = "niri";       # Niri（仓库 demo 使用的组合）
                desktop.windowManager = "hyprland";   # Hyprland
            '';
          }
          {
            assertion = options.desktop.shell.isDefined;
            message = ''
              本主机没有设置 desktop.shell —— 该选项没有默认值，必须显式声明。
              请在 hosts/你的主机名/configuration.nix 里二选一：

                desktop.shell = "noctalia";   # Noctalia（仓库 demo 使用的组合）
                desktop.shell = "dms";        # DMS Shell
            '';
          }
        ];

        hmUsers = if config ? home-manager then config.home-manager.users else { };
        users = lib.attrNames hmUsers;

        hm = u: hmUsers.${u};
        # 用 attrByPath 而非 `?`：option 不存在或值为 null 都安全返回 null
        get = u: path: lib.attrByPath path null (hm u);
        str = v: if v == null then "" else toString v;

        wpEnabled = config.desktop.wallpaperColor.enable;

        # 取色链路关闭后，这两个位置不应再出现 pywal 的产物
        shellText = u:
          str (get u [ "programs" "bash" "initExtra" ])
          + str (get u [ "programs" "zsh" "initContent" ]);
        starshipJson = u: let v = get u [ "programs" "starship" "settings" ]; in
          if v == null then "" else builtins.toJSON v;

        pywalAssertions = u:
          lib.optional (!wpEnabled && lib.hasInfix "wp-color" (shellText u)) {
            assertion = false;
            message = ''
              ${u}: desktop.wallpaperColor.enable = false，但 Home Manager 的 shell
              初始化里仍有 wp-* 别名。这些别名依赖 pywal，开关关闭后必定 command not found。
              检查 home/common/shell.nix 里 lib.optionalString wpEnabled 的分支。
            '';
          }
          ++ lib.optional (!wpEnabled && lib.hasInfix "$color" (starshipJson u)) {
            assertion = false;
            message = ''
              ${u}: desktop.wallpaperColor.enable = false，但 starship 配色仍引用 pywal
              导出的 $colorN 环境变量。关闭取色链路后这些变量不存在，提示符会渲染成空。
              检查 home/common/shell.nix 里 starship 配置的 wpEnabled 分支。
            '';
          };

        # 终端类程序：GUI 会话里直接 exec 不会出现在任何窗口，必须由终端包一层
        terminals = [ "foot" "kitty" "alacritty" ];
        terminalWrapped = cmd:
          lib.any (t: cmd == t || lib.hasPrefix (t + " ") cmd) terminals;

        editorAssertions = u:
          lib.concatLists (map
            (wm:
              let editor = get u [ wm "apps" "editor" ]; in
              lib.optional (editor != null && !terminalWrapped editor) {
                assertion = false;
                message = ''
                  ${u}: ${wm}.apps.editor = "${editor}" 不是「终端 + 命令」形式。
                  编辑器是 TUI 程序，从 GUI 会话直接 exec 不会出现在任何窗口里。
                  请写成 "foot -e nvim" 这类形式，或设为 null 不生成该绑定。
                '';
              })
            # 只检查该用户实际 import 了的 WM 模块（option 不存在时跳过）
            (lib.filter (wm: builtins.hasAttr wm (hm u)) [ "niri" "hyprland" ]));
      in
      mandatoryAssertions
      ++ lib.concatMap pywalAssertions users
      ++ lib.concatMap editorAssertions users;

    # dconf：Home Manager 的 dconf.settings（例如 nemo 的鼠标侧键开关）需要
    # 系统层启用 dconf 服务，否则 GSettings 没有后端，那些配置不会落地。
    programs.dconf.enable = true;

    # ==================== 键盘布局（唯一来源） ====================
    # 桌面侧不再各自写键盘布局：
    #   - SDDM Wayland greeter / niri 读取 XKB_DEFAULT_*（由本模块的值导出）
    #   - 控制台 keymap 由 console.useXkbConfig 从同一组值派生
    #     （见 modules/system/default.nix）
    #   - Hyprland 不读环境变量，在 home/common/hyprland.nix 里引用
    #     osConfig.services.xserver.xkb，仍然只有这一处定义
    services.xserver.xkb = {
      layout = lib.mkDefault "us";
      variant = lib.mkDefault "";
      options = lib.mkDefault "grp:alt_shift_toggle";
    };

    # 显式导出给 Wayland 侧：libxkbcommon（niri 用它做默认键盘配置）在没有
    # input.keyboard.xkb 时读 XKB_DEFAULT_*。与上面的 xkb 同源，
    # 若 nixpkgs 已经导出相同键值，重复定义会因值相等直接合并。
    environment.sessionVariables = {
      XKB_DEFAULT_LAYOUT = config.services.xserver.xkb.layout;
      XKB_DEFAULT_VARIANT = config.services.xserver.xkb.variant;
      XKB_DEFAULT_OPTIONS = config.services.xserver.xkb.options;
    };

    # 系统级包配置
    environment.systemPackages =
      (with pkgs; [
        # Adwaita 主题（qt6Packages 集合中无 adwaita-qt，仅顶层同名包）
        adwaita-qt                    # Adwaita 主题（跟随 nixpkgs 默认 Qt 版本）
        adwaita-icon-theme            # Adwaita 图标主题（已从 gnome scope 搬到顶层）
        gnome-themes-extra            # GTK 主题支持（已从 gnome scope 搬到顶层）
      ])
      # polkit 代理：条件性包不能放在 systemPackages 列表里用 mkIf，改用 lib.optional
      ++ lib.optional (cfg.polkitAgent == "kde") pkgs.kdePackages.polkit-kde-agent-1
      ++ lib.optional (cfg.polkitAgent == "hyprland") pkgs.hyprpolkitagent;
  };
}
