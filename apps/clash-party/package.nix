# Clash Party (aarch64-linux) automatically tracking upstream releases via
# Clash Party's official CI-maintained AUR metadata (`clash-party-aur` flake input).
#
# Run `sudo nix flake update clash-party-aur --flake /etc/nixos` (or `nix flake update`)
# to track the latest version & verified SHA-256 automatically with zero manual edits.
{
  lib,
  stdenv,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeWrapper,
  alsa-lib,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  glib,
  gtk3,
  libappindicator-gtk3,
  libayatana-appindicator,
  libdrm,
  libgbm,
  libglvnd,
  libnotify,
  libsecret,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  libxscrnsaver,
  libxshmfence,
  libxtst,
  mesa,
  nspr,
  nss,
  pango,
  systemd,
  util-linux,
  vulkan-loader,
  wayland,
  wl-clipboard,
  xdg-utils,
  clashPartyAur,
}:

let
  srcinfoText = builtins.readFile "${clashPartyAur}/.SRCINFO";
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
      throw "clash-party-aur .SRCINFO is missing field '${key}'";

  version = findSrcinfoField "pkgver";
  rawSourceAarch64 = findSrcinfoField "source_aarch64";
  debUrl =
    let
      parts = lib.splitString "::" rawSourceAarch64;
    in
    if builtins.length parts >= 2 then builtins.elemAt parts 1 else rawSourceAarch64;
  debSha256 = findSrcinfoField "sha256sums_aarch64";

  runtimeLibs = [
    alsa-lib
    at-spi2-core
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    glib
    gtk3
    libappindicator-gtk3
    libayatana-appindicator
    libdrm
    libgbm
    libglvnd
    libnotify
    libsecret
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    libxscrnsaver
    libxshmfence
    libxtst
    mesa
    nspr
    nss
    pango
    stdenv.cc.cc.lib
    systemd
    util-linux
    vulkan-loader
    wayland
  ];
in
stdenv.mkDerivation {
  pname = "clash-party";
  inherit version;

  src = fetchurl {
    url = debUrl;
    sha256 = debSha256;
  };

  nativeBuildInputs = [
    dpkg
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = runtimeLibs;

  runtimeDependencies = [
    libappindicator-gtk3
    libayatana-appindicator
    libglvnd
    libnotify
    libsecret
    systemd
    vulkan-loader
    wayland
  ];

  # Electron's bundled libffmpeg.so / libEGL.so / etc. live in opt/clash-party
  appendRunpaths = [
    "${placeholder "out"}/opt/clash-party"
  ];

  dontUnpack = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p unpack "$out/bin" "$out/opt" "$out/share"
    dpkg-deb -x "$src" unpack

    cp -a unpack/opt/clash-party "$out/opt/clash-party"
    cp -a unpack/usr/share/* "$out/share/"

    # Remove setuid bit from chrome-sandbox (Nix store forbids SUID; userns sandbox is used)
    chmod 0755 "$out/opt/clash-party/chrome-sandbox" || true
    chmod 0755 "$out/opt/clash-party/resources/helper/clash-party-helper" || true
    for c in mihomo mihomo-alpha mihomo-smart; do
      if [ -f "$out/opt/clash-party/resources/sidecar/$c" ]; then
        chmod 0755 "$out/opt/clash-party/resources/sidecar/$c"
      fi
    done

    # Rewrite desktop entry Exec to invoke the wrapped binary in $out/bin
    if [ -f "$out/share/applications/mihomo-party.desktop" ]; then
      sed -i \
        -e "s|^Exec=/opt/clash-party/mihomo-party|Exec=$out/bin/clash-party|" \
        -e "s|^Icon=mihomo-party|Icon=mihomo-party|" \
        "$out/share/applications/mihomo-party.desktop"
    fi

    # Wrapper with Wayland native + fcitx5 IME + runtime PATH (wl-clipboard, xdg-utils)
    makeWrapper "$out/opt/clash-party/mihomo-party" "$out/bin/clash-party" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath runtimeLibs}" \
      --prefix PATH : "${lib.makeBinPath [ wl-clipboard xdg-utils ]}" \
      --set-default NIXOS_OZONE_WL 1 \
      --add-flags "--ozone-platform-hint=auto --enable-wayland-ime --wayland-text-input-version=3"

    ln -s "$out/bin/clash-party" "$out/bin/mihomo-party"

    runHook postInstall
  '';

  meta = {
    description = "Another Mihomo GUI (Clash Party) tracking upstream releases via official AUR .SRCINFO";
    homepage = "https://github.com/mihomo-party-org/clash-party";
    platforms = [ "aarch64-linux" ];
    mainProgram = "clash-party";
  };
}
