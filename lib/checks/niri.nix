# niri 关注点：取该主机 Home Manager 真正会写出的 config.kdl，跑 niri validate
#
# 与「静态参数副本」方案的本质区别: 校验的就是这台主机会落盘的内容，
# 主机改取值 check 自动跟着变，不存在需要手工同步的第二份参数。
{ name
, cfg
, hostPkgs
, lib
}:

let
  # HM 用户名不固定（mkHost 不声明用户，用户在各主机 configuration.nix 里声明），
  # 所以按属性存在性枚举；enable = false 的条目 HM 不会落盘，跳过。
  users = lib.filterAttrs
    (_: u:
      u.xdg.configFile ? "niri/config.kdl"
      && u.xdg.configFile."niri/config.kdl".enable)
    cfg.home-manager.users;

  # 支持两种声明方式:
  #   .text   —— 本项目现状（home/common/niri.nix 直接把 KDL 字符串给 text）
  #   .source —— 指向 store path（writeText / pkgs.formats 产物）或仓库内路径
  # 约束: 只支持「声明式路径」。运行时才生成的文件（脚本写的）没法在 eval 期读到，
  #       那种情况只能靠运行期 `niri validate -c ~/.config/niri/config.kdl` 验证，
  #       不要试图在这里兜底。
  kdlText = user: let
    f = cfg.home-manager.users.${user}.xdg.configFile."niri/config.kdl";
  in
    if f.text != null
    then f.text
    else builtins.readFile f.source;

  userNames = lib.attrNames users;
in
  lib.optionalAttrs (users != { }) {
    "${name}-niri-config" = hostPkgs.runCommand "niri-config-validate-${name}" {
      # 用主机自己的 niri，保证校验器与系统里运行的版本一致
      nativeBuildInputs = [ hostPkgs.niri ];
      meta.description = "niri validate on the KDL text ${name} actually writes to ~/.config/niri/config.kdl";
    } ''
      # 一台主机可能有多个 HM 用户，逐个验证；任一失败即整体失败
      ${lib.concatMapStringsSep "\n"
        (u: ''
          echo "==> ${name} / ${u}"
          niri validate --config ${hostPkgs.writeText "config-${name}-${u}.kdl" (kdlText u)}
        '')
        userNames}

      # 把校验过的文本放进 $out，便于 diff 与事后排查
      install -Dm644 ${hostPkgs.writeText "config-${name}.kdl" (kdlText (lib.head userNames))} $out
    '';
  }
