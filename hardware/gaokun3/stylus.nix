{
  pkgs,
  ...
}:

{
  # Load Himax HX83121A cascade slave active pen driver (/dev/gk3_pen + m-pencil
  # power_supply) and uinput for gk3pend virtual tablet injection.
  boot.kernelModules = [
    "himax_hx83121a_pen"
    "uinput"
  ];

  environment.systemPackages = [
    pkgs.gk3pend
  ];

  services.udev.extraRules = ''
    # Auto-start gk3pend as soon as the kernel creates /dev/gk3_pen (handles
    # deferred SPI20 probe cleanly and stays dormant on older kernels).
    SUBSYSTEM=="misc", KERNEL=="gk3_pen", TAG+="systemd", ENV{SYSTEMD_WANTS}+="gk3pend.service"
    # Bind the virtual M-Pencil tablet device to the internal DSI panel so
    # multi-monitor Wayland compositors (Denial, KWin) map coordinates accurately.
    ACTION=="add|change", SUBSYSTEM=="input", ATTRS{id/vendor}=="12d1", ATTRS{id/product}=="cd54", ENV{WL_OUTPUT}="DSI-1"
  '';

  # Huawei M-Pencil (2nd/3rd gen, HPP3) active stylus daemon.
  # Wayland compositors (Denial, KDE KWin) transform INPUT_PROP_DIRECT tablet
  # coordinates automatically with output.transform (matching Himax Capacitive
  # TouchScreen), and upstream gaokun3-dev gk3pend natively emits portrait
  # coordinates. Side double-tap switches between pen and eraser (-side eraser).
  systemd.services.gk3pend = {
    description = "Huawei MateBook E Go (gaokun3) M-Pencil Stylus Daemon";
    wantedBy = [ "multi-user.target" ];
    after = [
      "systemd-modules-load.service"
      "systemd-udev-settle.service"
    ];
    unitConfig = {
      ConditionPathExists = "/dev/gk3_pen";
    };
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.gk3pend}/bin/gk3pend -side eraser";
      Restart = "always";
      RestartSec = 2;
    };
  };
}
