# Prebuilt aarch64 Denial native GPUI apps (Files, Gallery, Camera).
# Package versions, filenames, and verified SHA256 hashes are read purely from
# the `denial-phone-aarch64-db` flake input — run `nix flake update` to track
# new releases automatically.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  libarchive,
  patchelf,
  ffmpeg,
  fontconfig,
  libdrm,
  libgcc,
  libglvnd,
  libxkbcommon,
  mesa,
  pipewire,
  v4l-utils,
  vulkan-loader,
  wayland,
  denialPhoneDb,
  withFiles ? true,
  withGallery ? true,
  withCamera ? true,
}:

let
  parsePacmanDb = import ./parse-pacman-db.nix;
  db = parsePacmanDb lib denialPhoneDb;

  repoBase = "https://packages.denialwm.org/phone/aarch64";

  fetchFromDb =
    pkgName:
    let
      entry = db.${pkgName} or (throw "denial-phone-aarch64-db missing package '${pkgName}'");
    in
    fetchurl {
      name = builtins.replaceStrings [ ":" ] [ "." ] entry.filename;
      url = "${repoBase}/${builtins.replaceStrings [ ":" ] [ "%3A" ] entry.filename}";
      inherit (entry) sha256;
    };

  selectedNames =
    lib.optional withFiles "denial-app-files"
    ++ lib.optional withGallery "denial-app-gallery"
    ++ lib.optional withCamera "denial-app-camera";

  version =
    let
      refName =
        if selectedNames != [ ] then builtins.head selectedNames else "denial-app-files";
    in
    builtins.replaceStrings [ ":" ] [ "." ] db.${refName}.version;

  dlopenLibraryPath = lib.makeLibraryPath (
    [
      fontconfig
      libglvnd
      libxkbcommon
      mesa
      vulkan-loader
      wayland
    ]
    ++ lib.optional withGallery libdrm
  );
in
stdenv.mkDerivation {
  pname = "denial-apps";
  inherit version;

  srcs = map fetchFromDb selectedNames;

  nativeBuildInputs = [
    libarchive
    autoPatchelfHook
    patchelf
  ];

  buildInputs = [
    libgcc
    libxkbcommon
  ]
  ++ lib.optionals withGallery [
    ffmpeg.lib
    pipewire
  ];

  runtimeDependencies = [
    fontconfig
    libglvnd
    libxkbcommon
    mesa
    vulkan-loader
    wayland
  ]
  ++ lib.optional withGallery libdrm;

  dontUnpack = true;
  dontStrip = true;
  dontPatchELF = true;
  dontPatchShebangs = true;
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" "$out/lib/denial-apps" "$out/share"
    for archive in $srcs; do
      bsdtar -xf "$archive" -C "$out" --strip-components=1 usr
    done

    # Wrap Camera to clear any stale `msm_csid0:4 -> msm_vfe0_pix:0` link left
    # behind after libcamera's qcom-ife pipeline (e.g. Droidloom Android camera)
    # closes; if another app is actively streaming, media-ctl returns EBUSY
    # harmlessly without interrupting it.
    if [ -x "$out/lib/denial-apps/camera" ]; then
      mv "$out/lib/denial-apps/camera" "$out/lib/denial-apps/.camera-unwrapped"
      cat > "$out/lib/denial-apps/camera" <<EOF
#!${stdenv.shell}
${v4l-utils}/bin/media-ctl -d /dev/media0 -l '"msm_csid0":4->"msm_vfe0_pix":0[0]' 2>/dev/null || true
exec "$out/lib/denial-apps/.camera-unwrapped" "\$@"
EOF
      chmod 0755 "$out/lib/denial-apps/camera"
    fi

    for desktop in "$out/share/applications"/org.denialwm.*.desktop; do
      [ -f "$desktop" ] || continue
      substituteInPlace "$desktop" \
        --replace-fail '/usr/lib/denial-apps/' "$out/lib/denial-apps/"
    done

    # Add zh_CN display name for Camera to match Files (文件) and Gallery (图库)
    cam_desktop="$out/share/applications/org.denialwm.Camera.desktop"
    if [ -f "$cam_desktop" ] && ! grep -q '^Name\[zh_CN\]=' "$cam_desktop"; then
      substituteInPlace "$cam_desktop" \
        --replace-fail 'Name=Camera' $'Name=Camera\nName[zh_CN]=相机'
    fi

    for app in files gallery camera; do
      if [ -x "$out/lib/denial-apps/$app" ]; then
        ln -s "../lib/denial-apps/$app" "$out/bin/denial-$app"
      fi
    done

    runHook postInstall
  '';

  postFixup = ''
    if [ -d "$out/lib/denial-apps" ]; then
      autoPatchelf "$out/lib/denial-apps"
      for bin in "$out/lib/denial-apps"/* "$out/lib/denial-apps"/.camera-unwrapped; do
        if [ -f "$bin" ] && [ ! -L "$bin" ] && head -c 4 "$bin" | grep -q $'\x7fELF'; then
          patchelf --add-rpath "${dlopenLibraryPath}" "$bin"
        fi
      done
    fi
  '';

  meta = with lib; {
    description = "Denial native GPUI apps (Files, Gallery, Camera) (aarch64 prebuilt)";
    homepage = "https://github.com/denialwm/denial-apps";
    license = with licenses; [
      gpl3Plus
      cc-by-sa-40
      asl20
    ];
    platforms = [ "aarch64-linux" ];
  };
}
