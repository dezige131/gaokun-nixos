# Prebuilt aarch64 Denial Wayland compositor + Flutter engine + optional Plugin Manager.
# Package versions, filenames, and verified SHA256 hashes are read purely from the
# `denial-aarch64-db` flake input — run `nix flake update` to track new releases!
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  libarchive,
  makeWrapper,
  patchelf,
  coreutils,
  ddcutil,
  fontconfig,
  glib,
  gnused,
  libgbm,
  libgcc,
  libglvnd,
  libinput,
  libpulseaudio,
  libxkbcommon,
  mesa,
  pam,
  polkit,
  seatd,
  systemd,
  util-linux,
  vulkan-loader,
  wayland,
  xwayland,
  denialDb,
  withPluginManager ? false,
}:

let
  parsePacmanDb = import ./parse-pacman-db.nix;
  db = parsePacmanDb lib denialDb;

  repoBase = "https://packages.denialwm.org/arch/aarch64";

  fetchFromDb =
    pkgName:
    let
      entry = db.${pkgName} or (throw "denial-aarch64-db missing package '${pkgName}'");
    in
    fetchurl {
      # Nix store path names cannot contain ':' (used in Arch epochs like 1:0.7.10-1)
      name = builtins.replaceStrings [ ":" ] [ "." ] entry.filename;
      url = "${repoBase}/${builtins.replaceStrings [ ":" ] [ "%3A" ] entry.filename}";
      inherit (entry) sha256;
    };

  denialPkg = fetchFromDb "denial";
  enginePkg = fetchFromDb "denial-flutter-engine";
  pluginManagerPkg = fetchFromDb "denial-plugin-manager";

  version = builtins.replaceStrings [ ":" ] [ "." ] db.denial.version;

  dlopenLibraryPath = lib.makeLibraryPath [
    libglvnd
    pam
    libpulseaudio
    ddcutil
    vulkan-loader
    wayland
    mesa
    fontconfig
    libxkbcommon
  ];
in
stdenv.mkDerivation {
  pname = "denial";
  inherit version;

  srcs = [
    denialPkg
    enginePkg
  ]
  ++ lib.optional withPluginManager pluginManagerPkg;

  nativeBuildInputs = [
    libarchive
    autoPatchelfHook
    makeWrapper
    patchelf
  ];

  buildInputs = [
    fontconfig
    glib
    libgbm
    libgcc
    libinput
    libxkbcommon
    polkit
    seatd
    systemd
  ];

  runtimeDependencies = [
    libglvnd
    pam
    libpulseaudio
    ddcutil
    vulkan-loader
    wayland
    mesa
    fontconfig
    libxkbcommon
  ];

  dontUnpack = true;
  dontStrip = true;
  dontPatchELF = true;
  dontPatchShebangs = true;
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out" "$out/etc"
    for archive in $srcs; do
      bsdtar -xf "$archive" -C "$out" --strip-components=1 usr
      if bsdtar -tf "$archive" | grep -q '^etc/'; then
        bsdtar -xf "$archive" -C "$out" etc
      fi
    done

    # Remove elogind hook (NixOS uses systemd)
    rm -rf "$out/lib/elogind"

    # Match upstream nix/package.nix portal dialog wrapper
    if [ -x "$out/bin/denial-portal" ]; then
      mv "$out/bin/denial-portal" "$out/bin/.denial-portal-unwrapped"
      makeWrapper "$out/bin/.denial-portal-unwrapped" "$out/bin/denial-portal" \
        --add-flags "--dialog $out/lib/denial-apps/polkit"
    fi

    # Patch shebang and runtime PATH for denial-session
    patchShebangs "$out/bin/denial-session"
    wrapProgram "$out/bin/denial-session" \
      --prefix PATH : "${
        lib.makeBinPath [
          coreutils
          systemd
          xwayland
        ]
      }"

    # Rewrite hardcoded /usr/ paths in systemd units, desktop entries, D-Bus services, and helper scripts
    substituteInPlace "$out/share/wayland-sessions/denial.desktop" \
      --replace-fail '/usr/bin/denial-session' "$out/bin/denial-session"

    for desktop in \
      "$out/share/applications/org.denialwm.Settings.desktop" \
      "$out/share/applications/org.denialwm.Welcome.desktop"; do
      [ -f "$desktop" ] || continue
      substituteInPlace "$desktop" \
        --replace-fail '/usr/lib/denial-apps/settings' "$out/lib/denial-apps/settings"
    done

    substituteInPlace "$out/share/dbus-1/services/org.freedesktop.impl.portal.desktop.denial.service" \
      --replace-fail '/usr/bin/denial-portal' "$out/bin/denial-portal"

    substituteInPlace "$out/lib/systemd/user/denial-polkit-agent.service" \
      --replace-fail '/usr/bin/denial-polkit-agent' "$out/bin/denial-polkit-agent"

    substituteInPlace "$out/lib/systemd/user/denial-portal.service" \
      --replace-fail 'ExecStart=/usr/bin/denial-portal' "ExecStart=$out/bin/denial-portal"

    substituteInPlace "$out/lib/systemd/system/denial-protect@.service" \
      --replace-fail '/bin/sh /usr/lib/denial' "${stdenv.shell} $out/lib/denial"

    substituteInPlace "$out/lib/denial/denial-protect-session" \
      --replace-fail '#!/bin/sh' '#!${stdenv.shell}' \
      --replace-fail 'systemctl set-property' '${systemd}/bin/systemctl set-property' \
      --replace-fail 'chown root' '${coreutils}/bin/chown root'

    substituteInPlace "$out/lib/systemd/system-sleep/denial-suspend-mode" \
      --replace-fail '#!/bin/sh' '#!${stdenv.shell}' \
      --replace-fail "sed 's/\\[//g; s/\\]//g'" "${gnused}/bin/sed 's/\\[//g; s/\\]//g'" \
      --replace-fail 'command -v loginctl' 'test -x ${systemd}/bin/loginctl' \
      --replace-fail 'loginctl list-sessions' '${systemd}/bin/loginctl list-sessions' \
      --replace-fail 'loginctl show-session' '${systemd}/bin/loginctl show-session' \
      --replace-fail 'loginctl show-user' '${systemd}/bin/loginctl show-user' \
      --replace-fail 'logger -t denial-suspend-mode' '${util-linux}/bin/logger -t denial-suspend-mode'

    runHook postInstall
  '';

  postFixup = ''
    autoPatchelf \
      "$out/bin" \
      "$out/lib/denial-apps" \
      "$out/lib/denial/flutter/lib/libflutter_engine.so"

    for bin in \
      "$out/bin/deniald" \
      "$out/lib/denial-apps/settings" \
      "$out/lib/denial-apps/polkit"; do
      if [ -f "$bin" ] && [ ! -L "$bin" ]; then
        patchelf --add-rpath "${dlopenLibraryPath}" "$bin"
      fi
    done

    if [ -d "$out/lib/denial-plugin-manager" ]; then
      autoPatchelf "$out/lib/denial-plugin-manager" || true
    fi
  '';

  passthru = {
    providedSessions = [ "denial" ];
  };

  meta = {
    description = "Denial Wayland compositor and Flutter/GPUI desktop shell (aarch64)";
    homepage = "https://github.com/denialwm/denial";
    license = lib.licenses.gpl3Plus;
    platforms = [ "aarch64-linux" ];
    mainProgram = "denialctl";
  };
}
