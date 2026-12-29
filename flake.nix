# HL4W NixOS 配置 Flake 文件
# 项目入口文件，定义输入源与输出配置
# Version: v26.05.05
#
# 版本号规则（本行是唯一事实来源，文档头只引用不改写）:
#   v26.05.NN —— 前两段就是所锁定的 NixOS 发布代（当前 26.05），末两位是项目在这一
#   代内的发布序号，补零两位。同一代内每打一个 tag 序号加一；切代时序号从 01 重新
#   开始（nixos-26.11 的首个版本是 v26.11.01）。当前 v26.05.05 锁定 nixos-26.05，
#   序号 05 承接旧规则时代的 v0.1.5，下一个版本是 v26.05.06。
#   NixOS 只在 5 月 / 11 月发代，26.04 与 26.10 都不是发布代，故第二段只会是 26.05 /
#   26.11 这类真实发布代 —— 新规则下不会出现指向空代的版本号；旧规则时代的 v0.1.4 与
#   v0.1.10 空缺正是同一条理由。v0.1.1–v0.1.5 是旧规则时代的 tag，按原样保留、不删除
#   不移动，不再代表任何发布代。改动按日期记入 docs/CHANGELOG_cn.md。
#
# flake.nix 的顶层表达式必须是纯 attrset { ... }：`let ... in { ... }` 在标准 Nix
# 语义下合法，但会被 flake 解析器拒绝。
# 因此 substituters / trusted-public-keys 要在 outputs 的内层 let 中重新定义。
#
# 社区版分发说明:
#   - 主机自动发现: 本文件用 builtins.readDir ./hosts 枚举所有子目录，
#     新建 hosts/<host>/configuration.nix 后自动出现在 nixosConfigurations 里，
#     不需要再改本文件。
#   - 用户名下沉: flake.nix 不再声明全局 USERNAME，每台主机在自己的
#     configuration.nix 里写 home-manager.users.<用户名> 与 users.users.<用户名>。
#   - install.sh 只生成新文件（hosts/<host>/ + home/hosts/<host>.nix），
#     不再用 sed 修改任何已跟踪文件。

