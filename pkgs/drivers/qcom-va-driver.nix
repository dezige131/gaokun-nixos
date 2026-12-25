{
  lib,
  stdenv,
  meson,
  ninja,
  pkg-config,
  libva,
  libdrm,
  libgbm,
  libglvnd,
  mesa,
  vulkan-headers,
  vulkan-loader,
  glslang,
  sources,
}:

stdenv.mkDerivation {
  pname = "qcom-va-driver";
  version = "1.2.0";

  src = sources.qcom-va-driver;

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    glslang
  ];

  buildInputs = [
    libva
    libdrm
    libgbm
    libglvnd
    mesa
    vulkan-headers
    vulkan-loader
  ];

  mesonFlags = [
    "-Dcdsp_vpp=disabled"
    "-Dgpu_copy=enabled"
    "-Dvulkan_vpp=enabled"
    "-Dtests=false"
  ];

  meta = {
    description = "VA-API backend for Qualcomm Iris stateful V4L2 video codec";
    homepage = "https://github.com/radxa-pkg/qcom-va-driver";
    license = lib.licenses.mit;
    platforms = [ "aarch64-linux" ];
  };
}
