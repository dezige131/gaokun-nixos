# Huawei MateBook E Go (gaokun3) M-Pencil userspace daemon (gk3pend).
# Source is tracked automatically via the `gaokun3-drivers` flake input
# (github:BaLuoBiYa/gaokun3-drivers).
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
    make -C stylus CC="$CC" gk3pend
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 stylus/gk3pend "$out/bin/gk3pend"
    runHook postInstall
  '';

  meta = {
    description = "Huawei MateBook E Go (gaokun3) M-Pencil active stylus daemon";
    homepage = "https://github.com/BaLuoBiYa/gaokun3-drivers";
    license = lib.licenses.gpl2Only;
    platforms = [ "aarch64-linux" ];
    mainProgram = "gk3pend";
  };
}
