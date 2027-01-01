# 自动探测 hypervisor 并选择对应的磁盘布局模块
#
# 探测策略（Nix 求值期，builtins 纯函数 + 内核已挂载的 /sys /dev），优先级
# DMI 标记 > 设备路径 > fallback：
#   1. DMI 明文标记 —— /sys/class/dmi/id/{sys_vendor,product_name}
#        VMware "VMware, Inc." / VirtualBox "innotek GmbH" / QEMU "QEMU"、"KVM"、"Bochs"
#   2. 设备路径交叉验证 —— DMI 可能与实际不符（有些平台桥接了 DMI）
#        /dev/vda → QEMU virtio；/dev/sda → SATA 系；/dev/nvme0n1 → NVMe
#   3. 兜底 disk-qemu.nix（chroot / 构建环境 / flake check 里 /sys /dev 不可用）
#
# 为什么不能像 qemu-guest-agent 那样靠 mkDefault + systemd 延后判断：
#   fileSystems 在求值时就必须确定 device 字符串。本模块读内核已暴露的 /sys /dev，
#   等价于「在运行时之前的最后一刻」做决定。
#
# 真实部署仍推荐用 `nixos-generate-config` 生成完整 hardware-configuration.nix，
# 它会覆盖本模块的 fileSystems 定义（后声明的模块覆盖前面的）。

{ config, lib, pkgs, ... }:

let
  # ===== 1. DMI 探测 =====
  # builtins.readFile 直接读 /sys（求值期 /sys 已挂载）
  readSafe = path:
    lib.optionalString (builtins.pathExists path) (builtins.readFile path);

  sysVendor  = readSafe "/sys/class/dmi/id/sys_vendor";
  productName = readSafe "/sys/class/dmi/id/product_name";
  boardVendor = readSafe "/sys/class/dmi/id/board_vendor";
  boardName   = readSafe "/sys/class/dmi/id/board_name";
  dmiInfo = sysVendor + productName + boardVendor + boardName;

  # ===== 2. 设备路径交叉验证 =====
  hasVda  = builtins.pathExists "/dev/vda";      # QEMU virtio-blk
  hasSda  = builtins.pathExists "/dev/sda";      # VMware SATA (vmw_pvscsi)
  hasNvme = builtins.pathExists "/dev/nvme0n1";  # VMware NVMe 控制器

  # ===== 3. DMI 关键字匹配 =====
  isVMware    = lib.any (needle: lib.hasInfix needle dmiInfo) [ "VMware" "VMware, Inc." ];
  isVirtualBox = lib.any (needle: lib.hasInfix needle dmiInfo) [ "VirtualBox" "Oracle" "innotek" ];
  # KVM 宿主机模拟 QEMU，所以 KVM guest 也会报 "QEMU"
  isQEMU      = lib.any (needle: lib.hasInfix needle dmiInfo) [ "QEMU" "KVM" "Bochs" "QEMU Virtual" ];

  # ===== 4. 选目标 disk 模块（DMI > 设备路径 > 兜底） =====
  diskPath =
    if isVMware then
      if hasNvme then ./disk-vmware-nvme.nix
      else ./disk-sata.nix
    else if isVirtualBox then
      ./disk-sata.nix           # VirtualBox 默认 SATA → /dev/sda*
    else if isQEMU || hasVda then
      ./disk-qemu.nix
    else if hasNvme then
      # 无 DMI 标记但有 NVMe —— 可能是 VMware NVMe 模式或物理 NVMe，
      # 保守选 VMware NVMe（demo VM 场景优先）
      ./disk-vmware-nvme.nix
    else if hasSda then
      ./disk-sata.nix
    else
      # 最终兜底（chroot / 构建环境 / flake check 里设备路径不可达）
      ./disk-qemu.nix;

in {
  imports = [ diskPath ];

  # ===== 构建期保险 =====
  # 根分区被解析成 vfat，说明 fileSystems 落到了本模块选出的 disk-*.nix 猜测值上，
  # 而不是真实硬件配置。setup-disk.sh 的布局是「分区1=ESP(vfat) / 分区2=root(ext4)」，
  # 把 ESP 当根时内核会用 -t ext4 去挂 vfat 分区，initrd 阶段必然失败并进 emergency
  # mode；又因为 quiet/splash 压制了日志，表现成「开机黑屏、进不去系统」。
  # 与其等重启之后才发现，不如在求值阶段就报出来。
  assertions = [{
    assertion = config.fileSystems."/".fsType != "vfat";
    message = ''
      根分区被解析成 vfat（device = ${config.fileSystems."/".device}）。
      这说明 fileSystems 用的是 disk-*.nix 的猜测值，而不是真实硬件配置。
      setup-disk.sh 建的是「分区1=ESP(vfat) / 分区2=root(ext4)」，
      拿 vfat 分区当根一定会在 initrd 阶段挂载失败并进入 emergency mode。

      修法:
        - blkid 确认 label: root 应为 ext4 + label nixos, ESP 应为 vfat + label BOOT
        - 或为本机补一份 hardware-configuration.nix（/dev/disk/by-uuid/...）
    '';
  }];
}
