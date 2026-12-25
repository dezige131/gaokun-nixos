# Huawei MateBook E Go (gaokun3) M-Pencil userspace daemon (gk3pend).
# Source is tracked automatically via the `gaokun3-drivers` flake input
# (github:gaokun3-dev/android_device_huawei_gaokun3/lineage-24.0), which
# includes the Windows MCU handshake/time/0x65/0x7E01 packets required by
# M-Pencil 3rd gen (CD54S).
{
  lib,
  stdenv,
  sources,
}:

stdenv.mkDerivation {
  pname = "gk3pend";
  version = "0-unstable";

  src = sources.gaokun3-drivers;

  buildPhase = ''
    runHook preBuild
    "$CC" -O2 -Wall -Istylus stylus/gk3pend.c -o gk3pend -lm
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 gk3pend "$out/bin/gk3pend"
    runHook postInstall
  '';

  meta = {
    description = "Huawei MateBook E Go (gaokun3) M-Pencil active stylus daemon";
    homepage = "https://github.com/gaokun3-dev/android_device_huawei_gaokun3";
    license = lib.licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
    mainProgram = "gk3pend";
  };
}
