# HL4W NixOS 配置 —— flake 入口
# Version: v26.05.05
#
# 版本号规则（本行是唯一事实来源，文档头只引用不改写）:
#   v26.05.NN：前两段是所锁定的 NixOS 发布代，末两位是本代内的发布序号（补零两位）。
#   同代内每打一个 tag 序号加一，切代从 01 重来（nixos-26.11 首个是 v26.11.01）。
#   NixOS 只在 5 月 / 11 月发代，故第二段只会是 26.05 / 26.11 这类真实发布代。
#   旧规则时代的 v0.1.1–v0.1.5 tag 按原样保留、不删不移，不代表任何发布代。
#   改动按日期记入 docs/CHANGELOG_cn.md。
#
# flake.nix 的顶层表达式必须是纯 attrset { ... }：`let ... in { ... }` 在标准 Nix
# 语义下合法，但会被 flake 解析器拒绝。
# 因此 substituters / trusted-public-keys 要在 outputs 的内层 let 中重新定义。
#
# 主机自动发现：下面用 builtins.readDir ./hosts 枚举子目录，新建
# hosts/<host>/configuration.nix 后自动出现在 nixosConfigurations 里，不必再改本文件。

{
  description = "HL4W NixOS configuration - Hyprland / Niri, declarative and reproducible";

  # 缓存源不在这里声明：nixConfig 在「读取 flake 元数据」阶段就要定值，必须是字面量。
  # 写 (import ./lib/cache.nix).substituters 是个 thunk，真机直接报错：
  #   error: flake configuration setting 'extra-substituters' is a thunk
  # 也不写字面量副本（会多出第三份要手工同步的地址列表）。实际生效路径是
  # Live ISO 的 /etc/nix/nix.conf，以及 outputs → specialArgs → nix.settings。
  nixConfig = {
    # 实验性功能（字面量，元数据阶段可求值）
    experimental-features = [ "nix-command" "flakes" ];
  };

  # ============================================================
  # Flake 输入源
  # ============================================================
  inputs = {
    # NixOS 26.05 稳定版（tagged release，不是 rolling）
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # WowType 智能拼音输入法（fcitx5 引擎）；follows 让它与系统共用同一份 fcitx5
    wowtype = {
      url = "github:Gloridust/WowType/release";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # ============================================================
  # Flake 输出配置
  # ============================================================
  outputs = { self, nixpkgs, home-manager, ... }@inputs: let
    inherit (nixpkgs) lib;

    # 缓存源：清单与公钥的唯一事实来源是 lib/cache.nix，这里只转发给
    # modules/system/default.nix。转发的是国内档 substitutersCN；海外档
    # substitutersGlobal 由模块按主机的 nixfiles.cache.region 自行选取，不经 flake 下发。
    inherit (import ./lib/cache.nix) substitutersCN trusted-public-keys;

    # 主机自动发现：排除两类非主机目录 —— common（公共模块），以及
    # <host>_backup_<时间戳>（install.sh -f 备份的旧目录，参与求值会因缺
    # home/hosts/<name>.nix 直接报错）。
    hostDirs = lib.filterAttrs
      (_: t: t == "directory" && _ != "common" && !(lib.hasInfix "_backup_" _))
      (builtins.readDir ./hosts);
    hostNames = lib.attrNames hostDirs;

    # mkHost: 按主机名生成 nixosSystem（对应 hosts/${name}/configuration.nix）。
    # 用户声明在各主机自己的 configuration.nix 里，这里只管 HM 框架集成和共享配置。
    mkHost = name: nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        # ① 主机特定配置（文件必须存在）
        ./hosts/${name}/configuration.nix

        # ② Home Manager 作为 NixOS 模块（主机里写 home-manager.users.<user> 才被识别）
        home-manager.nixosModules.home-manager

        # ③ Home Manager 共享配置
        {
          # 允许 unfree 包：HM 有独立的 nixpkgs 实例
          # 两个模块系统的同名 option 不会 cross-system merge，HM 侧只读 osConfig.desktop.*，
          # 不需要把 desktop.windowManager / shell 注册进 sharedModules。
          home-manager.sharedModules = [
            { nixpkgs.config.allowUnfree = true; }
          ];

          # 把所有 flake inputs 注入给 HM 模块（home/common/*.nix 才能解构 { inputs }）
          home-manager.extraSpecialArgs = { inherit inputs; };
        }
      ];

      specialArgs = {
        inherit inputs;
        nixSubstituters = substitutersCN;
        nixTrustedPublicKeys = trusted-public-keys;
      };
    };
    nixosConfs = lib.foldl' (acc: name: acc // { ${name} = mkHost name; }) {} hostNames;
  in {
    # ============================================================
    # NixOS 配置输出
    #   构建: nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
    #   部署: sudo nixos-rebuild switch --flake .#<hostname>
    #   新增主机: mkdir -p hosts/<host> && install.sh -U <user> -H <host> ...
    # `nix flake check` 会对所有 nixosConfigurations 求值，并额外构建下面的 checks；
    # 部署路径只读 nixosConfigurations，不读 checks。
    #
    # checks 按主机生成：niri 主机对其 HM 实际写出的 config.kdl 跑 `niri validate`，
    # hyprland 主机同理。另有与主机无关的 cache-sources-sync，校验 lib/cache.nix 与
    # 各脚本副本的清单一致（清单分散多处，没有机制强制同步）。
    # ============================================================
    checks = import ./lib/checks {
      inherit lib hostNames;
      nixosConfigurations = nixosConfs;
      pkgsFor = system: nixpkgs.legacyPackages.${system};
    };

    nixosConfigurations = nixosConfs;
  };
}
