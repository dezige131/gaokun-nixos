# Prebuilt aarch64 Droidloom Android-in-Wayland runtime + Android base/system images + optional GApps & GUI.
# Package versions, filenames, and verified SHA256 hashes are read purely from the
# `droidloom-aarch64-db` flake input — run `nix flake update` to track new releases!
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  coreutils,
  fontconfig,
  libarchive,
  libdrm,
  libgbm,
  libgcc,
  libglvnd,
  libxkbcommon,
  pam,
  patchelf,
  pipewire,
  systemd,
  vulkan-loader,
  wayland,
  droidloomDb,
  gapps ? false,
  withGui ? true,
}:

let
  parsePacmanDb = import ./parse-pacman-db.nix;
  db = parsePacmanDb lib droidloomDb;

  pkgBaseUrl = "https://github.com/denialwm/droidloom/releases/download/packages";

  fetchFromDb =
    pkgName:
    let
      entry = db.${pkgName} or (throw "droidloom-aarch64-db missing package '${pkgName}'");
    in
    fetchurl {
      name = builtins.replaceStrings [ ":" ] [ "." ] entry.filename;
      url = "${pkgBaseUrl}/${builtins.replaceStrings [ ":" ] [ "%3A" ] entry.filename}";
      inherit (entry) sha256;
    };

  # Large Android base images (~903 MiB) live in their own derivation so updates
  # to droidloom-runtime / droidloom-image do not re-unpack or duplicate them.
  base = stdenv.mkDerivation {
    pname = "droidloom-base";
    version = builtins.replaceStrings [ ":" ] [ "." ] db."droidloom-base".version;
    src = fetchFromDb "droidloom-base";
    nativeBuildInputs = [ libarchive ];
    dontUnpack = true;
    dontFixup = true;
    installPhase = ''
      mkdir -p "$out"
      bsdtar -xf "$src" -C "$out" --strip-components=1 usr
    '';
  };

  dlopenLibraryPath = lib.makeLibraryPath [
    vulkan-loader
    wayland
    libdrm
    libgbm
    libglvnd
    fontconfig
    libxkbcommon
    pam
  ];
in
stdenv.mkDerivation {
  pname = "droidloom";
  version = builtins.replaceStrings [ ":" ] [ "." ] db."droidloom-runtime".version;

  srcs = map fetchFromDb (
    [
      "droidloom-runtime"
      "droidloom-image"
    ]
    ++ lib.optional gapps "droidloom-gapps"
    ++ lib.optional withGui "droidloom-gui"
  );

  nativeBuildInputs = [
    libarchive
    autoPatchelfHook
    patchelf
  ];

  buildInputs = [
    fontconfig
    libdrm
    libgbm
    libgcc
    libxkbcommon
    pipewire
    wayland
  ];

  runtimeDependencies = [
    vulkan-loader
    wayland
    fontconfig
    libglvnd
    pam
  ];

  dontUnpack = true;
  # Never touch Android guest ELF binaries inside lib/droidloom/current or images!
  dontStrip = true;
  dontPatchELF = true;
  dontPatchShebangs = true;
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out"
    for archive in $srcs; do
      bsdtar -xf "$archive" -C "$out" --strip-components=1 usr
    done

    # Drop pacman-only hooks
    rm -rf "$out/share/libalpm"

    # Link Android base partition images from the separate droidloom-base store path
    mkdir -p "$out/lib/droidloom/images/images"
    ln -sf ${base}/lib/droidloom/images/images/*.img "$out/lib/droidloom/images/images/"

    # Rewrite host /usr/bin paths in systemd units and Denial widget provider
    sed -i \
      "s|/usr/bin/systemctl|${systemd}/bin/systemctl|g; s|/usr/bin/env|${coreutils}/bin/env|g; s|/usr/bin/|$out/bin/|g" \
      "$out"/lib/systemd/*/*.service \
      "$out/share/denial/widget-providers/droidloom/provider.json"

    # Ensure GUI and APK installer desktop files resolve inside $out/bin
    if [ -f "$out/share/applications/org.droidloom.Droidloom.desktop" ]; then
      sed -i "s|^Exec=droidloom-gui|Exec=$out/bin/droidloom-gui|; s|^TryExec=droidloom-gui|TryExec=$out/bin/droidloom-gui|" \
        "$out/share/applications/org.droidloom.Droidloom.desktop"
    fi
    if [ -f "$out/share/applications/droidloom-install-apk.desktop" ]; then
      sed -i "s|^Exec=droidloomctl|Exec=$out/bin/droidloomctl|; s|^TryExec=droidloomctl|TryExec=$out/bin/droidloomctl|" \
        "$out/share/applications/droidloom-install-apk.desktop"
    fi

    runHook postInstall
  '';

  postFixup = ''
    autoPatchelf "$out/bin" "$out/lib/droidloom/droidloom-package-helper"
    for bin in \
      "$out/bin/droidloomd" \
      "$out/bin/droidloomctl" \
      "$out/bin/droidloom-supervisor" \
      "$out/bin/droidloom-applications" \
      "$out/bin/droidloom-wayland" \
      "$out/bin/droidloom-gpu-server" \
      "$out/bin/droidloom-gui"; do
      if [ -f "$bin" ] && [ ! -L "$bin" ]; then
        patchelf --add-rpath "${dlopenLibraryPath}" "$bin"
      fi
    done
  '';

  meta = {
    description = "Droidloom: run Android apps in native Wayland windows (aarch64)";
    homepage = "https://github.com/denialwm/droidloom";
    license = lib.licenses.gpl3Plus;
    platforms = [ "aarch64-linux" ];
    mainProgram = "droidloomctl";
  };
}
