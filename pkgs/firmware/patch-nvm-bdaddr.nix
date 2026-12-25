{
  stdenvNoCC,
  lib,
  python3,
  gaokun3-firmware,
  sources,
}:

stdenvNoCC.mkDerivation {
  pname = "gaokun3-patch-nvm-bdaddr";
  version = "1.0.0";

  src = sources.packages;

  dontBuild = true;

  installPhase = ''
    runHook preInstall

    install -Dm0755 platform/board/bluetooth/patch-nvm-bdaddr.py \
      "$out/libexec/patch-nvm-bdaddr-upstream.py"

    # Adapt FIRMWARE_DIR to NixOS's mutable /var/lib/gaokun3/firmware/qca
    # directory, which gaokun3-firmware's qca/wcnhpnv21g.bin symlink targets.
    substituteInPlace "$out/libexec/patch-nvm-bdaddr-upstream.py" \
      --replace-fail '#!/usr/bin/env python3' '#!${python3}/bin/python3' \
      --replace-fail 'FIRMWARE_DIR = Path("/usr/lib/firmware/updates/qca")' \
                     'FIRMWARE_DIR = Path("/var/lib/gaokun3/firmware/qca")'

    mkdir -p "$out/bin"
    cat > "$out/bin/gaokun3-patch-nvm-bdaddr" <<EOF
#!${stdenvNoCC.shell}
set -euo pipefail
TARGET_DIR="/var/lib/gaokun3/firmware/qca"
TARGET_FILE="\$TARGET_DIR/wcnhpnv21g.bin"
SRC_FILE="${gaokun3-firmware}/lib/firmware/qca/wcnhpnv21g.bin.orig"
mkdir -p "\$TARGET_DIR"
if [ ! -s "\$TARGET_FILE" ]; then
  cp -f "\$SRC_FILE" "\$TARGET_FILE"
  chmod 0644 "\$TARGET_FILE"
fi
exec "$out/libexec/patch-nvm-bdaddr-upstream.py" "\$@"
EOF
    chmod 0755 "$out/bin/gaokun3-patch-nvm-bdaddr"

    runHook postInstall
  '';

  meta = {
    description = "Per-device deterministic Bluetooth BDADDR patcher for Huawei MateBook E Go (gaokun3)";
    platforms = lib.platforms.linux;
  };
}
