{
  lib,
  stdenv,
  meson,
  ninja,
  pkg-config,
  glib,
  libgudev,
  gusb,
  nss,
  openssl,
  pixman,
  python3,
  sources,
}:

stdenv.mkDerivation {
  pname = "libfprint-gaokun";
  version = "1.94.10-gaokun3";

  # Tracks official github:gaokun3/libfprint-gaokun/v1.94.10-gaokun3 (includes
  # native TLMM GPIO61/62 detection for both FocalTech FTE7001 and Goodix GDIX5125).
  src = sources.libfprint-gaokun;

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    python3
  ];

  buildInputs = [
    glib
    libgudev
    gusb
    nss
    openssl
    pixman
  ];

  mesonFlags = [
    "-Ddrivers=gaokun3_fpcmd"
    "-Dintrospection=false"
    "-Ddoc=false"
    "-Dgtk-examples=false"
    "-Dinstalled-tests=false"
    "-Dudev_rules=disabled"
    "-Dudev_hwdb=disabled"
  ];

  meta = {
    description = "libfprint with Huawei MateBook E Go (gaokun3) Goodix GDIX5125 and FocalTech FTE7001 fpcmd driver";
    homepage = "https://github.com/gaokun3/libfprint-gaokun";
    license = lib.licenses.lgpl21Plus;
    platforms = [ "aarch64-linux" ];
  };
}
