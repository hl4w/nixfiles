# Hyprland 窗口管理器 - Home Manager 配置
#
# 使用 Home Manager 的 wayland.windowManager.hyprland 模块
# 托管 Hyprland 的用户级配置（settings / 窗口规则 / 按键绑定）
#
# Hyprland 0.55 起官方配置格式为 Lua（$XDG_CONFIG_HOME/hypr/hyprland.lua）：
# 该文件存在时会忽略同目录的 hyprland.conf，hyprlang 只保留 1-2 个 release 的
# 兼容期。
# Home Manager release-26.05 的 hyprland 模块原生支持 configType = "lua"：
#   - 生成 $XDG_CONFIG_HOME/hypr/hyprland.lua
#   - 生成 $XDG_CONFIG_HOME/hypr/.luarc.json（指向包的 Lua stubs，便于编辑器补全）
#
# settings 在 lua 模式下的映射规则（官方文档）：
#   每个 attribute  → 一次 hl.<name>(...) 调用
#   list 值         → 每个元素一次调用
#   _args 列表      → 多参数调用
#   _var            → 生成 Lua 局部变量，而非函数调用
#   mkLuaInline     → 原样输出 Lua 表达式
#
# 系统级配置（安装包、桌面会话）在 modules/desktops/hyprland.nix，
# 通过 programs.hyprland.enable = true 管理。
{ pkgs, lib, osConfig, config, ... }:

let
  inherit (lib.generators) mkLuaInline;

  # 原样输出 Lua 表达式（不做字符串转义）
  lua = mkLuaInline;

  # 构造一条 hl.bind() 调用：
  #   key      —— Hyprland 0.55 键位语法，修饰键之间用 " + " 连接
  #   dispatch —— Lua dispatcher 表达式字符串
  #   extra    —— 可选的第三参数（如 { mouse = true; }），null 表示省略
  kb = key: dispatch: extra: {
    _args = [ key (lua dispatch) ] ++ lib.optional (extra != null) extra;
  };

  # 工作区编号（1-5），用于批量生成切换 / 移动绑定
  workspaceIds = [ 1 2 3 4 5 ];

  hyprCfg = config.hyprland;

  # 启动器命令：后端由 hyprland.apps.launcherBackend 决定，默认 anyrun
  # （与 niri.apps.launcher 的默认值保持一致）。Lua 字符串用双引号定界，
  # rofi 回退态的中文参数用单引号包裹，两者不冲突。
  launcherCmd =
    if hyprCfg.apps.launcherBackend == "anyrun" then
      "anyrun"
    else
      "rofi -show drun -replace -i -p '搜索' -mesg 'Enter 启动 · Esc 取消'";

  # 输入法自启参数：与 NixOS 层 i18n.inputMethod 同源，逻辑同 home/common/niri.nix。
  # Hyprland 不跑 XDG autostart，缺了这一条 fcitx5 不会启动（Wayland 原生应用里
  # Ctrl+Space 无效）。
  imeArgs =
    if osConfig.i18n.inputMethod.enable && osConfig.i18n.inputMethod.type == "fcitx5" then
      [ "fcitx5" "-d" ]
    else
      null;

  # polkit 认证代理路径（对应的包由 modules/desktops/desktop.nix 按 desktop.polkitAgent 安装）
  defaultPolkitAgent =
    if osConfig.desktop.polkitAgent == "kde" then
      "${pkgs.kdePackages.polkit-kde-agent-1}/libexec/polkit-kde-authentication-agent-1"
    else
      "${pkgs.hyprpolkitagent}/libexec/hyprpolkitagent";

  # 会话启动项（对应 niri 生成器里的 spawn-at-startup）：polkit 代理 + 输入法
  # + anyrun 守护进程（仅当启动器后端是 anyrun：不跑 daemon 会退化为
  # standalone 模式，剪贴板不可用且启动更慢）
  startupCmds =
    lib.optional (hyprCfg.polkitAgent != null) hyprCfg.polkitAgent
    ++ lib.optional (imeArgs != null) (lib.concatStringsSep " " imeArgs)
    ++ lib.optional (hyprCfg.apps.launcherBackend == "anyrun") "anyrun daemon";

  # 启动回调体：Lua 模式下 settings 的每个键都会生成一次 hl.<name>(...) 调用，
  # 带 _args 的值生成多参数调用 —— 于是 settings.on 会渲染成
  #   hl.on("hyprland.start", function() hl.exec_cmd("...") ... end)
  autostartLua = lua ''
    function()
    ${lib.concatMapStringsSep "\n" (cmd: ''  hl.exec_cmd("${cmd}")'') startupCmds}
    end
  '';

  # 应用类绑定：命令为 null 时生成阶段直接跳过（与 niri.apps 同构）
  appBinds =
    lib.optional (hyprCfg.apps.browser != null) (
      kb "SUPER + B" "hl.dsp.exec_cmd(\"${hyprCfg.apps.browser}\")" null
    )
    ++ lib.optional (hyprCfg.apps.editor != null) (
      kb "SUPER + C" "hl.dsp.exec_cmd(\"${hyprCfg.apps.editor}\")" null
    )
    ++ lib.optional (hyprCfg.apps.lock != null) (
      kb "SUPER + ESCAPE" "hl.dsp.exec_cmd(\"${hyprCfg.apps.lock}\")" null
    );
