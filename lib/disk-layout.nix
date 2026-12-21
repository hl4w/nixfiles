# 从 disk.* 选项值生成 disko 声明（纯函数，不依赖 NixOS 求值）
#
# 为什么必须与 modules/hardware/disk-layout.nix 分开：
#   diskoConfigurations.<host> 由 disko CLI 用自己的模块系统求值，
#   那里不存在 options.disk.*；所以这里只吃"已求值好的普通 attrset"。
#
# 与运行时 fileSystems 的契约（两条安装路线共用）：
#   mkfs 必须打出与 modules/hardware/disk-*.nix 一致的卷标 ——
#   root: ext4/xfs LABEL=nixos，ESP: vfat LABEL=BOOT。
#   布局是 plain 还是 lvm 都不影响这条契约（卷标打在 LV 上，by-label 链接照常生成）。
#
# 分区名用 by-partlabel 语义（名字绑定，不依赖分区序号，也不依赖 mkfs 卷标）：
#   EFI + plain  → <prefix>-BOOT(ESP) + <prefix>-ROOT
#   EFI + lvm    → <prefix>-BOOT(ESP) + <prefix>-PV
#   BIOS         → 只有 <prefix>-ROOT 或 <prefix>-PV（grub 装到整盘 MBR）
{ lib }:
{
  device,
  espSize,
  rootFsType,
  bootMode,
  labelPrefix,
  layout ? "plain",
  swapMode ? "none",
  swapSize ? "4096",
  vgName ? "vg",
  lvSwapName ? "swap",
  lvRootName ? "root",
  encrypted ? false,
  ...
}:
let
  # 根文件系统 —— plain 时挂 p2，lvm 时挂 root LV，卷标与运行时一致
  rootFs = {
    type = "filesystem";
    format = rootFsType;
    mountpoint = "/";
    # disko 的 filesystem 类型没有 label 选项，mkfs 也不会自动打卷标
    # （lib/types/filesystem.nix 只执行 mkfs.<format> <extraArgs> <device>）。
    # 这里显式补上，才能与运行时 disk-*.nix 的 /dev/disk/by-label/nixos 匹配。
    # 注意：ext4/xfs 用 -L；xfs 的标签上限 12 字符（"nixos" 远低于限制）。
    extraArgs = [ "-L" "nixos" ];
  };

  bootPart = {
    size = espSize;
    type = "EF00"; # EFI System Partition
    partlabel = "${labelPrefix}-BOOT";
    content = {
      type = "filesystem";
      format = "vfat";
      mountpoint = "/boot";
      mountOptions = [ "umask=0077" ];
      # vfat 的卷标参数是 -n（不是 -L）；与运行时 by-label/BOOT 匹配
      extraArgs = [ "-n" "BOOT" ];
    };
  };

  # plain：数据分区直接放根文件系统
  plainRootPart = {
    size = "100%";
    partlabel = "${labelPrefix}-ROOT";
    content = rootFs;
  };

  # lvm：数据分区整块作 PV，root LV 吃掉剩余空间
  # 字段名已对照 disko v1.13.0 源码确认：
  #   lib/types/lvm_pv.nix → content = { type = "lvm_pv"; vg = "<vg名>"; }
  lvmPvPart = {
    size = "100%";
    partlabel = "${labelPrefix}-PV";
    content = {
      type = "lvm_pv";
      vg = vgName;
    };
  };

  lvs = {
    # size 写 "100%"（不是 "100%FREE"）：disko 的 lvm_vg 实现见
    # lib/types/lvm_vg.nix，对含 "%" 的 size 会拼成 `${size}FREE` 并走 lvcreate -l。
    # 同时它的 priority 默认为"含 100% 的 LV 排到最后"，所以即使 swap LV 存在，
    # root 的 100% 也是在 swap 之后才创建，不会把空间吃光。
    ${lvRootName} = {
      size = "100%";
      content = rootFs;
    };
  } // lib.optionalAttrs (swapMode == "lvm") {
    # swap content 类型同样已确认：lib/types/swap.nix → type = "swap"，
    # 它会执行 mkswap + swapon；不带 "%" 的 size 走 lvcreate -L。
    ${lvSwapName} = {
      size = "${swapSize}M";
      content = { type = "swap"; };
    };
  };

  partitionedDisk = {
    inherit device;
    # BIOS + GPT：grub 依赖分区表前的 1MiB gap（disko 默认从 1MiB 起）。
    # 若真机 grub-install 报 "embedding is not possible"，再加一个
    # size = "1M"、type = "EF02" 的分区即可。
    type = "gpt";

    # Nix attrset 按字母序求值 → boot 排在 root/pv 之前（ESP = 分区 1）
    partitions =
      { root = if layout == "lvm" then lvmPvPart else plainRootPart; }
      // lib.optionalAttrs (bootMode == "efi") { boot = bootPart; };
  };
in
if encrypted then
  # LUKS2 + LVM 需要在空白 VM 上实测（含 initrd.luks.devices 的派生），
  # 未验证前直接抛错，避免装出一个进不了系统的盘。
  throw ''
    lib/disk-layout.nix: disk.encrypted 尚未在 disko 路径实现。
    目前只支持 layout = "plain" / "lvm" 且不加密；加密请用 setup-disk.sh -e。
  ''
else
  {
    disko.devices = {
      disk.main = partitionedDisk;
    } // lib.optionalAttrs (layout == "lvm") {
      lvm_vg.${vgName} = {
        type = "lvm_vg";
        inherit lvs;
      };
    };
  }
