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
  python3,
  at-spi2-atk,
  bash,
  cairo,
  coreutils,
  curl,
  ddcutil,
  findutils,
  fontconfig,
  gdk-pixbuf,
  gitMinimal,
  glib,
  gnugrep,
  gnused,
  gnutar,
  gtk3,
  gzip,
  harfbuzz,
  libepoxy,
  libgbm,
  libgcc,
  libglvnd,
  libinput,
  libpulseaudio,
  libxkbcommon,
  mesa,
  openssl,
  pam,
  pango,
  polkit,
  seatd,
  systemd,
  unzip,
  util-linux,
  vulkan-loader,
  wayland,
  which,
  xwayland,
  xz,
  zlib,
  denialDb,
  withPluginManager ? true,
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

  pluginManagerPath = [
    "${gitMinimal}/bin"
    "${coreutils}/bin"
    "${bash}/bin"
    "${gnutar}/bin"
    "${gzip}/bin"
    "${xz}/bin"
    "${unzip}/bin"
    "${findutils}/bin"
    "${gnugrep}/bin"
    "${gnused}/bin"
    "${which}/bin"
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
    python3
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
  ]
  ++ lib.optionals withPluginManager [
    at-spi2-atk
    cairo
    curl
    gdk-pixbuf
    gtk3
    harfbuzz
    libepoxy
    openssl
    pango
    stdenv.cc.cc.lib
    zlib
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

    # Keep libflutter_engine.so.sha256 aligned with the autoPatchelf'd engine bytes
    engine_lib="$out/lib/denial/flutter/lib/libflutter_engine.so"
    if [ -f "$engine_lib" ] && [ -f "$out/share/denial/flutter-engine/libflutter_engine.so.sha256" ]; then
      printf '%s  libflutter_engine.so\n' "$(sha256sum "$engine_lib" | awk '{print $1}')" \
        > "$out/share/denial/flutter-engine/libflutter_engine.so.sha256"
    fi
  ''
  + lib.optionalString withPluginManager ''
    # Patch the bundled Dart SDK and Flutter compiler binaries inside plugin-build-kit
    if [ -d "$out/lib/denial/dart-sdk/bin" ]; then
      autoPatchelf "$out/lib/denial/dart-sdk/bin"
    fi
    if [ -d "$out/lib/denial/plugin-build-kit/engine/out" ]; then
      autoPatchelf "$out/lib/denial/plugin-build-kit/engine/out"
    fi

    # Sync the patched libflutter_engine.so into the plugin build kit, recompute
    # runtime/.denial-ui-source.json + kit.json checksums to match the Nix-patched
    # ELF bytes, and emit Nix-aware denial-plugins.installation.json metadata.
    python3 - "$out" ${lib.escapeShellArg (builtins.toJSON pluginManagerPath)} <<'PY'
import hashlib, json, os, pathlib, shutil, sys

out = pathlib.Path(sys.argv[1])
extra_path = json.loads(sys.argv[2])
kit = out / "lib/denial/plugin-build-kit"
engine_lib = out / "lib/denial/flutter/lib/libflutter_engine.so"

def sha256(path: pathlib.Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()

if kit.is_dir():
    runtime = kit / "runtime"
    if engine_lib.is_file():
        engine_hash = sha256(engine_lib)
        for rel_dir in (runtime / "prebuilt/flutter-engine").glob("linux-*-release"):
            dst = rel_dir / "libflutter_engine.so"
            if dst.exists() or dst.is_symlink():
                if dst.is_symlink():
                    dst.unlink()
                shutil.copy2(engine_lib, dst)
            sha_file = rel_dir / "libflutter_engine.so.sha256"
            if sha_file.exists():
                sha_file.write_text(f"{engine_hash}  libflutter_engine.so\n", encoding="utf-8")

    ui_source = runtime / ".denial-ui-source.json"
    identity = json.loads(ui_source.read_text(encoding="utf-8"))
    runtime_files = {
        str(p.relative_to(runtime)): sha256(p)
        for p in sorted(runtime.rglob("*"))
        if p.is_file() and p != ui_source
    }
    identity["source_sha256"] = hashlib.sha256(
        json.dumps(runtime_files, sort_keys=True).encode("utf-8")
    ).hexdigest()
    ui_source_text = json.dumps(identity, indent=2) + "\n"
    ui_source.write_text(ui_source_text, encoding="utf-8")
    installed_ui_source = out / "lib/denial/flutter/.denial-ui-source.json"
    if installed_ui_source.parent.is_dir():
        installed_ui_source.write_text(ui_source_text, encoding="utf-8")

    kit_json = kit / "kit.json"
    manifest = json.loads(kit_json.read_text(encoding="utf-8"))
    manifest["identity"] = identity
    manifest["files"] = {
        str(p.relative_to(kit)): sha256(p)
        for p in sorted(kit.rglob("*"))
        if p.is_file() and not p.is_symlink() and p != kit_json
    }
    manifest["links"] = {
        str(p.relative_to(kit)): os.readlink(p)
        for p in sorted(kit.rglob("*"))
        if p.is_symlink()
    }
    kit_json.write_text(json.dumps(manifest, sort_keys=True, indent=2) + "\n", encoding="utf-8")

install_meta = {
    "schema": 1,
    "buildKit": str(kit),
    "dart": str(out / "lib/denial/dart-sdk/bin/dart"),
    "denialctl": str(out / "bin/denialctl"),
    "path": extra_path,
}
(out / "bin/denial-plugins.installation.json").write_text(
    json.dumps(install_meta, indent=2) + "\n", encoding="utf-8"
)
PY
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
