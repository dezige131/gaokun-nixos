{
  pkgs,
  ...
}:

{
  hardware.enableRedistributableFirmware = true;
  hardware.firmware = [ pkgs.gaokun3-firmware ];

  # Ensure /var/lib/gaokun3/firmware/qca exists for the per-device Bluetooth NVM copy
  systemd.tmpfiles.rules = [
    "d /var/lib/gaokun3 0755 root root -"
    "d /var/lib/gaokun3/firmware 0755 root root -"
    "d /var/lib/gaokun3/firmware/qca 0755 root root -"
  ];
}
