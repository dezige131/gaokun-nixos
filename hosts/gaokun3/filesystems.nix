{
  lib,
  ...
}:

let
  hasLocalInstall = builtins.pathExists ./local-install.nix;
in
{
  # Default label-based mounts for standalone USB / Live images.
  # When installed to internal NVMe via Calamares, local-install.nix imports
  # hardware-configuration.nix with exact partition UUIDs instead.
  fileSystems."/" = lib.mkIf (!hasLocalInstall) {
    device = "/dev/disk/by-label/NIXOS_ROOT";
    fsType = "ext4";
    options = [
      "noatime"
      "commit=60"
      "errors=remount-ro"
    ];
  };

  fileSystems."/boot" = lib.mkIf (!hasLocalInstall) {
    device = "/dev/disk/by-label/EFI";
    fsType = "vfat";
    neededForBoot = true;
    options = [
      "fmask=0077"
      "dmask=0077"
      "defaults"
      "nofail"
      "x-systemd.device-timeout=60s"
    ];
  };

  # On Live USB images only, keep /home/nixos and /var/cache in RAM (tmpfs).
  # Eliminates hundreds of megabytes of slow write-through USB 2.0 writes
  # (Mesa shaders, Qt6 QML cache, KWin/KSyCoCa, fcitx5) during desktop startup.
  # Automatically disabled after installing to NVMe (hasLocalInstall = true).
  fileSystems."/home/nixos" = lib.mkIf (!hasLocalInstall) {
    device = "tmpfs";
    fsType = "tmpfs";
    options = [
      "mode=0700"
      "uid=1000"
      "gid=100"
      "size=4G"
    ];
  };

  fileSystems."/var/cache" = lib.mkIf (!hasLocalInstall) {
    device = "tmpfs";
    fsType = "tmpfs";
    options = [
      "mode=0755"
      "size=1G"
    ];
  };

  # Keep /tmp in RAM for speed and lower flash wear
  boot.tmp.useTmpfs = lib.mkDefault true;

  # Never run slow growpart/resize2fs on USB Live media (was stalling first boot
  # for ~47s with 180+ MiB of write-through ext4 metadata writes).
  boot.growPartition = lib.mkDefault false;

  # Fast compressed RAM swap using zstd (enabled in gaokun3_defconfig)
  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 50;
  };
}
