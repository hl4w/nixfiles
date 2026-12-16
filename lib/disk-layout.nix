# 从 disk.* 选项值生成 disko 声明（纯函数，不依赖 NixOS 求值）
#
# 为什么必须与 modules/hardware/disk-layout.nix 分开：
#   diskoConfigurations.<host> 由 disko CLI 用自己的模块系统求值，
#   那里不存在 options.disk.*；所以这里只吃"已求值好的普通 attrset"。
#
# 分区名用 by-partlabel 语义（名字绑定，不依赖分区序号，也不依赖 mkfs 卷标）：
#   EFI  → <prefix>-BOOT(ESP) + <prefix>-ROOT
#   BIOS → 仅 <prefix>-ROOT（grub 装到整盘 MBR）
{ lib }:
{
  device,
  espSize,
  rootFsType,
  bootMode,
  labelPrefix,
  ...
}:
let
  rootPart = {
    size = "100%";
    partlabel = "${labelPrefix}-ROOT";
    content = {
      type = "filesystem";
      format = rootFsType;
      mountpoint = "/";
      # disko 的 filesystem 类型没有 label 选项，mkfs 也不会自动打卷标
      # （lib/types/filesystem.nix 只执行 mkfs.<format> <extraArgs> <device>）。
      # 这里显式补上，才能与运行时 disk-*.nix 的 /dev/disk/by-label/nixos 匹配。
      # 注意：ext4/xfs 用 -L；xfs 的标签上限 12 字符（"nixos" 远低于限制）。
      extraArgs = [ "-L" "nixos" ];
    };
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
in
{
  disko.devices.disk.main = {
    inherit device;
    # BIOS + GPT：grub 依赖分区表前的 1MiB gap（disko 默认从 1MiB 起）。
    # 若真机 grub-install 报 "embedding is not possible"，再加一个
    # size = "1M"、type = "EF02" 的分区即可。
    type = "gpt";

    # Nix attrset 按字母序求值 → boot 排在 root 之前（ESP = 分区 1）
    partitions =
      { root = rootPart; }
      // lib.optionalAttrs (bootMode == "efi") { boot = bootPart; };
  };
}
