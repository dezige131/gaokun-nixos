#!/usr/bin/env bash
set -euo pipefail

# Build a flashable GPT disk image for Huawei MateBook E Go (gaokun3) with
# direct EL2/KVM boot (Visor + systemd-boot + qebspil + slbounce + tcblaunch).
#
# Usage:
#   sudo ./scripts/build-image.sh <toplevel-store-path> <flake-dir> <output-dir> [image-name]

TOPLEVEL="${1:?Usage: build-image.sh <toplevel> <flake-dir> <output-dir> [image-name]}"
FLAKE_DIR="${2:?Usage: build-image.sh <toplevel> <flake-dir> <output-dir> [image-name]}"
OUT_DIR="${3:?Usage: build-image.sh <toplevel> <flake-dir> <output-dir> [image-name]}"
IMAGE_NAME="${4:-nixos-gaokun3-kde-el2-7.4.0}"

export PATH="/nix/var/nix/profiles/default/bin:$PATH"

if [[ "$EUID" -ne 0 ]]; then
  echo "Run as root (sudo)." >&2
  exit 1
fi

test -d "$TOPLEVEL"
test -x "$TOPLEVEL/bin/switch-to-configuration"
test -f "$FLAKE_DIR/flake.nix"

mkdir -p "$OUT_DIR"
OUT_DIR="$(realpath "$OUT_DIR")"
FLAKE_DIR="$(realpath "$FLAKE_DIR")"

IMAGE_RAW="$OUT_DIR/${IMAGE_NAME}.img"
IMAGE_ZST="${IMAGE_RAW}.zst"
SHA_FILE="$OUT_DIR/${IMAGE_NAME}.sha256"
ZSTD_LEVEL="${ZSTD_LEVEL:-3}"
KEEP_RAW="${KEEP_RAW:-1}"
INCREMENTAL="${INCREMENTAL:-0}"

# Calculate closure size (bytes) and allocate 1 GiB ESP + (closure + 4 GiB) ext4 rootfs
CLOSURE_BYTES="$(nix path-info -S "$TOPLEVEL" | awk '{sum += $2} END {print sum}')"
CLOSURE_MIB=$(( (CLOSURE_BYTES + 1048575) / 1048576 ))
EFI_SIZE_MIB=1024
ROOT_SIZE_MIB=$(( CLOSURE_MIB + 4096 ))
# Round root size up to a multiple of 512 MiB
ROOT_SIZE_MIB=$(( ((ROOT_SIZE_MIB + 511) / 512) * 512 ))
EFI_END_MIB=$(( 1 + EFI_SIZE_MIB ))
ROOT_END_MIB=$(( EFI_END_MIB + ROOT_SIZE_MIB ))
TOTAL_MIB=$(( ROOT_END_MIB + 2 ))

echo "==> Closure size: ${CLOSURE_MIB} MiB (ZSTD_LEVEL=${ZSTD_LEVEL}, INCREMENTAL=${INCREMENTAL}, KEEP_RAW=${KEEP_RAW})"

USE_EXISTING=0
if [[ "$INCREMENTAL" == "1" && -f "$IMAGE_RAW" ]]; then
  USE_EXISTING=1
  echo "==> Reusing existing raw GPT image for fast incremental update: ${IMAGE_RAW}"
  rm -f "$IMAGE_ZST" "$SHA_FILE"
else
  echo "==> Creating GPT image: ${IMAGE_RAW} (${TOTAL_MIB} MiB: ${EFI_SIZE_MIB} MiB ESP + ${ROOT_SIZE_MIB} MiB ext4)"
  rm -f "$IMAGE_RAW" "$IMAGE_ZST" "$SHA_FILE"
  truncate -s "${TOTAL_MIB}M" "$IMAGE_RAW"
  parted -s "$IMAGE_RAW" mklabel gpt
  parted -s "$IMAGE_RAW" mkpart EFI fat32 1MiB "${EFI_END_MIB}MiB"
  parted -s "$IMAGE_RAW" set 1 esp on
  parted -s "$IMAGE_RAW" mkpart NIXOS_ROOT ext4 "${EFI_END_MIB}MiB" "${ROOT_END_MIB}MiB"
