{
  lib,
  libcamera,
  sources,
}:

libcamera.overrideAttrs (old: {
  pname = "libcamera-gaokun";
  version = "0.8.0-gaokun3";

  src = sources.libcamera-gaokun;

  # Build the Gaokun3 qcom-ife hardware ISP pipeline plus simple/uvcvideo,
  # matching gaokun3/packages/arch/libcamera-gaokun/PKGBUILD.
  mesonFlags = [
    "-Dauto_features=disabled"
    "-Dudev=enabled"
    "-Dpipelines=qcom-ife,simple,uvcvideo"
    "-Dipas=qcom-ife,softisp"
    "-Dcam=enabled"
    "-Dv4l2=enabled"
    "-Dgstreamer=disabled"
    "-Ddocumentation=disabled"
    "-Dtest=false"
    "-Dlc-compliance=disabled"
    "-Dqcam=disabled"
    "-Dpycamera=disabled"
    "-Dtracing=disabled"
    "-Dwerror=false"
  ];

  env = (old.env or { }) // {
    NIX_CFLAGS_COMPILE = "${old.env.NIX_CFLAGS_COMPILE or ""} -Wno-error=format-security";
  };

  meta = (old.meta or { }) // {
    description = "libcamera 0.8.0 with Huawei MateBook E Go (gaokun3) qcom-ife hardware ISP pipeline";
    homepage = "https://github.com/gaokun3/libcamera-gaokun";
  };
})
