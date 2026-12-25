# FlClash (aarch64-linux) automatically tracking upstream releases via
# AUR `.SRCINFO` metadata (`flclash-aur` flake input).
#
# Follows AGENTS.md Rule #1: run `sudo nix flake update flclash-aur --flake /etc/nixos`
# (or `nix flake update`) to update version & verified SHA-256 with zero manual edits.
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  wrapGAppsHook3,
  python3,
  at-spi2-core,
  cairo,
  fontconfig,
  freetype,
  gdk-pixbuf,
  glib,
  gtk3,
  harfbuzz,
  libappindicator-gtk3,
  libayatana-appindicator,
  libdbusmenu-gtk3,
  libepoxy,
  libglvnd,
  keybinder3,
  libsecret,
  libx11,
  mesa,
  pango,
  vulkan-loader,
  wayland,
  wl-clipboard,
  xdg-utils,
  zlib,
  flclashAur,
}:

let
  srcinfoText = builtins.readFile "${flclashAur}/.SRCINFO";
  srcinfoLines = lib.splitString "\n" srcinfoText;

  findSrcinfoField =
    key:
    let
      matches = lib.concatMap (
        line:
        let
          m = builtins.match "[[:space:]]*${key}[[:space:]]*=[[:space:]]*(.*)" line;
        in
        lib.optional (m != null) (lib.trim (builtins.elemAt m 0))
      ) srcinfoLines;
    in
    if matches != [ ] then
      builtins.head matches
    else
      throw "flclash-aur .SRCINFO is missing field '${key}'";

  version = findSrcinfoField "pkgver";
  rawSourceAarch64 = findSrcinfoField "source_aarch64";
  debUrl =
    let
      parts = lib.splitString "::" rawSourceAarch64;
    in
    if builtins.length parts >= 2 then builtins.elemAt parts 1 else rawSourceAarch64;
  debSha256 = findSrcinfoField "sha256sums_aarch64";

  runtimeLibs = [
    at-spi2-core
    cairo
    fontconfig
    freetype
    gdk-pixbuf
    glib
    gtk3
    harfbuzz
    libappindicator-gtk3
    libayatana-appindicator
    libdbusmenu-gtk3
    libepoxy
    libglvnd
    keybinder3
    libsecret
    libx11
    mesa
    pango
    stdenv.cc.cc.lib
    vulkan-loader
    wayland
    zlib
  ];
in
stdenv.mkDerivation {
  pname = "flclash";
  inherit version;

  src = fetchurl {
    url = debUrl;
    sha256 = debSha256;
  };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
    wrapGAppsHook3
    python3
  ];

  buildInputs = runtimeLibs;

  # libdartjni.so is an unused JVM JNI stub bundled by Flutter's jnigen package
  autoPatchelfIgnoreMissingDeps = [
    "libjvm.so"
  ];

  appendRunpaths = [
    "${placeholder "out"}/opt/FlClash"
    "${placeholder "out"}/opt/FlClash/lib"
  ];

  dontUnpack = true;
  dontBuild = true;
  dontStrip = true;
  # Run autoPatchelf explicitly inside postFixup so we can sync FlClashCore's
  # post-patchelf SHA-256 into FlClashHelperService and manifest.json right after.
  dontAutoPatchelf = true;
  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall

    mkdir -p unpack "$out/bin" "$out/opt" "$out/share"
    dpkg-deb -x "$src" unpack

    cp -a unpack/opt/FlClash "$out/opt/FlClash"
    cp -a unpack/usr/share/* "$out/share/"

    chmod 0755 \
      "$out/opt/FlClash/FlClash" \
      "$out/opt/FlClash/FlClashCore" \
      "$out/opt/FlClash/FlClashHelperService"

    if [ -f "$out/share/applications/com.follow.clash.desktop" ]; then
      sed -i "s|^Exec=FlClash|Exec=$out/bin/FlClash|" \
        "$out/share/applications/com.follow.clash.desktop"
    fi

    runHook postInstall
  '';

  postFixup = ''
    OLD_CORE_SHA="$(sha256sum "$out/opt/FlClash/FlClashCore" | awk '{print $1}')"

    addAutoPatchelfSearchPath "$out/opt/FlClash"
    autoPatchelf -- "$out/opt/FlClash"

    NEW_CORE_SHA="$(sha256sum "$out/opt/FlClash/FlClashCore" | awk '{print $1}')"
    if [ "$OLD_CORE_SHA" != "$NEW_CORE_SHA" ]; then
      echo "Updating embedded FlClashCore SHA-256 ($OLD_CORE_SHA -> $NEW_CORE_SHA)..."
      python3 - \
        "$out/opt/FlClash/FlClashHelperService" \
        "$out/opt/FlClash/manifest.json" \
        "$OLD_CORE_SHA" \
        "$NEW_CORE_SHA" <<'PY'
import pathlib, sys
old_b, new_b = sys.argv[3].encode(), sys.argv[4].encode()
assert len(old_b) == 64 and len(new_b) == 64
for p_str in sys.argv[1:3]:
    p = pathlib.Path(p_str)
    if p.exists():
        data = p.read_bytes()
        assert old_b in data, f"expected old FlClashCore SHA-256 in {p}"
        p.write_bytes(data.replace(old_b, new_b))
PY
    fi

    makeWrapper "$out/opt/FlClash/FlClash" "$out/bin/FlClash" \
      "''${gappsWrapperArgs[@]}" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath runtimeLibs}:$out/opt/FlClash:$out/opt/FlClash/lib" \
      --prefix PATH : "${lib.makeBinPath [ wl-clipboard xdg-utils ]}"

    ln -s "$out/bin/FlClash" "$out/bin/flclash"
  '';

  meta = {
    description = "Multi-platform proxy client based on ClashMeta/Concord (FlClash), auto-tracking AUR .SRCINFO";
    homepage = "https://github.com/concord-net/FlClash";
    platforms = [ "aarch64-linux" ];
    mainProgram = "FlClash";
  };
}
