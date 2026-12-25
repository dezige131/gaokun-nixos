{
  pkgs,
  ...
}:

let
  patchNvm = "${pkgs.gaokun3-patch-nvm-bdaddr}/bin/gaokun3-patch-nvm-bdaddr";
in
{
  hardware.bluetooth = {
    enable = true;
    powerOnBoot = true;
  };

  # Prepare stable per-device Bluetooth BDADDR in /var/lib/gaokun3/firmware/qca/wcnhpnv21g.bin
  # before hci_uart requests QCA NVM firmware.
  boot.extraModprobeConfig = ''
    install hci_uart /bin/sh -c 'if [ -x ${patchNvm} ]; then ${patchNvm} || true; fi; exec ${pkgs.kmod}/bin/modprobe --ignore-install hci_uart "$@"' _ $CMDLINE_OPTS
  '';

  systemd.services.patch-nvm-bdaddr = {
    description = "Patch QCA Bluetooth NVM BDADDR for Huawei MateBook E Go (gaokun3)";
    wantedBy = [ "sysinit.target" ];
    # Only needs rootfs (/) mounted read-write for /var/lib/gaokun3/firmware/qca.
    # MUST NOT depend on local-fs.target, which waits for /boot -> udev coldplug
    # (that would deadlock against Before=systemd-udev-trigger.service).
    after = [ "systemd-remount-fs.service" ];
    before = [
      "bluetooth.service"
      "systemd-udev-trigger.service"
    ];
    unitConfig.DefaultDependencies = false;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = patchNvm;
      RemainAfterExit = true;
    };
  };

  # On SC8280XP DT boot, ath11k_pci generates a random MAC every cold boot.
  # Assign a deterministic per-SSID MAC derived from /etc/machine-id.
  networking.networkmanager.settings = {
    "connection-gaokun3-wifi" = {
      "match-device" = "driver:ath11k_pci";
      "wifi.cloned-mac-address" = "stable";
    };
  };
}
