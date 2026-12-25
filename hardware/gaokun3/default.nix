{ lib, ... }:

{
  imports = [
    ./kernel.nix
    ./boot-el2.nix
    ./firmware.nix
    ./audio.nix
    ./bluetooth-wifi.nix
    ./sensors.nix
    ./touchscreen.nix
    ./stylus.nix
    ./video-camera.nix
    ./fingerprint.nix
    ./power.nix
  ];

  # SC8280XP has no discrete TPM2; avoid noisy pcrlock failures on boot.
  systemd.services."systemd-pcrlock-firmware-code".enable = false;
  systemd.services."systemd-pcrlock-firmware-config".enable = false;
  systemd.services."systemd-pcrlock-make-policy".enable = false;

  # Prevent systemd-backlight from writing out-of-range values to the BOE DSI
  # panel during early boot (PowerDevil manages panel brightness in Plasma).
  services.udev.extraRules = ''
    SUBSYSTEM=="backlight", KERNEL=="ae96000.dsi.0", TAG-="systemd"
  '';

  # Power & thermal profiles are configured in ./power.nix (TuneD + tuned-ppd).

  # BBRv3 congestion control (built by linux-7.4.y-gaokun-desktop flavor).
  # Drop kernel.sysrq because CONFIG_MAGIC_SYSRQ is disabled in gaokun3.config.
  boot.kernel.sysctl = {
    "kernel.sysrq" = lib.mkForce null;
    "net.core.default_qdisc" = "fq";
    "net.ipv4.tcp_congestion_control" = "bbr3";
  };
}
