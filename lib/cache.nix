# 二进制缓存源清单 —— Nix 侧唯一事实来源
#
# 被两处引用，不要在任何地方再抄一份清单：
#   1) flake.nix 的 outputs let-block（经 specialArgs 下发给模块）
#   2) modules/system/default.nix 的 fallback（不经 flake 直接引用该模块时）
#
# 注意 flake.nix 的 nixConfig **不能**引用本文件：nixConfig 在读取 flake
# 元数据阶段就要定值，写 (import ./lib/cache.nix) 会报 "is a thunk"。那边的
# 缓存源声明已整个删除，改由 Live nix-cache.sh 与下面的 nix.settings 两条路径
# 覆盖，见 flake.nix 的注释。
#
# shell 侧另有一份对应实现 scripts/lib/nix-cache.sh：安装期决定下载源的是
# Live ISO 的 /etc/nix/nix.conf，而写它的 shell 逻辑无法读取本文件（Nix 表达式
# 不能被 shell 求值）。改动清单时两处必须同步。
#
# 另有第三份、且只允许出现在降级路径里：setup-disk{,_en}.sh 在 clone 之后
# 若发现 scripts/lib/nix-cache.sh 缺失（仓库版本比安装脚本旧），会写入一段
# 内置静态清单并告警。它不是常规路径，但内容必须与本文件逐字一致 —— 尤其
# trusted-public-keys，错一个字签名校验就全挂。
#
# 为什么只留 3 个地址：
#   每个 substituter 都要为每个缺失路径单独查一次 narinfo（404 也是一次
#   HTTP 往返），镜像越多，弱网下的尾部延迟越高。中科大 + 清华 + 官方源
#   已经覆盖"国内加速 + 官方兜底"；再多的镜像只会增加查询次数，不带来
#   自动择优（Nix 不做延迟测速，见 docs/architecture.md 的镜像小节）。
{
  # 顺序 = 同 priority 时的命中顺序（这几个都是 cache.nixos.org 的反代，
  # narinfo 里的 Priority 字段一致），因此把中科大放第一位。
  substituters = [
    "https://mirrors.ustc.edu.cn/nix-channels/store"
    "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
    "https://cache.nixos.org"
  ];

  # 国内镜像都是 cache.nixos.org 的反代，narinfo 签名仍是官方私钥签的，
  # 所以这里不需要、也无法为镜像单独加公钥。
  trusted-public-keys = [
    "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
  ];
}
