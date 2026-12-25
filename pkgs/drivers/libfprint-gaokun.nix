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

  src = sources.libfprint-gaokun;

  # Include gaokun3/libfprint-gaokun PR #1 (fpcmd/focaltech-native) for
  # automatic TLMM GPIO61/62 detection of both FocalTech FTE7001 & Goodix GDIX5125.
  patches = [
    ./patches/0001-libfprint-fte7001-native.patch
  ];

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
    description = "libfprint with Huawei MateBook E Go (gaokun3) Goodix GDIX5125 fpcmd driver";
    homepage = "https://github.com/gaokun3/libfprint-gaokun";
    license = lib.licenses.lgpl21Plus;
    platforms = [ "aarch64-linux" ];
  };
}