fi

LOOP=""
MNT="$(mktemp -d /tmp/gaokun3-nixos-mnt.XXXXXX)"

cleanup() {
  set +e
  if [[ -n "$MNT" && -d "$MNT" ]]; then
    umount -R "$MNT" 2>/dev/null || true
    rmdir "$MNT" 2>/dev/null || true
  fi
  if [[ -n "$LOOP" ]]; then
    losetup -d "$LOOP" 2>/dev/null || true
  fi
}
trap cleanup EXIT

LOOP="$(losetup --show -fP "$IMAGE_RAW")"
partprobe "$LOOP" 2>/dev/null || true
udevadm settle 2>/dev/null || true
for _ in $(seq 1 30); do
  [[ -b "${LOOP}p1" && -b "${LOOP}p2" ]] && break
  sleep 0.2
done
[[ -b "${LOOP}p1" && -b "${LOOP}p2" ]] || { echo "Loop partitions did not appear for $LOOP" >&2; exit 1; }

if [[ "$USE_EXISTING" == "0" ]]; then
  mkfs.vfat -F 32 -n EFI "${LOOP}p1"
  mkfs.ext4 -F -L NIXOS_ROOT "${LOOP}p2"
fi

mount "${LOOP}p2" "$MNT"
mkdir -p "$MNT/boot" "$MNT/etc/nixos" "$MNT/nix/store" "$MNT/nix/var/nix/profiles" \
         "$MNT/nix/var/nix/gcroots" "$MNT/dev" "$MNT/proc" "$MNT/sys" "$MNT/run" "$MNT/tmp"
chmod 1777 "$MNT/tmp"
mount "${LOOP}p1" "$MNT/boot"

echo "==> Copying NixOS closure and registering Nix DB into image..."
nix copy --no-check-sigs --to "local?root=$MNT" "$TOPLEVEL"

# Register generation 1 profile (clean stale BLS/EFI entries if incremental)
if [[ "$USE_EXISTING" == "1" ]]; then
  rm -rf "$MNT/boot/loader/entries/"* "$MNT/boot/EFI/nixos/"* "$MNT/boot/bootlogs" "$MNT/var/log/gaokun3-boot" "$MNT/var/log/journal/"* 2>/dev/null || true
fi
ln -sfn "$TOPLEVEL" "$MNT/nix/var/nix/profiles/system-1-link"
ln -sfn system-1-link "$MNT/nix/var/nix/profiles/system"

# Mark as NixOS root and install flake config into /etc/nixos (never copy secrets/outputs)
touch "$MNT/etc/NIXOS"
rsync -a --delete \
  --exclude='.git' \
  --exclude='.github' \
  --exclude='token.txt' \
  --exclude='addons' \
  --exclude='apps' \
  --exclude='result*' \
  --exclude='*.img' \
  --exclude='*.img.zst' \
  --exclude='*.sha256' \
  --exclude='out' \
  "$FLAKE_DIR/" "$MNT/etc/nixos/"
chown -R 0:0 "$MNT/etc/nixos"

# Prepare minimal /bin/sh & activation inside chroot so switch-to-configuration works
mount --bind /dev "$MNT/dev"
mount --make-private "$MNT/dev"
mount -t proc proc "$MNT/proc"
mount -t sysfs sys "$MNT/sys"
mount -t tmpfs tmpfs "$MNT/run"