{
  description = "HL4W NixOS configuration - Hyprland / Niri, declarative and reproducible";

  # Nix 全局配置：只保留实验性功能，缓存源不在这里声明
  #
  # nixConfig 在「读取 flake 元数据」阶段就要定值，Nix 要求它必须是字面量。
  # 之前这里写 (import ./lib/cache.nix).substituters 是个 thunk，真机直接报错：
  #   error: flake configuration setting 'extra-substituters' is a thunk
  # outputs 里用 import 没问题（那是正常求值阶段），nixConfig 不行。
  #
  # 改成字面量不可取：那会在 flake.nix 里重新长出第三份需要手工同步的地址
  # 列表，而新加的 cache-sources-sync check 只覆盖两个 setup-disk 的降级块，
  # 盯不住这里。所以这两项直接删掉 —— 安装期真正的生效路径并不依赖它：
  #   1) Live ISO: scripts/lib/nix-cache_cn.sh 写 /etc/nix/nix.conf，daemon 直接读
  #   2) 目标系统: outputs -> specialArgs -> nix.settings -> /etc/nix/nix.conf
  # 它原本只在「手动跑 nixos-install --accept-flake-config」时才起作用，而
  # 那一步的包下载走的是 daemon 配置，本来也用不到它；install.sh 的 eval 虽然
  # 传了 accept-flake-config，但那一步只拉 flake inputs（github），不经过
  # substituters。trusted-public-keys 更是 restricted setting，nixConfig 本就
  # 下发不了。
  nixConfig = {
    # 实验性功能（字面量，可安全放在这里）
    experimental-features = [ "nix-command" "flakes" ];
  };

  # ============================================================
  # Flake 输入源
  # ============================================================
  inputs = {
    # NixOS 26.05 稳定版（tagged release，不是 rolling）
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    # Home Manager 26.05 版本（与 nixpkgs 同步）
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # WowType 智能拼音输入法（fcitx5 引擎，官方提供 flake）
    # inputs.nixpkgs.follows = "nixpkgs" 保证与系统共用同一份 fcitx5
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

    # 缓存源 —— outputs 内的模块（modules/system/default.nix）消费这两项。
    # 清单与公钥的唯一事实来源是 lib/cache.nix，这里只做转发，
    # 避免 flake.nix 的 nixConfig 与 outputs 各持一份地址列表。
    # 字段名是 substitutersCN（国内档）—— 海外档 substitutersGlobal 由模块按
    # 主机的 nixfiles.cache.region 自行选取，不经 flake 下发。
    inherit (import ./lib/cache.nix) substitutersCN trusted-public-keys;

    # ------------------------------------------------------------
    # 主机自动发现
    # 读取 ./hosts 下所有子目录，排除两类：
    #   common                 公共模块，不是主机
    #   <host>_backup_<时间戳>  install.sh -f / --reconfigure 备份出来的旧主机目录，
    #                          不是主机；若参与求值，缺 home/hosts/<name>.nix 会直接报错
    # 新增 hosts/<host>/configuration.nix 后无需改本文件
    # ------------------------------------------------------------
    hostDirs = lib.filterAttrs
      (_: t: t == "directory" && _ != "common" && !(lib.hasInfix "_backup_" _))
      (builtins.readDir ./hosts);
    hostNames = lib.attrNames hostDirs;

    # ------------------------------------------------------------
    # 主机配置生成函数
    # 参数: name - 主机名称（对应 hosts/${name}/configuration.nix + home/hosts/${name}.nix）
    #
    # 用户声明（home-manager.users.<user> + users.users.<user>）已下沉到每台主机的
    # configuration.nix 里，mkHost 不再声明任何用户——只负责 HM 框架集成和共享配置。
    # ------------------------------------------------------------
    mkHost = name: nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      modules = [
        # ① 主机特定配置（文件必须存在: hosts/${name}/configuration.nix）
        #    这里包含主机的 users / home-manager.users / networking / hardware 等声明
        ./hosts/${name}/configuration.nix

        # ② Home Manager 作为 NixOS 模块
        #    release-26.05 官方路径: home-manager.nixosModules.home-manager = ./nixos
        #    主机 configuration.nix 里写 home-manager.users.<user> = import ... 才能被 HM 识别
        home-manager.nixosModules.home-manager

        # ③ Home Manager 共享配置
        {
          # 允许 unfree 包 —— HM 有独立的 nixpkgs 实例
          # 不再需要注册 desktop.windowManager / desktop.shell 到 HM 模块系统：
          # HM 模块（hyprland.nix / niri.nix）现在直接读 osConfig.desktop.shell（NixOS config 树），
          # host configuration.nix 里的 desktop.shell = "noctalia" override 两边同步。
          # 两个独立模块系统的同名 option 不会 cross-system merge，不需要 sharedModules 注入。
          home-manager.sharedModules = [
            { nixpkgs.config.allowUnfree = true; }
          ];

          # 把所有 flake inputs 注入给 HM 模块（home/common/*.nix 才能解构 { inputs }）
          # WowType 包已在 modules/input-method/default.nix 通过 inputs.wowtype 消费
          home-manager.extraSpecialArgs = { inherit inputs; };
        }
      ];

      # 向所有 NixOS 模块注入参数
      specialArgs = {
        inherit inputs;
        nixSubstituters = substitutersCN;
        nixTrustedPublicKeys = trusted-public-keys;
      };
    };
    nixosConfs = lib.foldl' (acc: name: acc // { ${name} = mkHost name; }) {} hostNames;
  in {
    # ============================================================
    # NixOS 配置输出（自动发现 hosts/* 子目录）
    # ============================================================
    # 构建: nix build .#nixosConfigurations.<hostname>.config.system.build.toplevel
    # 部署: sudo nixos-rebuild switch --flake .#<hostname>
    # 新增主机: mkdir -p hosts/<host> && install.sh -U <user> -H <host> ...
    #
    # `nix flake check` 会对所有 nixosConfigurations 做求值验证，
    # 并额外构建下面的 checks（实现见 lib/checks/）。
    # ============================================================
    # checks：按主机生成（实现见 lib/checks/）
    #
    # 每台 niri 主机产出 checks.<system>.<host>-niri-config —— 针对其 Home Manager
    # 实际写出的 ~/.config/niri/config.kdl 跑 `niri validate`（文本取自
    # nixosConfigurations，而非参数副本）。hyprland 主机不产出 niri check；
    # 一台 niri 主机都没有时该部分是空 attrset，属正常情况。
    #
    # 另有与主机无关的 checks.<system>.cache-sources-sync：校验 lib/cache.nix
    # 与 scripts/setup-disk*.sh 降级 heredoc 的 substituters /
    # trusted-public-keys 逐项一致（清单分散在三处，没有机制强制同步）。
    #
    # 影响面: 部署路径（nixos-rebuild / nixos-install / nix build .#nixosConfigurations）
    #         只读 nixosConfigurations，不读 checks，行为不变。
    # ============================================================
    checks = import ./lib/checks {
      inherit lib hostNames;
      nixosConfigurations = nixosConfs;
      pkgsFor = system: nixpkgs.legacyPackages.${system};
    };

    nixosConfigurations = nixosConfs;
  };
}
