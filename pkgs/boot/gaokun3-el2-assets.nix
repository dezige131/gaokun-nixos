{
  stdenvNoCC,
  lib,
  sources,
}:

stdenvNoCC.mkDerivation {
  pname = "gaokun3-el2-assets";
  version = "1.6.4-gaokun3.3-el2";

  dontUnpack = true;
  dontBuild = true;

  installPhase = ''
    runHook preInstall

    mkdir -p $out/el2 $out/visor/assets
    install -Dm0644 ${sources.slbounce} $out/el2/slbounceaa64.efi
    install -Dm0644 ${sources.qebspil} $out/el2/qebspilaa64.efi
    install -Dm0644 ${sources.tcblaunch} $out/el2/tcblaunch.exe
    install -Dm0644 ${sources.visorEfi} $out/visor/visor_aa64.efi

    tar -xf ${sources.visorAssets} -C $out/visor/assets

    cat > $out/visor/boot.conf <<'EOF'
# Visor BootManager configuration for NixOS on Huawei MateBook E Go (Gaokun3).
timeout=5
autoboot=0
show_names=1
remember_last=0
log=0
EOF

    runHook postInstall
  '';

  meta = {
    description = "EL2/KVM UEFI drivers (qebspil, slbounce, tcblaunch) and Visor BootManager assets for Huawei MateBook E Go (gaokun3)";
    platforms = lib.platforms.all;
  };
}
