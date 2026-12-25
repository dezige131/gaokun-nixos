{
  gaokun3-linux,
  libfprint-gaokun-src,
  gaokun3-drivers,
}:
final: prev:
let
  gaokun3Sources = prev.callPackage ./sources.nix {
    inherit gaokun3-linux libfprint-gaokun-src gaokun3-drivers;
  };
in
{
  inherit gaokun3Sources;

  # Boot / EL2 UEFI chain (slbounce, qebspil, tcblaunch, Visor)
  gaokun3-el2-assets = prev.callPackage ./boot/gaokun3-el2-assets.nix {
    sources = gaokun3Sources;
  };

  # Firmware & board configuration assets
  gaokun3-firmware = prev.callPackage ./firmware/gaokun3-firmware.nix {
    sources = gaokun3Sources;
  };

  gaokun3-sensors-config = prev.callPackage ./firmware/gaokun3-sensors-config.nix {
    sources = gaokun3Sources;
    inherit (final) gaokun3-firmware;
  };

  gaokun3-ucm-conf = prev.callPackage ./firmware/gaokun3-ucm-conf.nix {
    sources = gaokun3Sources;
  };

  gaokun3-patch-nvm-bdaddr = prev.callPackage ./firmware/patch-nvm-bdaddr.nix {
    sources = gaokun3Sources;
    inherit (final) gaokun3-firmware;
  };

  # Userspace hardware drivers & patched libraries
  pd-mapper = prev.callPackage ./drivers/pd-mapper.nix {
    sources = gaokun3Sources;
  };

  hexagonrpc-gaokun = prev.callPackage ./drivers/hexagonrpc-gaokun.nix {
    sources = gaokun3Sources;
  };

  libssc-gaokun = prev.callPackage ./drivers/libssc-gaokun.nix {
    sources = gaokun3Sources;
  };

  iio-sensor-proxy-gaokun =
    (prev.iio-sensor-proxy.override {
      libssc = final.libssc-gaokun;
    }).overrideAttrs
      (old: {
        patches = (old.patches or [ ]) ++ [
          ./drivers/patches/0001-iio-sensor-proxy-enable-early-claimed-sensors.patch
        ];
      });

  gk3pend = prev.callPackage ./drivers/gk3pend.nix {
    sources = gaokun3Sources;
  };

  qcom-va-driver = prev.callPackage ./drivers/qcom-va-driver.nix {
    sources = gaokun3Sources;
  };

  libfprint-gaokun = prev.callPackage ./drivers/libfprint-gaokun.nix {
    sources = gaokun3Sources;
  };

  fprintd-gaokun = prev.fprintd.override {
    libfprint = final.libfprint-gaokun;
  };

  libcamera-gaokun = prev.callPackage ./drivers/libcamera-gaokun.nix {
    sources = gaokun3Sources;
  };

  gaokun3-spa-plugins = prev.callPackage ./drivers/pipewire-libcamera-gaokun.nix {
    inherit (final) libcamera-gaokun;
  };

  # Graphical installer (Live USB only)
  calamares-gaokun3 = prev.callPackage ./installer/calamares-gaokun3.nix { };

  # Linux Gaokun3 EL2/KVM kernel (tracks github:gaokun3/linux/dev)
  linux_gaokun3 = prev.callPackage ./kernel {
    sources = gaokun3Sources;
  };

  linuxPackages_gaokun3 = prev.linuxPackagesFor final.linux_gaokun3;
}
