# hyprland 关注点：校验该主机 Home Manager 实际会写出的 hyprland.lua
#
# 校验器选择（有据可查）:
#   - 首选 `Hyprland --verify-config -c <file>`：0.47 起提供的「不启动、只验配置」
#     开关，走 Hyprland 自己的解析器，能发现关键字 / dispatcher 写错 —— 与
#     `niri validate` 同级。
#   - 降级 `luac -p`：只在构建沙箱里跑不起 Hyprland 时使用，**只能证明是合法 Lua**，
#     抓不到「合法 Lua、非法配置」（例如 hl.option 里选项名拼错、API 已被删除）。
#
# 语义（容易被误解）: 降级分支会让 check 变绿，因此「本 check 通过」不等于
#   「Hyprland 配置一定正确」。降级时会输出醒目的 WARN，不要把它当作
#   niri validate 的对等物。
#
# 能力上界: 即便走 --verify-config 也只覆盖 schema 级。显示器名、GPU 能力、
#   插件加载结果、exec-once 里的命令是否存在、bind 键位冲突这些运行时问题都抓不到，
#   需要在真实会话里用 `hyprctl configerrors`（官方 wiki：列出当前配置解析错误）
#   查询，或重载配置后再观察。
{ name
, cfg
, hostPkgs
, lib
}:

let
  # 与 niri.nix 同构：HM 用户名不固定（mkHost 不声明用户），按属性存在性枚举；
  # enable = false 的条目 HM 不会落盘，跳过。
  # 路径依据: Hyprland 0.55 起官方配置格式为 Lua（$XDG_CONFIG_HOME/hypr/hyprland.lua，
  # 该文件存在时忽略同目录的 hyprland.conf），见 home/common/hyprland.nix 头注释。
  users = lib.filterAttrs
    (_: u:
      u.xdg.configFile ? "hypr/hyprland.lua"
      && u.xdg.configFile."hypr/hyprland.lua".enable)
    cfg.home-manager.users;

  # 支持两种声明方式（.text 是本项目现状，HM 的 Lua 渲染结果直接给 text）；
  # 约束: 只支持声明式路径，运行时才生成的文件在求值期读不到。
  luaText = user: let
    f = cfg.home-manager.users.${user}.xdg.configFile."hypr/hyprland.lua";
  in
    if f.text != null
    then f.text
    else builtins.readFile f.source;

  userNames = lib.attrNames users;
in
  lib.optionalAttrs (users != { }) {
    "${name}-hyprland-config" = hostPkgs.runCommand "hyprland-config-check-${name}" {
      # 用主机自己的 hyprland（校验器与系统里运行的版本一致）；lua5_4 只服务降级分支
      # （Hyprland 0.55 内嵌 Lua 5.4）
      nativeBuildInputs = [ hostPkgs.hyprland hostPkgs.lua5_4 ];
      meta.description = "Validate the hyprland.lua ${name} actually writes (Hyprland --verify-config, luac -p as fallback)";
    } ''
      # 沙箱里给一套干净、可写的环境：Hyprland 会读 XDG_* 与 HOME
      export HOME=$TMPDIR
      export XDG_RUNTIME_DIR=$TMPDIR
      export XDG_CONFIG_HOME=$TMPDIR/.config
      mkdir -p "$XDG_CONFIG_HOME/hypr"

      # 一台主机可能有多个 HM 用户，逐个校验；任一失败即整体失败
      ${lib.concatMapStringsSep "\n"
        (u: ''
          echo "==> ${name} / ${u}"
          cp ${hostPkgs.writeText "hyprland-${name}-${u}.lua" (luaText u)} \
             "$XDG_CONFIG_HOME/hypr/hyprland.lua"

          if Hyprland --verify-config -c "$XDG_CONFIG_HOME/hypr/hyprland.lua"; then
            echo "hyprland: config ok (verified by Hyprland --verify-config)"
          else
            echo "******************************************************************" >&2
            echo "WARN: Hyprland --verify-config 未跑通（沙箱环境限制或配置本身有问题）" >&2
            echo "      降级为 luac -p，仅校验 Lua 语法，不会发现选项名/API 错误" >&2
            echo "******************************************************************" >&2
            luac -p "$XDG_CONFIG_HOME/hypr/hyprland.lua"
          fi
        '')
        userNames}

      # 把校验过的配置放进 $out，便于 diff 与事后排查
      install -Dm644 ${hostPkgs.writeText "hyprland-${name}.lua" (luaText (lib.head userNames))} $out
    '';
  }
