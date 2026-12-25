{
  pkgs,
  ...
}:

{
  services.fprintd = {
    enable = true;
    package = pkgs.fprintd-gaokun;
  };

  # Match gaokun3/packages/platform/board/fingerprint/10-gaokun.conf
  systemd.services.fprintd.serviceConfig = {
    Environment = "FP_GAOKUN3_FPCMD=/dev/gaokun3_fpcmd";
    DeviceAllow = [
      "/dev/gaokun3_fpcmd rw"
      "/dev/gpiochip4 rw"
    ];
  };
}
