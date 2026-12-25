{
  stdenvNoCC,
  lib,
  sources,
  gaokun3-firmware,
}:

stdenvNoCC.mkDerivation {
  pname = "gaokun3-sensors-config";
  version = "1.0.0";

  src = sources.packages;

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    (cd files/gaokun3-sensors && sha256sum -c SHA256SUMS)

    root="$out/share/gaokun3/hexagonrpcd-root"
    mkdir -p "$root"
    cp -a files/gaokun3-sensors/hexagonrpcd-root/. "$root/"
    cp -a ${gaokun3-firmware}/share/gaokun3/hexagonrpcd-root/. "$root/"

    # Verify required companion RSCS.bin and empty registry marker exist
    test -s "$root/dsp/sdsp/RSCS.bin"
    test -f "$root/sensors/registry/registry"

    install -Dm0644 files/gaokun3-sensors/99-gaokun3-sensors.rules \
      "$out/lib/udev/rules.d/99-gaokun3-sensors.rules"

    runHook postInstall
  '';

  meta = {
    description = "Qualcomm SSC sensor registry, configs, and SDSP RSCS.bin root for Huawei MateBook E Go (gaokun3)";
    platforms = lib.platforms.linux;
  };
}