echo "==> Installing bootloader (Visor + systemd-boot + EL2 drivers + BLS entries)..."
# Run activate (creates /etc, /usr/bin/env, /bin/sh) then install bootloader
chroot "$MNT" "$TOPLEVEL/activate" || true
chroot "$MNT" /usr/bin/env \
  NIXOS_INSTALL_BOOTLOADER=1 \
  PATH=/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/usr/bin:/bin \
  "$TOPLEVEL/bin/switch-to-configuration" boot

# Ensure clean per-device identity on first boot (no baked machine-id, SSH host keys, or random seeds)
rm -f "$MNT/etc/machine-id" "$MNT/var/lib/dbus/machine-id" \
      "$MNT/etc/ssh/ssh_host_"* "$MNT/var/lib/systemd/random-seed" \
      "$MNT/boot/loader/random-seed"

echo "==> Running strict EL2 & Visor image verification..."
python3 - "$MNT" <<'PY'
import hashlib, pathlib, re, sys

mnt = pathlib.Path(sys.argv[1])
esp = mnt / "boot"

expected_hashes = {
    "EFI/BOOT/BOOTAA64.EFI": "6ea5b64740d3a04325557c82dcc62baadedb4432b4495371b1af6ca603df25b7",
    "EFI/visor/visor_aa64.efi": "6ea5b64740d3a04325557c82dcc62baadedb4432b4495371b1af6ca603df25b7",
    "EFI/visor/drivers/qebspilaa64.efi": "9bd7ca48d03c38a8acb6e35b6449af60959e45ef570863adc7b930c5680b0968",
    "EFI/visor/drivers/slbounceaa64.efi": "96c89a06a139b9e39cef9f52896a1a2c8cd5437d0feeefb2a5c7ea5b35614e17",
    "EFI/systemd/drivers/qebspilaa64.efi": "9bd7ca48d03c38a8acb6e35b6449af60959e45ef570863adc7b930c5680b0968",
    "EFI/systemd/drivers/slbounceaa64.efi": "96c89a06a139b9e39cef9f52896a1a2c8cd5437d0feeefb2a5c7ea5b35614e17",
    "tcblaunch.exe": "20679a1586d0211d1ff98730194bd53bbd10b7c844f3b6b3c6b404011b033b28",
}

for rel, want in expected_hashes.items():
    p = esp / rel
    assert p.is_file(), f"Missing ESP asset: {p}"
    got = hashlib.sha256(p.read_bytes()).hexdigest()
    assert got == want, f"SHA256 mismatch on {rel}: {got} != {want}"
    print(f"  OK {rel} ({got[:12]}...)")

for dsp in ("qcadsp8280.mbn", "qccdsp8280.mbn", "qcslpi8280.mbn"):
    p = esp / "firmware/qcom/sc8280xp/HUAWEI/gaokun3" / dsp
    assert p.is_file() and p.stat().st_size > 1024, f"Missing/empty DSP firmware: {p}"
    print(f"  OK DSP {dsp} ({p.stat().st_size} bytes)")

assert (esp / "EFI/systemd/systemd-bootaa64.efi").is_file(), "Missing backup systemd-bootaa64.efi"
visor_conf_path = esp / "EFI/visor/boot.conf"
assert visor_conf_path.is_file(), "Missing Visor boot.conf"
visor_conf = visor_conf_path.read_text()
assert "log=0" in visor_conf, f"Visor boot.conf should disable logging (log=0):\n{visor_conf}"
m_def = re.search(r"^default=(\S+)$", visor_conf, re.MULTILINE)
assert m_def, f"Visor boot.conf missing explicit default=<entry-id>:\n{visor_conf}"
visor_default_id = m_def.group(1)
print(f"  OK Visor default={visor_default_id} (log=0)")

entries = sorted((esp / "loader/entries").glob("*.conf"))
assert len(entries) == 1, f"Expected exactly 1 clean boot entry, found {len(entries)}: {[e.name for e in entries]}"

e = entries[0]
txt = e.read_text()
print(f"  BLS entry: {e.name}")
fields = {}
for line in txt.splitlines():
    if " " in line:
        k, v = line.split(" ", 1)
        fields[k] = v.strip()
