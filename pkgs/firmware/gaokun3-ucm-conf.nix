{
  stdenvNoCC,
  lib,
  alsa-ucm-conf,
  sources,
}:

stdenvNoCC.mkDerivation {
  pname = "gaokun3-ucm-conf";
  version = "${alsa-ucm-conf.version}-gaokun3";

  src = sources.packages;

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/alsa/ucm2"
    cp -a "${alsa-ucm-conf}/share/alsa/ucm2/." "$out/share/alsa/ucm2/"
    chmod -R u+w "$out/share/alsa/ucm2"

    mkdir -p "$out/share/alsa/ucm2/Qualcomm/sc8280xp" \
             "$out/share/alsa/ucm2/conf.d/sc8280xp"

    install -Dm0644 platform/board/audio/HUAWEI-Gaokun3.conf \
      "$out/share/alsa/ucm2/Qualcomm/sc8280xp/HUAWEI-Gaokun3.conf"
    install -Dm0644 platform/board/audio/HUAWEI-Gaokun3-HiFi.conf \
      "$out/share/alsa/ucm2/Qualcomm/sc8280xp/HUAWEI-Gaokun3-HiFi.conf"
    install -Dm0644 platform/board/audio/sc8280xp.conf \
      "$out/share/alsa/ucm2/Qualcomm/sc8280xp/sc8280xp.conf"

    # Provide both DMI-dispatched sc8280xp.conf and direct card-name alias
    ln -sfn ../../Qualcomm/sc8280xp/sc8280xp.conf \
      "$out/share/alsa/ucm2/conf.d/sc8280xp/sc8280xp.conf"
    ln -sfn ../../Qualcomm/sc8280xp/HUAWEI-Gaokun3.conf \
      "$out/share/alsa/ucm2/conf.d/sc8280xp/SC8280XP-HUAWEI-GAOKUN3.conf"
    ln -sfn ../../Qualcomm/sc8280xp/HUAWEI-Gaokun3.conf \
      "$out/share/alsa/ucm2/conf.d/sc8280xp/HUAWEI-Gaokun3.conf"

    runHook postInstall
  '';

  meta = {
    description = "ALSA UCM2 profiles with Huawei MateBook E Go (gaokun3) speaker, headphone, DP audio, and DMIC support";
    platforms = lib.platforms.linux;
  };
}
