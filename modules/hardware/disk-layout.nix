# 磁盘布局声明（与桌面无关，server 主机同样可用）
#
# Step A 定位：只声明 option + 从值派生的引导/swap 配置。
# 运行时 fileSystems 仍由 modules/hardware/disk-*.nix 提供（by-label），
# 本模块不改变任何现有主机的求值结果（全部用 mkDefault / mkIf）。
#
# 安装侧消费方：lib/disk-layout.nix（纯函数）→ flake 的 diskoConfigurations。
{ config, lib, ... }:
let
  cfg = config.disk;
in
{
  options.disk = {
    device = lib.mkOption {
      type = lib.types.str;
      description = ''
        安装目标磁盘。稳定性排序（越靠前越好）：
          1. /dev/disk/by-id/ata-<型号>_<序列号>    —— SATA / NVMe / USB 首选
          2. /dev/disk/by-path/pci-…-virtio-…       —— virtio 无序列号时的退化方案
          3. /dev/vda / /dev/sda                    —— 仅限一次性 VM，盘序变化即失效
        多盘机器务必用 by-id：型号+序列号可读，写错也能一眼看出。
      '';
      example = "/dev/disk/by-id/ata-Samsung_SSD_870_EVO_250GB_S1234567890";
    };

    espSize = lib.mkOption {
      type = lib.types.str;
      default = "512M";
      description = "EFI 分区大小（仅 bootMode = efi 时创建）";
    };

    rootFsType = lib.mkOption {
      type = lib.types.enum [ "ext4" "xfs" ];
      default = "ext4";
      description = "根分区文件系统。btrfs 需要 subvolume 方案，暂未支持";
    };

    swapMode = lib.mkOption {
      type = lib.types.enum [ "none" "swapfile" ];
      default = "none";
      description = ''
        swap 策略。推荐 none（VM 演示）或 swapfile（真实主机）：
          - swapfile：后期可扩缩容，不占分区号，不挤占 root 的 100%
          - 独立 swap 分区：大小在安装时写死，调整需重新分区，故不提供
      '';
    };

    swapSize = lib.mkOption {
      type = lib.types.str;
      default = "4096";
      description = "swapfile 大小（MiB，仅 swapMode = swapfile 时生效）";
    };

    bootMode = lib.mkOption {
      type = lib.types.enum [ "efi" "bios" ];
      default = "efi";
      description = "引导模式：efi = ESP + systemd-boot；bios = grub 装到整盘 MBR";
    };

    labelPrefix = lib.mkOption {
      type = lib.types.str;
      default = "NIXOS";
      description = ''
        分区名前缀，生成 <prefix>-BOOT / <prefix>-ROOT（by-partlabel 引用）。
        同一台机器上有多块 NixOS 盘时请改成不同值，避免 /dev/disk/by-partlabel 重名。
      '';
    };

    minSizeGiB = lib.mkOption {
      type = lib.types.int;
      default = 20;
      description = "安装脚本的容量下限（GiB），低于此值拒绝写入 —— 防止误选小盘/U 盘";
    };

    encrypted = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "LUKS 全盘加密（预留项，尚未实现；开启会被 assertion 拦下）";
    };
  };

  config = lib.mkMerge [
    # ── 引导 ──
    # 全部 mkDefault：现有主机的显式定义优先级更高，求值结果不变。
    (lib.mkIf (cfg.bootMode == "efi") {
      boot.loader.systemd-boot.enable = lib.mkDefault true;
      boot.loader.grub.enable = lib.mkDefault false;
    })
    (lib.mkIf (cfg.bootMode == "bios") {
      boot.loader.systemd-boot.enable = lib.mkDefault false;
      boot.loader.grub = {
        enable = lib.mkDefault true;
        efiSupport = lib.mkDefault false;
        device = lib.mkDefault cfg.device;
      };
    })

    # ── swap ──
    (lib.mkIf (cfg.swapMode == "swapfile") {
      swapDevices = [ { device = "/swapfile"; size = lib.toInt cfg.swapSize; } ];
    })

    # ── 预留项保护 ──
    (lib.mkIf cfg.encrypted {
      assertions = [{
        assertion = false;
        message = "disk.encrypted 尚未实现（预留项），请勿开启";
      }];
    })
  ];
}
