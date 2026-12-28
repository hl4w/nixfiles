# 清单一致性校验：lib/cache.nix 与两份安装脚本的降级 heredoc 必须逐项相同
#
# 为什么需要这个 check:
#   清单存在三处 —— lib/cache.nix（Nix 侧事实来源）、scripts/lib/nix-cache_cn.sh
#   （shell 侧正常路径）、setup-disk*.sh 的降级 heredoc（仓库版本过旧时
#   才走）。前两者无法互相引用，第三份是为"分区之后不能中断"而不得不要的
#   副本。没有任何机制强制它们一致，所以放进 checks 让 `nix flake check` 兜住。
#
# 与其它 check 的区别:
#   niri/hyprland 是「按主机」产出的，本 check 与主机无关（主机数为 0 时也应
#   能跑），因此挂在 systems 层，而不是 checksForHost 里。
#
# 只比较取值，不比较排版（缩进/tab/换行/注释随意）；顺序仍参与比较，
# 因为同 priority 时命中顺序就是列表顺序。
{ lib
, pkgs
, root ? ../..
, cache ? import ../cache.nix
}:

let
  # 期望值来自唯一事实来源；这里只做转发，不复制清单
  args = lib.concatMapStringsSep " "
    (s: "--substituter ${lib.escapeShellArg s}")
    cache.substitutersCN
    + " "
    + lib.concatMapStringsSep " "
      (k: "--key ${lib.escapeShellArg k}")
      cache.trusted-public-keys;
in
{
  cache-sources-sync = pkgs.runCommand "cache-sources-sync" {
    meta.description = ''
      校验 lib/cache.nix 与四份 shell 侧副本（scripts/setup-disk*.sh 的降级 heredoc、
      scripts/lib/nix-cache*.sh 的静态清单变量）的 substituters / trusted-public-keys 逐项一致
    '';
  } ''
    # 脚本会被读，所以要的是仓库源树（root 是 store 里的拷贝）
    bash ${./cache-sync.sh} --root ${lib.escapeShellArg (toString root)} ${args}

    # 校验通过才产出，便于 nix build 后当证据
    touch $out
  '';
}
