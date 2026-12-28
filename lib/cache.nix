# 二进制缓存源清单 —— Nix 侧唯一事实来源
#
# 两档：substitutersCN（国内，默认）+ substitutersGlobal（海外只留官方）。
# 档名显式带地区后缀，与 substitutersGlobal 对称；将来若加第三档直接平铺，
# 不必改默认档的名字。选哪档由主机配置的 nixfiles.cache.region 决定，
# 公钥两档共用。另保留旧字段名 substituters 作为兼容别名（等于国内档）。
#
# 被两处引用，不要在任何地方再抄一份清单：
#   1) flake.nix 的 outputs let-block（经 specialArgs 下发给模块）
#   2) modules/system/default.nix 的 fallback（不经 flake 直接引用该模块时）
#
# 注意 flake.nix 的 nixConfig **不能**引用本文件：nixConfig 在读取 flake
# 元数据阶段就要定值，写 (import ./lib/cache.nix) 会报 "is a thunk"。那边的
# 缓存源声明已整个删除，改由 Live nix-cache_cn.sh 与下面的 nix.settings 两条路径
# 覆盖，见 flake.nix 的注释。
#
# shell 侧另有一份对应实现 scripts/lib/nix-cache_cn.sh：安装期决定下载源的是
# Live ISO 的 /etc/nix/nix.conf，而写它的 shell 逻辑无法读取本文件（Nix 表达式
# 不能被 shell 求值）。改动清单时两处必须同步。
#
# 另有第三份、且只允许出现在降级路径里：setup-disk*.sh 在 clone 之后
# 若发现 scripts/lib/nix-cache_cn.sh 缺失（仓库版本比安装脚本旧），会写入一段
# 内置静态清单并告警。它不是常规路径，但内容必须与本文件逐字一致 —— 尤其
# trusted-public-keys，错一个字签名校验就全挂。
#
# 为什么只留 3 个地址：
#   每个 substituter 都要为每个缺失路径单独查一次 narinfo（404 也是一次
#   HTTP 往返），镜像越多，弱网下的尾部延迟越高。中科大 + 清华 + 官方源
#   已经覆盖"国内加速 + 官方兜底"；再多的镜像只会增加查询次数，不带来
#   自动择优（Nix 不做延迟测速，见 docs/architecture_cn.md 的镜像小节）。
let
  # 国内档清单 —— 这个文件里只有这一份；substitutersCN 与下面的兼容别名
  # 都指向它（同一个列表值），不是两份副本。
  # 顺序 = 同 priority 时的命中顺序（这几个都是 cache.nixos.org 的反代，
  # narinfo 里的 Priority 字段一致），因此把中科大放第一位。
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
  # 与 substitutersCN 指向同一个列表（都来自上面的 cnSubstituters），
  # 不是复制。新增档位时**不要再**往这里塞内容 —— 它只是旧名字的入口，
  # 内容永远等于国内档。
  substituters = cnSubstituters;

  # 海外 / 公司外网档：只留官方源，由主机配置的 nixfiles.cache.region = "global"
  # 选用（见 modules/system/default.nix）。
  #
  # 为什么是"只留官方"而不是"把官方排前面"：Nix 对每个缺失路径按 substituters
  # 顺序查 narinfo，第一个返回的源就是 NAR 的来源。国内镜像在境外基本只能走
  # 跨境链路，排在前面意味着每个路径都要先付一次往返（不可达时还要先耗掉
  # connect-timeout），而它们的 narinfo 内容与官方完全一样 —— 排第一不会更快，
  # 只会更慢。真正需要"国内镜像 + 官方"的场景由 region = "cn" 覆盖。
  substitutersGlobal = [ "https://cache.nixos.org" ];

  # 国内镜像都是 cache.nixos.org 的反代，narinfo 签名仍是官方私钥签的，
  # 所以这里不需要、也无法为镜像单独加公钥。
  #
  # 公钥不随 region 分档：global 档只下官方源，而这两把公钥里已含
  # cache.nixos.org-1，多留一把 nix-community 的不会造成校验问题（它只在
  # 命中该 cache 的路径时才被用到）。分两档会让公钥出现第三份副本。
  trusted-public-keys = [
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
  ];
}