assert "linux" in fields and "initrd" in fields and "devicetree" in fields and "options" in fields, f"Incomplete entry {e}: {fields}"
assert fields.get("title") == "NixOS Live", f"Unexpected Live entry title: {fields.get('title')!r}"
for key in ("linux", "initrd", "devicetree"):
    target = esp / fields[key].lstrip("/")
    assert target.is_file() and target.stat().st_size > 0, f"Missing {key} target {target} in {e.name}"
dtb_bytes = (esp / fields["devicetree"].lstrip("/")).read_bytes()
assert dtb_bytes[:4] == b"\xd0\x0d\xfe\xed", f"Invalid FDT header in {fields['devicetree']}"

opts = fields["options"]
assert "arm64.nopauth" not in opts, f"EL2 entry {e.name} must NOT contain arm64.nopauth!"
assert b"qcom,broken-reset" in dtb_bytes, f"EL2 DTB in {e.name} missing qcom,broken-reset!"
assert b"qcom,shm-bridge-vmid" in dtb_bytes, f"EL2 DTB in {e.name} missing qcom,shm-bridge-vmid!"
assert b"video-firmware" in dtb_bytes, f"EL2 DTB in {e.name} missing Iris video-firmware!"
m_fp = re.search(r"qcom_qseecom_fpcmd\.fp_img_path=(\S+)", opts)
m_cfg = re.search(r"qcom_qseecom_fpcmd\.gdx_cfg_path=(\S+)", opts)
assert m_fp and m_cfg, f"Missing fingerprint firmware params in {e.name}"
assert (mnt / m_fp.group(1).lstrip("/")).is_file(), f"Missing fingerpr.mbn at {m_fp.group(1)}"
assert (mnt / m_cfg.group(1).lstrip("/")).is_file(), f"Missing goodix cfg at {m_cfg.group(1)}"
print(f"  VERIFIED single clean boot entry: {e.name} (title={fields['title']!r}, EL2 DTB, no arm64.nopauth)")

assert visor_default_id == e.stem, (
    f"Visor default={visor_default_id} does not match single BLS entry {e.stem}"
)
print(f"  VERIFIED Visor boot.conf default={visor_default_id}")

assert not (esp / "loader/random-seed").exists(), "Build-time ESP random-seed should be removed"
assert (mnt / "nix/var/nix/db/db.sqlite").is_file(), "Missing Nix SQLite DB in image"
assert (mnt / "etc/nixos/flake.nix").is_file(), "Missing /etc/nixos/flake.nix"
assert not (mnt / "etc/nixos/hardware/gaokun3/bootlog.nix").exists(), "bootlog.nix should be removed!"
assert not (mnt / "etc/nixos/token.txt").exists(), "SECURITY: token.txt must NOT be in image!"
print("ALL VERIFICATION CHECKS PASSED!")
PY

echo "==> Syncing, unmounting, and checking filesystems..."
sync
umount -R "$MNT"
fsck.vfat -n "${LOOP}p1" || true
e2fsck -fy "${LOOP}p2" || true
losetup -d "$LOOP"
LOOP=""
rmdir "$MNT"
MNT=""

echo "==> Compressing image with zstd (level ${ZSTD_LEVEL})..."
if [[ "$KEEP_RAW" == "1" ]]; then
  zstd -T0 "-${ZSTD_LEVEL}" -f "$IMAGE_RAW" -o "$IMAGE_ZST"
else
  zstd -T0 "-${ZSTD_LEVEL}" --rm "$IMAGE_RAW" -o "$IMAGE_ZST"
fi
(cd "$OUT_DIR" && sha256sum "$(basename "$IMAGE_ZST")" > "$(basename "$SHA_FILE")")
ls -lh "$IMAGE_ZST" "$SHA_FILE"
cat "$SHA_FILE"
