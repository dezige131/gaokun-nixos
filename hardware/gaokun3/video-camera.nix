{
  pkgs,
  ...
}:

{
  # Adreno 690 GPU (Freedreno / Turnip) + Qualcomm Iris stateful V4L2 VA-API backend
  hardware.graphics = {
    enable = true;
    extraPackages = [
      pkgs.qcom-va-driver
    ];
  };

  # Allow GStreamer's va plugin and VA-API apps to use Qualcomm's Iris driver
  environment.variables = {
    GST_VA_ALL_DRIVERS = "1";
    LIBVA_DRIVER_NAME = "qcom";
  };
  environment.sessionVariables = {
    GST_VA_ALL_DRIVERS = "1";
    LIBVA_DRIVER_NAME = "qcom";
  };

  # Gaokun3 hardware ISP camera stack (libcamera qcom-ife + PipeWire SPA plugin)
  environment.systemPackages = [
    pkgs.libcamera-gaokun
  ];

  environment.etc."libcamera/configuration.yaml".text = ''
    version: 1
    configuration:
      pipelines_match_list:
        - qcom-ife
        - simple
  '';

  # Point PipeWire and WirePlumber at our merged SPA plugin dir containing
  # libspa-libcamera.so built against libcamera-gaokun (qcom-ife).
  systemd.user.services.pipewire.environment.SPA_PLUGIN_DIR = "${pkgs.gaokun3-spa-plugins}/lib/spa-0.2";
  systemd.user.services.wireplumber.environment.SPA_PLUGIN_DIR = "${pkgs.gaokun3-spa-plugins}/lib/spa-0.2";
}