in
{
  options.hyprland = {
    apps = {
      launcherBackend = lib.mkOption {
        type = lib.types.enum [ "rofi" "anyrun" ];
        default = "anyrun";
        description = ''
          启动器后端（SUPER+SPACE）："anyrun"（默认，条目带一行说明）或 "rofi"。
          anyrun 的包与配置在 home/common/anyrun.nix；rofi 包由
          home/common/apps.nix 安装，回退时用上游默认主题（仓库不再维护 rasi 主题）。
        '';
      };
      browser = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "firefox";
        description = "浏览器命令（SUPER+B）；null = 不生成该绑定";
      };
      editor = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          编辑器命令（SUPER+C）。默认不绑定：编辑器是终端程序，需要主机显式写
          "foot -e nvim" 之类的「终端 + 命令」形式；null = 不生成该绑定
        '';
      };
      lock = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = osConfig.desktop.lockCommand;
        description = ''
          锁屏命令（SUPER+ESCAPE）。默认取系统选项 desktop.lockCommand
          （按 desktop.shell 派生：noctalia → `noctalia-shell ipc call lockScreen lock`，
          dms → `dms ipc call lock lock`）；null = 不生成该绑定
        '';
      };
    };

    polkitAgent = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = defaultPolkitAgent;
      description = "polkit 认证代理的可执行路径（会话启动时 exec）；null = Hyprland 不启动它";
    };

    followMouse = lib.mkOption {
      type = lib.types.int;
      default = 0;
      description = ''
        焦点是否跟随鼠标（映射到 input.follow_mouse）。取值语义按 Hyprland 官方
        文档（Variables → input → follow_mouse）：
          0 = 关闭（默认，保持既有主机行为不变）
          1 = 全量跟随：鼠标移入窗口即聚焦，最常用
          2 = 松散跟随
          3 = 严格跟随（仅在窗口内容上生效）
        2/3 的细节描述在官方文档不同版本间措辞略有调整，以文档为准。

        与 niri.focusFollowsMouse 的差异（故意不合并成一个 option）：
        niri 是布尔开关 + 独立的 focusFollowsMouseMaxScroll（控制"为聚焦而滚动
        视口的幅度"）；Hyprland 用 0~3 这一组语义不同的档位，没有等价的
        max-scroll 概念。强行统一会丢失信息。
      '';
      example = 1;
    };
  };

  config.wayland.windowManager.hyprland = {
    enable = true;
    package = pkgs.hyprland;

    # Hyprland 0.55+ 官方配置格式
    configType = "lua";

    # 桌面 Shell 不在此处 exec：noctalia / dms 都由各自的 systemd 用户服务
    # 托管（graphical-session.target），两条启动路径并存会拉起两个实例。
    # 需要 exec 的只有 polkit 认证代理与 fcitx5，见文件末尾的 settings.on。

    settings = {
      # ── 全局配置（一次 hl.config({...}) 调用）──────────────────────────────
      # theme-hyprland.nix 会向同一 attrset 追加 general.col / decoration；
      # Home Manager 会自动做深层 attrset 合并，此处无需（也不应）重复声明。
      config = {
        general = {
          layout = "master";
          gaps_in = 5;
          gaps_out = 10;
          border_size = 2;
          resize_on_border = true;
        };

        input = {
          # 键盘布局不在本文件定义：唯一来源是 services.xserver.xkb
          # （modules/desktops/desktop.nix）。Hyprland 不读 XKB_DEFAULT_* 环境变量，
          # 所以这里直接引用 osConfig 里的同一组值，避免出现第二份定义。
          kb_layout = osConfig.services.xserver.xkb.layout;
          kb_variant = osConfig.services.xserver.xkb.variant;
          kb_options = osConfig.services.xserver.xkb.options;
          touchpad = {
            natural_scroll = true;
            tap_to_click = true;
            drag_lock = true;
          };
          # 焦点跟随鼠标：0 = 关（默认）。语义与 niri 的布尔开关不同，
          # 取值 0~3 见 options.hyprland.followMouse 的描述。
          follow_mouse = config.hyprland.followMouse;
          sensitivity = 0;
        };

        animations = {
          enabled = true;
        };

        misc = {
          disable_hyprland_logo = true;
          disable_splash_rendering = true;
        };
      };

      # ── 动画曲线与动画条目（每条生成一次 hl.curve / hl.animation）──────────
      # 0.55 Lua 把 hyprlang 的 "bezier = name,.." 拆成 hl.curve(name, {...})
      curve = [
        {
          _args = [
            "overshoot"
            {
              type = "bezier";
              points = [
                [ 0.4 1 ]
                [ 0.2 1 ]
              ];
            }
          ];
        }
      ];

      animation = [
        {
          leaf = "windows";
          enabled = true;
          speed = 7;
          bezier = "overshoot";
        }
        {
          leaf = "fade";
          enabled = true;
          speed = 7;
          bezier = "default";
        }
        {
          leaf = "workspaces";
          enabled = true;
          speed = 7;
          bezier = "default";
        }
      ];

      # ── 窗口规则（hyprlang 的 windowrulev2 → hl.window_rule）──────────────
      window_rule = [
        {
          name = "float-apps";
          match.class = "^(foot|kitty|alacritty|rofi|nemo)$";
          float = true;
        }
      ];

      # ── layer 规则（hyprlang 的 layerrule → hl.layer_rule）────────────────
      # anyrun 是 layer-shell 表面（namespace 由它自己设死为 "anyrun"，
      # 见 anyrun 源码 src/app.rs 的 set_namespace），不吃上面的 window_rule，
      # 要单独开模糊。Lua 模式下字段名是 snake_case（ignore_alpha），
      # 老写法 `layerrule = ignorealpha 0.5, anyrun` 在 0.55 里无效。
      # ignore_alpha：alpha ≤ 阈值的像素不参与模糊，这样 CSS 圆角外侧与
      # 半透明面板以外的透明区域保持透明，不会糊出一块方形。
      # 阈值必须小于 style.css 里 @panel 的 alpha（0.72），否则模糊整体消失。
      # decoration.blur 已在 theme-hyprland.nix 打开，这里不重复。
      layer_rule = [
        {
          name = "anyrun-blur";
          match.namespace = "^anyrun$";
          blur = true;
          ignore_alpha = 0.1;
        }
      ];

      # ── 键盘 / 鼠标绑定（hyprlang 的 bind / bindm → hl.bind）───────────────
      # 鼠标绑定在 0.55 中不再单独建表，而是给 hl.bind 传 { mouse = true; }
      bind = [
        # 窗口 / 程序
        (kb "SUPER + Q" "hl.dsp.window.close()" null)
        (kb "SUPER + E" "hl.dsp.exec_cmd(\"nemo\")" null)
        # 启动器：命令由 hyprland.apps.launcherBackend 决定（rofi / anyrun）。
        # 与 niri 侧 niri.apps.launcherBackend 同构；rofi 的参数在 launcherCmd 里。
        (kb "SUPER + SPACE" "hl.dsp.exec_cmd(\"${launcherCmd}\")" null)
        (kb "SUPER + RETURN" "hl.dsp.exec_cmd(\"foot\")" null)

        # 窗口移动（方向参数需全名 left/down/up/right）
        (kb "SUPER + H" "hl.dsp.window.move({ direction = \"left\" })" null)
        (kb "SUPER + J" "hl.dsp.window.move({ direction = \"down\" })" null)
        (kb "SUPER + K" "hl.dsp.window.move({ direction = \"up\" })" null)
        (kb "SUPER + L" "hl.dsp.window.move({ direction = \"right\" })" null)

        # 窗口缩放（相对尺寸，relative = true）
        (kb "SUPER + SHIFT + H" "hl.dsp.window.resize({ x = -10, y = 0, relative = true })" null)
        (kb "SUPER + SHIFT + J" "hl.dsp.window.resize({ x = 0, y = 10, relative = true })" null)
        (kb "SUPER + SHIFT + K" "hl.dsp.window.resize({ x = 0, y = -10, relative = true })" null)
        (kb "SUPER + SHIFT + L" "hl.dsp.window.resize({ x = 10, y = 0, relative = true })" null)

        # 窗口状态
        (kb "SUPER + F" "hl.dsp.window.float({ action = \"toggle\" })" null)
        (kb "SUPER + SHIFT + RETURN" "hl.dsp.window.fullscreen({ action = \"toggle\" })" null)
        (kb "SUPER + SHIFT + F" "hl.dsp.window.swap({ next = true })" null)

        # 鼠标：左键拖动、右键调整大小、中键切换浮动
        (kb "SUPER + mouse:272" "hl.dsp.window.drag()" { mouse = true; })
        (kb "SUPER + mouse:273" "hl.dsp.window.resize()" { mouse = true; })
        (kb "SUPER + mouse:274" "hl.dsp.window.float({ action = \"toggle\" })" null)
      ]
      # 应用类绑定（browser / editor / lock 可设 null 跳过；与 niri.apps 同构）
      ++ appBinds
      # 工作区 1-5：SUPER+N 切换，SUPER+SHIFT+N 把窗口移过去
      ++ lib.concatMap (
        n:
        let
          id = toString n;
        in
        [
          (kb "SUPER + ${id}" "hl.dsp.focus({ workspace = ${id} })" null)
          (kb "SUPER + SHIFT + ${id}" "hl.dsp.window.move({ workspace = ${id} })" null)
        ]
      ) workspaceIds;
    }
    # ── 会话自启（hyprland.start 回调 ≈ hyprlang 的 exec-once）
    # 只放 polkit 认证代理与输入法：桌面 Shell 仍由各自的 systemd 用户服务托管，
    # 这里再次 exec 会拉起两个实例。
    // lib.optionalAttrs (startupCmds != [ ]) {
      on._args = [
        "hyprland.start"
        autostartLua
      ];
    };
  };
}
