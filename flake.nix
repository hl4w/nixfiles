# HL4W NixOS 配置 Flake 文件
# 项目入口文件，定义输入源与输出配置
# Version: v0.1.5
#
# 版本号规则（本行是唯一事实来源，文档头只引用不改写）:
#   v0.1.NN ⇔ NixOS 26.NN —— 第二段就是所锁定的 NixOS 发布代，不是仓库补丁号
#   （26.05 写作 v0.1.5，不补前导零）。本行 v0.1.5 锁定 nixos-26.05；下一代
#   nixos-26.11 对应 v0.1.11。NixOS 按 5 月 / 11 月双轨发布，26.04 与 26.10 都不是
#   发布代，故 v0.1.4 与 v0.1.10 空缺；v0.1.1–v0.1.3 是规则确立前打的 tag，不代表
#   任何发布代。同一代内版本号冻结，改动按日期记入 docs/CHANGELOG.md。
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

  # Nix 全局配置（缓存源 substituters + 实验性功能）
  # trusted-public-keys 属 restricted setting，flake 的 nixConfig 无法下发
  # （Nix 8.x+ 会输出 "ignoring untrusted flake configuration setting" 警告）。
  # trusted-public-keys 的下发路径:
  #   1) outputs 的 specialArgs 注入 nixTrustedPublicKeys
  #   2) modules/system/default.nix 的 nix.settings.trusted-public-keys 消费该值
  #   3) 首次 rebuild 前 scripts/lib/nix-cache.sh 写 /etc/nix/nix.conf 让 daemon 生效
  #
  # 这里用 extra-*（追加语义）而非 substituters（覆盖语义）：
  #   - 追加：保留用户自己配置的缓存源（公司内部 cache、其他 cachix），在其后叠加
  #   - 覆盖：会静默丢掉用户的缓存源，只留下面这几项
  # 缓存源在安装期真正的生效路径是 (3) 而非 nixConfig：决定下载源的是 daemon 读取的
  # /etc/nix/nix.conf。本块只是"别人手动 nixos-install --flake 且带
  # accept-flake-config 时"的兜底 —— 不传该开关时这两项会被忽略。
  nixConfig = {
    # 二进制缓存源（国内镜像加速，官方源作为兜底）
    extra-substituters = [
      "https://mirrors.ustc.edu.cn/nix-channels/store"
      "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
      "https://mirrors.bfsu.edu.cn/nix-channels/store"
      "https://cache.nixos.org"
    ];

    # 实验性功能（flakes + nix-command 是必需的）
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

    # 缓存源 —— outputs 内的模块（modules/system/default.nix）消费这两项
    substituters = [
      "https://mirrors.ustc.edu.cn/nix-channels/store"
      "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
      "https://mirrors.bfsu.edu.cn/nix-channels/store"
      "https://cache.nixos.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
    ];

    # ------------------------------------------------------------
    # 主机自动发现
    # 读取 ./hosts 下所有子目录，排除 common（它是公共模块，不是主机）
    # 新增 hosts/<host>/configuration.nix 后无需改本文件
    # ------------------------------------------------------------
    hostDirs = lib.filterAttrs
      (_: t: t == "directory" && _ != "common")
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
        nixSubstituters = substituters;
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
    # 一台 niri 主机都没有时 checks.<system> 是空 attrset，属正常情况。
    #
    # 影响面: 部署路径（nixos-rebuild / nixos-install / nix build .#nixosConfigurations）
    #         只读 nixosConfigurations，不读 checks，行为不变。
    # ============================================================
    checks = import ./lib/checks {
      inherit lib hostNames;
      nixosConfigurations = nixosConfs;
    };

    nixosConfigurations = nixosConfs;
  };
}
