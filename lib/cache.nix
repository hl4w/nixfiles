# 二进制缓存源清单 —— Nix 侧唯一事实来源
#
# 两档：substitutersCN（国内，默认）+ substitutersGlobal（海外只留官方）。
# 档名带地区后缀是对称的，将来加第三档直接平铺，不必改默认档的名字。
# 选哪档由主机配置的 nixfiles.cache.region 决定，公钥两档共用。
#
# 还有三份副本必须同步（没有机制强制，靠 lib/checks 的 cache-sources-sync 兜住）：
#   scripts/lib/nix-cache{,_cn}.sh 的静态变量、setup-disk*.sh 的降级 heredoc
#   （后者只在仓库版本比安装脚本旧时走，trusted-public-keys 必须逐字一致）。
#
# flake.nix 的 nixConfig 不能引用本文件：那里在读取 flake 元数据阶段就要定值，
# 写 (import ./lib/cache.nix) 会报 "is a thunk"；那边的缓存源声明已整个删除，
# 生效路径改用 Live ISO 的 nix-cache_cn.sh 与 modules/system/default.nix 的 nix.settings。
#
# 为什么只留 3 个地址：每个 substituter 都要为每个缺失路径单独查一次 narinfo
# （404 也是一次 HTTP 往返），镜像越多弱网下的尾部延迟越高；Nix 不做延迟测速、
# 不自动择优，多出来的镜像只增加查询次数。中科大 + 清华 + 官方已覆盖
# 「国内加速 + 官方兜底」（见 docs/architecture_cn.md 的镜像小节）。
let
  # 国内档清单：全文件只有这一份，substitutersCN 与旧别名都指向它。
  # 顺序 = 同 priority 时的命中顺序（三者都是 cache.nixos.org 的反代，
  # narinfo 里的 Priority 一致），因此把中科大放第一位。
  cnSubstituters = [
    "https://mirrors.ustc.edu.cn/nix-channels/store"
    "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
    "https://cache.nixos.org"
  ];
in
{
  substitutersCN = cnSubstituters;

  # 向后兼容别名：2026-12-28 之前本字段叫 substituters，外部可能还写着
  #   (import ./lib/cache.nix).substituters
  # 与 substitutersCN 指向同一个列表，不是复制。新增档位时不要再往这里塞内容。
  substituters = cnSubstituters;

  # 海外 / 公司外网档：只留官方源，由主机配置的 nixfiles.cache.region = "global" 选用。
  #
  # 为什么是"只留官方"而不是"把官方排前面"：Nix 对每个缺失路径按 substituters
  # 顺序查 narinfo，第一个返回的源就是 NAR 的来源。国内镜像在境外基本只能走
  # 跨境链路，排在前面意味着每个路径都要先付一次往返（不可达时还要先耗掉
  # connect-timeout），而它们的 narinfo 内容与官方完全一样 —— 排第一不会更快。
  substitutersGlobal = [ "https://cache.nixos.org" ];

  # 国内镜像都是 cache.nixos.org 的反代，narinfo 签名仍是官方私钥签的，
  # 所以不需要、也无法为镜像单独加公钥。
  # 公钥不随 region 分档：global 档只下官方源，而下面两把里已含
  # cache.nixos.org-1，多留一把 nix-community 的不会造成校验问题；分两档反而
  # 会让公钥出现第三份副本。
  trusted-public-keys = [
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
  ];
}
