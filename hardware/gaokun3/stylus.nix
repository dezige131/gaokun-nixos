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

  # Temporary workaround until gaokun3/linux merges PR #3 (dropping GPIO 39 from
  # sc8280xp_pdc_map, matching b42a4ad760 for GPIO 175):
  # When cpu0 enters state1 (cpu-sleep-0-0 / little-rail-power-collapse), PDC-mapped
  # GPIO 39 (himax-hx83121a-pen) drops ~90% of its 240 Hz interrupts under compositors
  # using IORING_ENTER_NO_IOWAIT (such as Denial >= 0.7.16 on Linux >= 6.15), causing
  # mid-stroke stylus dropouts and watchdog re-inits. Keep cpu0 in WFI while awake
  # (cpu1..7 still power-collapse normally) and re-enable cpu0/state1 during s2idle
  # suspend so sleep power draw stays unaffected.
  systemd.tmpfiles.rules = [
    "w /sys/devices/system/cpu/cpu0/cpuidle/state1/disable - - - - 1"
  ];

  environment.etc."systemd/system-sleep/gaokun3-pen-cpuidle" = {
    mode = "0755";
    text = ''
      #!${pkgs.runtimeShell}
      STATE1="/sys/devices/system/cpu/cpu0/cpuidle/state1/disable"
      [ -w "$STATE1" ] || exit 0
      case "$1" in
        pre)  printf '0\n' > "$STATE1" ;;
        post) printf '1\n' > "$STATE1" ;;
      esac
    '';
  };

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
