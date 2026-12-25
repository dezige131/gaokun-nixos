{
  pkgs,
  ...
}:

{
  environment.systemPackages = [
    pkgs.qrtr
    pkgs.hexagonrpc-gaokun
  ];

  # Dedicated unprivileged user/group for FastRPC / hexagonrpcd
  users.groups.fastrpc = { };
  users.users.fastrpc = {
    isSystemUser = true;
    group = "fastrpc";
    description = "Hexagon DSP FastRPC daemon";
  };

  services.udev.extraRules = ''
    SUBSYSTEM=="misc", KERNEL=="fastrpc-*", OWNER="fastrpc", GROUP="fastrpc", MODE="0660"
    # Enable Qualcomm SSC accelerometer on SC8280XP SDSP with Gaokun3 axis mount matrix.
    # Raw SSC reports Android coordinates (+X=camera/native-right, +Y=native-top, +Z=out-of-screen);
    # rotating 180° around Z aligns it with iio-sensor-proxy orientation.c so normal landscape
    # reports right-up (Rotate270), upright portrait reports normal (0°), and face-up reports +Z.
    SUBSYSTEM=="misc", KERNEL=="fastrpc-sdsp*", ENV{IIO_SENSOR_PROXY_TYPE}+="ssc-accel", ENV{ACCEL_MOUNT_MATRIX}="-1, 0, 0; 0, -1, 0; 0, 0, 1"
  '';

  # NOTE: Linux 7.4 builds CONFIG_QCOM_PD_MAPPER=m (qcom_pd_mapper, with
  # built-in sc8280xp_domains), replacing the deprecated userspace pd-mapper
  # daemon. Do not start userspace pd-mapper.service alongside qcom_pd_mapper.

  # Qualcomm IPC Router nameservice
  systemd.services.qrtr-ns = {
    description = "Qualcomm IPC Router nameservice";
    wantedBy = [ "multi-user.target" ];
    before = [ "hexagonrpcd.service" ];
    serviceConfig = {
      ExecStart = "${pkgs.qrtr}/bin/qrtr-ns -f 1";
      Restart = "always";
      RestartSec = 2;
    };
  };

  # Hexagon DSP FastRPC file server (serves gaokun3 sensor configs, registry, and RSCS.bin)
  systemd.services.hexagonrpcd = {
    description = "Hexagon DSP FastRPC file server (gaokun3 SDSP)";
    wantedBy = [ "multi-user.target" ];
    after = [
      "local-fs.target"
      "qrtr-ns.service"
    ];
    before = [ "iio-sensor-proxy.service" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.hexagonrpc-gaokun}/bin/hexagonrpcd -f /dev/fastrpc-sdsp -d sdsp -s -R ${pkgs.gaokun3-sensors-config}/share/gaokun3/hexagonrpcd-root";
      Restart = "on-failure";
      RestartSec = "5s";
      User = "fastrpc";
      Group = "fastrpc";
    };
  };

  # iio-sensor-proxy linked against gaokun3-patched libssc (continuous ALS + SLPI retry)
  hardware.sensor.iio = {
    enable = true;
    package = pkgs.iio-sensor-proxy-gaokun;
  };
}
