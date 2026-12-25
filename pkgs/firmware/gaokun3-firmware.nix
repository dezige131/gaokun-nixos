{
  stdenvNoCC,
  lib,
  sources,
}:

stdenvNoCC.mkDerivation {
  pname = "gaokun3-firmware";
  version = "2026-12-12";

  src = sources.firmware;

  dontBuild = true;
  dontFixup = true;

  installPhase = ''
    runHook preInstall

    (cd firmware && sha256sum -c SHA256SUMS)
    (cd companion && sha256sum -c SHA256SUMS)

    fw="$out/lib/firmware"
    mkdir -p "$fw/qcom" "$out/share/gaokun3/firmware-esp/firmware/qcom/sc8280xp/HUAWEI/gaokun3"

    cp -a firmware/ath11k "$fw/"
    # Expand ath11k/WCN6855/hw2.1 symlink into a real directory so NixOS
    # hardware.firmware buildEnv merges cleanly with linux-firmware's hw2.1/
    # directory and gaokun3's uncompressed files take precedence over .zst.
    if [ -L "$fw/ath11k/WCN6855/hw2.1" ]; then
      rm -f "$fw/ath11k/WCN6855/hw2.1"
      cp -a "$fw/ath11k/WCN6855/hw2.0" "$fw/ath11k/WCN6855/hw2.1"
    fi
    cp -a firmware/qca "$fw/"
    cp -a firmware/qcom/a660_sqe.fw firmware/qcom/a660_gmu.bin "$fw/qcom/"
    cp -a firmware/qcom/sc8280xp "$fw/qcom/"
    cp -a firmware/fingerpr.mbn firmware/gaokun3-goodix-cfg.bin "$fw/"

    # On NixOS /nix/store is read-only; keep the pristine Bluetooth QCA NVM
    # template as .orig and point wcnhpnv21g.bin at the mutable per-device
    # BDADDR-patched copy prepared at boot by patch-nvm-bdaddr.service.
    mv "$fw/qca/wcnhpnv21g.bin" "$fw/qca/wcnhpnv21g.bin.orig"
    ln -s /var/lib/gaokun3/firmware/qca/wcnhpnv21g.bin "$fw/qca/wcnhpnv21g.bin"

    # Also keep a copy of the 3 DSP firmware images for qebspil on the ESP.
    for dsp in qcadsp8280.mbn qccdsp8280.mbn qcslpi8280.mbn; do
      cp -a "firmware/qcom/sc8280xp/HUAWEI/gaokun3/$dsp" \
        "$out/share/gaokun3/firmware-esp/firmware/qcom/sc8280xp/HUAWEI/gaokun3/"
    done

    # Companion SDSP file used by hexagonrpcd
    mkdir -p "$out/share/gaokun3"
    cp -a companion/hexagonrpcd-root "$out/share/gaokun3/"

    runHook postInstall
  '';

  # Keep gaokun3 firmware uncompressed so:
  # 1. pd-mapper can parse .jsn files (it does not support .jsn.zst),
  # 2. Linux request_firmware() prefers uncompressed files over linux-firmware's .zst copies,
  # 3. qca/wcnhpnv21g.bin symlink to /var/lib/gaokun3/firmware/qca/wcnhpnv21g.bin stays intact.
  passthru.compressFirmware = false;

  meta = {
    description = "Device firmware and DSP companion blobs for Huawei MateBook E Go (gaokun3 / SC8280XP)";
    # Override generic files from linux-firmware in NixOS hardware.firmware buildEnv
    priority = 1;
    platforms = lib.platforms.linux;
  };
}
