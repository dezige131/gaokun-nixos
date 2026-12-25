{
  lib,
  stdenv,
  qrtr,
  xz,
  sources,
}:

stdenv.mkDerivation {
  pname = "pd-mapper";
  version = "1.2";

  src = sources.pd-mapper;

  buildInputs = [
    qrtr
    xz
  ];

  makeFlags = [
    "CC=${stdenv.cc.targetPrefix}cc"
    "prefix=${placeholder "out"}"
  ];

  meta = {
    description = "Qualcomm Protection Domain mapper service";
    homepage = "https://github.com/linux-msm/pd-mapper";
    license = lib.licenses.bsd3;
    mainProgram = "pd-mapper";
    platforms = lib.platforms.linux;
  };
}
