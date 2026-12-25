# Optional Gaokun3-tuned Mesa build incorporating the 11 Freedreno/Turnip a6xx
# patches from https://github.com/gaokun3-dev/mesa (branch mesa-26.3.3-gaokun3):
#   - tu: Allow preemption on a6xx and expose realtime queue priority (Adreno 690)
#   - tu: Handle NV12 and P010 plane formats in 2D path
#   - freedreno/fdl: P010, R8G8, R10X6 UBWC layout fixes
#   - ir3: Write zero for undefined phi sources
#   - vulkan/tu: Clamp/pad dynamic descriptor offsets, binary semaphore wait fix,
#                tu_dont_care_as_store (Genshin Impact)
#
# Applied only to `hardware.graphics.package` so KDE/Qt6/Wayland do NOT rebuild!
{
  pkgs,
}:

(pkgs.mesa.override {
  # Build only Adreno (freedreno) + software/virtio fallbacks for fast ARM64 builds
  galliumDrivers = [
    "freedreno"
    "llvmpipe"
    "virgl"
    "zink"
  ];
  vulkanDrivers = [
    "freedreno"
    "swrast"
  ];
}).overrideAttrs
  (old: {
    pname = "mesa-gaokun3";
    patches = (old.patches or [ ]) ++ [
      ./mesa-gaokun3-tu.patch
    ];
  })
