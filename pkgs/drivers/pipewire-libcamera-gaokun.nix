{
  lib,
  stdenv,
  meson,
  ninja,
  pkg-config,
  glib,
  libdrm,
  udev,
  pipewire,
  libcamera-gaokun,
  runCommand,
}:

let
  spaLibcamera = stdenv.mkDerivation {
    pname = "pipewire-spa-libcamera-gaokun";
    version = pipewire.version;

    src = pipewire.src;

    patches = [
      ./patches/0001-spa-libcamera-advertise-framerate.patch
    ];

    nativeBuildInputs = [
      meson
      ninja
      pkg-config
    ];

    buildInputs = [
      glib
      libdrm
      udev
      libcamera-gaokun
    ];

    mesonFlags = [
      "-Dauto_features=disabled"
      "-Ddbus=disabled"
      "-Dspa-plugins=enabled"
      "-Dlibcamera=enabled"
      "-Dtests=disabled"
      "-Dexamples=disabled"
      "-Dman=disabled"
      "-Ddocs=disabled"
      "-Dinstalled_tests=disabled"
      "-Dsession-managers=[]"
    ];

    buildPhase = ''
      runHook preBuild
      ninja spa/plugins/libcamera/libspa-libcamera.so
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall
      install -Dm0755 spa/plugins/libcamera/libspa-libcamera.so \
        "$out/lib/spa-0.2/libcamera/libspa-libcamera.so"
      runHook postInstall
    '';

    meta = {
      description = "PipeWire SPA libcamera plugin built against libcamera-gaokun (qcom-ife)";
      license = lib.licenses.mit;
      platforms = [ "aarch64-linux" ];
    };
  };
in
# Merged SPA plugin directory: stock prebuilt PipeWire SPA plugins plus
# Gaokun3's qcom-ife libspa-libcamera.so override (avoids rebuilding all of PipeWire).
runCommand "gaokun3-spa-plugins-${pipewire.version}" { } ''
  mkdir -p "$out/lib/spa-0.2"
  for entry in "${pipewire}"/lib/spa-0.2/*; do
    base="$(basename "$entry")"
    if [ "$base" != "libcamera" ]; then
      ln -s "$entry" "$out/lib/spa-0.2/$base"
    fi
  done
  ln -s "${spaLibcamera}/lib/spa-0.2/libcamera" "$out/lib/spa-0.2/libcamera"
''
