# Upstream sources for Huawei MateBook E Go 2022/2023 (gaokun3 / SC8280XP).
#
# Actively tracked kernel and userspace driver repos (`gaokun3-linux` dev branch,
# `libfprint-gaokun-src`, and `gaokun3-drivers`) are supplied via flake inputs so
# `nix flake update` tracks upstream updates automatically via `flake.lock`.
# Static firmware blobs, UEFI binaries, and release tarballs use fixed-output
# fetchurl with verified SHA256 hashes.
{
  fetchurl,
  gaokun3-linux,
  libfprint-gaokun-src,
  gaokun3-drivers,
}:

{
  # Official gaokun3/linux dev branch (tracked by flake input `gaokun3-linux`)
  linux = gaokun3-linux;

  # Official gaokun3/libfprint-gaokun (Goodix GDIX5125 + FocalTech FTE7001,
  # tracked by flake input `libfprint-gaokun-src`)
  libfprint-gaokun = libfprint-gaokun-src;

  # Official upstream M-Pencil gk3pend daemon from gaokun3-dev Android device tree
  # (tracked by flake input `gaokun3-drivers`)
  inherit gaokun3-drivers;

  # Device firmware and SDSP companion RSCS.bin (gaokun3/firmware)
  firmware = fetchurl {
    name = "gaokun3-firmware.tar.gz";
    url = "https://github.com/gaokun3/firmware/archive/922f5fb76687908e2971b4c8880ee4becad9c03e.tar.gz";
    sha256 = "dba617e4db60c22d449e7a796eb75574314cbc646858d6faeeb6351f41f79d84";
  };

  # Board configs, ALSA UCM, Bluetooth BDADDR patcher, sensor configs, and userspace patches
  packages = fetchurl {
    name = "gaokun3-packages.tar.gz";
    url = "https://github.com/gaokun3/packages/archive/61a4a1ef450975eeb9c414cdfc835ee3cf5b2cdf.tar.gz";
    sha256 = "55ccdff236978b458f2d89955172e5d42f90102259c864eb3fabd328532e4cb9";
  };

  # EL2 Secure Launch UEFI driver (TravMurav/slbounce v5)
  slbounce = fetchurl {
    name = "slbounceaa64.efi";
    url = "https://github.com/TravMurav/slbounce/releases/download/v5/slbounce.efi";
    sha256 = "96c89a06a139b9e39cef9f52896a1a2c8cd5437d0feeefb2a5c7ea5b35614e17";
  };

  # Qualcomm ExitBootServices PIL UEFI driver (stephan-gh/qebspil v1)
  qebspil = fetchurl {
    name = "qebspilaa64.efi";
    url = "https://github.com/stephan-gh/qebspil/releases/download/v1/qebspilaa64.efi";
    sha256 = "9bd7ca48d03c38a8acb6e35b6449af60959e45ef570863adc7b930c5680b0968";
  };

  # Microsoft-signed Windows ARM64 tcblaunch.exe payload for slbounce
  tcblaunch = fetchurl {
    name = "tcblaunch.exe";
    url = "https://raw.githubusercontent.com/gaokun3/packages/61a4a1ef450975eeb9c414cdfc835ee3cf5b2cdf/platform/el2/tcblaunch.exe";
    sha256 = "20679a1586d0211d1ff98730194bd53bbd10b7c844f3b6b3c6b404011b033b28";
  };

  # Gaokun3-adapted Visor graphical UEFI boot manager (v1.6.4-gaokun3.3)
  visorEfi = fetchurl {
    name = "visor_aa64.efi";
    url = "https://github.com/gaokun3/Visor-BootManager/releases/download/v1.6.4-gaokun3.3/visor_aa64.efi";
    sha256 = "6ea5b64740d3a04325557c82dcc62baadedb4432b4495371b1af6ca603df25b7";
  };

  visorAssets = fetchurl {
    name = "visor-esp-assets.tar";
    url = "https://github.com/gaokun3/Visor-BootManager/releases/download/v1.6.4-gaokun3.3/visor-esp-assets.tar";
    sha256 = "c1e4e80fe041a74b9c79be172aa2c6442a6c098363f2e7c5da0c976b2688b604";
  };

  # Userspace hardware enablement sources
  hexagonrpc = fetchurl {
    name = "hexagonrpc-0.5.0.tar.gz";
    url = "https://github.com/linux-msm/hexagonrpc/archive/refs/tags/v0.5.0.tar.gz";
    sha256 = "2173985932ab68d8ac593f9954357123bdbbbe9ba5f1b17a098d9cbcec22c5d5";
  };

  libssc = fetchurl {
    name = "libssc-0.4.4.tar.gz";
    url = "https://deb.debian.org/debian/pool/main/libs/libssc/libssc_0.4.4.orig.tar.gz";
    sha256 = "716d6bd6b34d2d753060c6b54c9a87e34fae75b724c763bf9ef487efa3621587";
  };

  pd-mapper = fetchurl {
    name = "pd-mapper-1.2.tar.gz";
    url = "https://github.com/linux-msm/pd-mapper/archive/refs/tags/v1.2.tar.gz";
    sha256 = "b9d156d0752d61699c279759900a7157162ea2156dca1ad275311cf9fe34ce5f";
  };

  qrtr = fetchurl {
    name = "qrtr-1.2.tar.gz";
    url = "https://github.com/linux-msm/qrtr/archive/refs/tags/v1.2.tar.gz";
    sha256 = "7a82bf80246fe71287b13c66c0466208822e8337fcd4aaf302eee6c5fcb48a52";
  };

  qcom-va-driver = fetchurl {
    name = "qcom-va-driver-1.2.0.tar.gz";
    url = "https://github.com/radxa-pkg/qcom-va-driver/archive/refs/tags/v1.2.0.tar.gz";
    sha256 = "9b0f42205e58bb2d68647da79eca999c21f96690f19609c8d47dfd418e695fc0";
  };

  libcamera-gaokun = fetchurl {
    name = "libcamera-gaokun.tar.gz";
    url = "https://github.com/gaokun3/libcamera-gaokun/archive/refs/heads/v0.8.0-gaokun3.tar.gz";
    sha256 = "53720ec98fa2c0e7b1275b96bd5b82986fd2d0c896114a7ceed419cef50630ec";
  };
}
