# Prebuilt aarch64 `braun` Qualcomm qcom-camss camera daemon for Denial Camera.
# Version, filename, and verified SHA256 hash are read purely from the
# `denial-phone-aarch64-db` flake input — run `nix flake update` to track new
# releases automatically.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  libarchive,
  patchelf,
  python3,
  libgcc,
  mesa,
  v4l-utils,
  vulkan-loader,
  denialPhoneDb,
  libcamera-gaokun ? null,
}:

let
  parsePacmanDb = import ./parse-pacman-db.nix;
  db = parsePacmanDb lib denialPhoneDb;

  repoBase = "https://packages.denialwm.org/phone/aarch64";
  entry = db.braun or (throw "denial-phone-aarch64-db missing package 'braun'");
  version = builtins.replaceStrings [ ":" ] [ "." ] entry.version;

  dlopenLibraryPath = lib.makeLibraryPath [
    vulkan-loader
    mesa
  ];
in
stdenv.mkDerivation {
  pname = "braun";
  inherit version;

  src = fetchurl {
    name = builtins.replaceStrings [ ":" ] [ "." ] entry.filename;
    url = "${repoBase}/${builtins.replaceStrings [ ":" ] [ "%3A" ] entry.filename}";
    inherit (entry) sha256;
  };

  nativeBuildInputs = [
    libarchive
    autoPatchelfHook
    patchelf
    python3
  ];

  buildInputs = [
    libgcc
  ];

  runtimeDependencies = [
    vulkan-loader
    mesa
  ];

  dontUnpack = true;
  dontStrip = true;
  dontPatchELF = true;
  dontPatchShebangs = true;
  dontAutoPatchelf = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out" "$out/libexec" "$out/share/braun/sensors" "$out/share/braun/calibrations"
    bsdtar -xf "$src" -C "$out" --strip-components=1 usr

    # Prepare Qualcomm qcom-camss sensors before braun discovers them:
    # 1) Clear any stale `msm_csid0:4 -> msm_vfe0_pix:0` link left behind by
    #    libcamera's qcom-ife pipeline (harmless EBUSY no-op if streaming),
    #    avoiding EPIPE when braun routes through msm_vfe0_rdi0.
    # 2) Ensure ov13b10 (13MP) and hi846 (8MP) are at full native sensor readout
    #    so braun discovers full resolution and aligns 17x13 LSC maps corner-to-corner.
    cat > "$out/libexec/braun-gaokun3-prepare" <<'EOF'
#!${stdenv.shell}
set -u
[ -e /dev/media0 ] && [ -r /sys/bus/media/devices/media0/model ] || exit 0
read -r model < /sys/bus/media/devices/media0/model || exit 0
[ "$model" = "Qualcomm Camera Subsystem" ] || exit 0
${v4l-utils}/bin/media-ctl -d /dev/media0 -l '"msm_csid0":4->"msm_vfe0_pix":0[0]' 2>/dev/null || true
for sd in /sys/class/video4linux/v4l-subdev*; do
  [ -r "$sd/name" ] || continue
  read -r name < "$sd/name" || continue
  dev="/dev/''${sd##*/}"
  case "$name" in
    ov13b10*)
      ${v4l-utils}/bin/v4l2-ctl -d "$dev" --set-subdev-fmt pad=0,width=4208,height=3120,code=0x300a >/dev/null 2>&1 || true
      ;;
    hi846*)
      ${v4l-utils}/bin/v4l2-ctl -d "$dev" --set-subdev-fmt pad=0,width=3264,height=2448,code=0x300e >/dev/null 2>&1 || true
      ;;
  esac
done
exit 0
EOF
    chmod 0755 "$out/libexec/braun-gaokun3-prepare"

    substituteInPlace \
      "$out/lib/systemd/system/braun.service" \
      "$out/share/dbus-1/system-services/org.braun.service" \
      --replace-fail '/usr/bin/braun' "$out/bin/braun"

    substituteInPlace "$out/lib/systemd/system/braun.service" \
      --replace-fail "ExecStart=$out/bin/braun" \
      "ExecStartPre=-$out/libexec/braun-gaokun3-prepare"$'\n'"ExecStart=$out/bin/braun"

    # Provide Gaokun3 (Huawei MateBook E Go) sensor gain profiles when upstream
    # braun does not ship them yet (matching libcamera CameraSensorHelper).
    if [ ! -f "$out/share/braun/sensors/ov13b10.toml" ]; then
      cat > "$out/share/braun/sensors/ov13b10.toml" <<'EOF'
# OmniVision OV13B10 (13MP rear camera on Huawei MateBook E Go / gaokun3).
# Linear gain: code / 128 from 128 (1x) to 1984 (15.5x).
black = 64
white = 1000
analogue_gain = { m0 = 1, c0 = 0, m1 = 0, c1 = 128 }
max_gain = 15.5
EOF
    fi
    if [ ! -f "$out/share/braun/sensors/hi846.toml" ]; then
      cat > "$out/share/braun/sensors/hi846.toml" <<'EOF'
# SK Hynix Hi-846 (8MP front camera on Huawei MateBook E Go / gaokun3).
# Linear gain: 1 + code / 16 from 0 (1x) to 240 (16x).
black = 64
white = 1000
analogue_gain = { m0 = 1, c0 = 16, m1 = 0, c1 = 16 }
max_gain = 16.0
EOF
    fi

    ${lib.optionalString (libcamera-gaokun != null) ''
      # Convert Huawei MateBook E Go factory AWB locus, 3x3 CCM matrices, and
      # 17x13 lens shading maps from libcamera-gaokun tuning files into braun's
      # calibration TOML format (/etc/braun/{ov13b10,hi846}.toml).
      python3 - "${libcamera-gaokun}/share/libcamera/ipa/qcom-ife" "$out/share/braun/calibrations" <<'PY'
import pathlib, re, sys

src_dir = pathlib.Path(sys.argv[1])
dst_dir = pathlib.Path(sys.argv[2])

def parse_floats(blob: str) -> list[float]:
    return [float(x) for x in re.findall(r'[-+]?\d+(?:\.\d+)?(?:[eE][-+]?\d+)?', blob)]

def convert(sensor: str, lsc_cts: list[float], rotation: int | None = None):
    src = src_dir / f"{sensor}.yaml"
    if not src.exists():
        return
    txt = src.read_text(encoding="utf-8")

    # 1) AWB colourGains -> braun [[locus]] (rg = 1/r_gain, bg = 1/b_gain)
    awb_block = re.search(r'- Awb:(.*?)(?=\n\s*-\s+[A-Z][a-zA-Z]+:|\Z)', txt, re.S)
    locus = []
    if awb_block:
        for ct, gains in re.findall(r'-\s+ct:\s*(\d+(?:\.\d+)?)\s*\n\s+gains:\s*\[([^\]]+)\]', awb_block.group(1)):
            g = parse_floats(gains)
            if len(g) == 2 and g[0] > 0 and g[1] > 0:
                locus.append((float(ct), 1.0 / g[0], 1.0 / g[1]))
    locus.sort(key=lambda x: x[0])

    # 2) Ccm -> braun [[ccm]] (strictly increasing CT)
    ccm_block = re.search(r'- Ccm:(.*?)(?=\n\s*-\s+[A-Z][a-zA-Z]+:|\Z)', txt, re.S)
    ccms = []
    if ccm_block:
        for ct, mat in re.findall(r'-\s+ct:\s*(\d+(?:\.\d+)?)[^\n]*\n\s+ccm:\s*\[([^\]]+)\]', ccm_block.group(1), re.S):
            m = parse_floats(mat)
            if len(m) == 9:
                ccms.append((float(ct), m))
    ccms.sort(key=lambda x: x[0])
    dedup_ccms = []
    for ct, m in ccms:
        if not dedup_ccms or ct > dedup_ccms[-1][0]:
            dedup_ccms.append((ct, m))

    # 3) Lsc first region (bright-light full correction) -> braun [[shading]] (17x13 = 221)
    lsc_block = re.search(r'- Lsc:(.*?)(?=\n\s*-\s+[A-Z][a-zA-Z]+:|\Z)', txt, re.S)
    shadings = []
    if lsc_block:
        first_region = re.split(r'\n\s*-\s+gain:', lsc_block.group(1))[1]
        sets = re.findall(
            r'-\s+ct:\s*\[([^\]]+)\]\s*\n\s+r:\s*\[([^\]]+)\]\s*\n\s+gr:\s*\[([^\]]+)\]\s*\n\s+gb:\s*\[([^\]]+)\]\s*\n\s+b:\s*\[([^\]]+)\]',
            first_region,
            re.S,
        )
        for idx, (ct_rng, r_s, gr_s, gb_s, b_s) in enumerate(sets):
            r = parse_floats(r_s)
            gr = parse_floats(gr_s)
            gb = parse_floats(gb_s)
            b = parse_floats(b_s)
            if len(r) == 221 and len(gr) == 221 and len(gb) == 221 and len(b) == 221:
                g = [(a + c) * 0.5 for a, c in zip(gr, gb)]
                ct_val = lsc_cts[idx] if idx < len(lsc_cts) else sum(parse_floats(ct_rng)) * 0.5
                shadings.append((ct_val, r, g, b))

    lines = [
        f"# Auto-generated from libcamera-gaokun {sensor}.yaml for Huawei MateBook E Go (gaokun3).",
        'role = "main"',
        "zoom = 1.0",
    ]
    if rotation is not None:
        lines.append(f"rotation = {rotation}")
    lines.append("")
    for ct, rg, bg in locus:
        lines.extend([
            "[[locus]]",
            f"ct = {ct:.1f}",
            f"rg = {rg:.4f}",
            f"bg = {bg:.4f}",
            "",
        ])
    for ct, m in dedup_ccms:
        m_str = ", ".join(f"{v:.5f}" for v in m)
        lines.extend([
            "[[ccm]]",
            f"ct = {ct:.1f}",
            f"m = [{m_str}]",
            "",
        ])
    for ct, r, g, b in shadings:
        lines.append("[[shading]]")
        lines.append(f"ct = {ct:.1f}")
        for key, arr in (("red", r), ("green", g), ("blue", b)):
            rows = []
            for row in range(13):
                chunk = ", ".join(f"{v:.4f}" for v in arr[row * 17 : (row + 1) * 17])
                rows.append(f"    {chunk},")
            lines.append(f"{key} = [\n" + "\n".join(rows) + "\n]")
        lines.append("")

    (dst_dir / f"{sensor}.toml").write_text("\n".join(lines), encoding="utf-8")

# ov13b10 reports camera_sensor_rotation=180 in DT, which leaves the rear camera
# upside-down in Denial Camera on MateBook E Go; override rotation=0 to turn it 180 deg.
convert("ov13b10", [2850.0, 4050.0, 6500.0], rotation=0)
convert("hi846", [2600.0, 3950.0, 5600.0])
PY
    ''}

    runHook postInstall
  '';

  postFixup = ''
    autoPatchelf "$out/bin"
    patchelf --add-rpath "${dlopenLibraryPath}" "$out/bin/braun"
  '';

  meta = with lib; {
    description = "Qualcomm qcom-camss camera daemon for Denial Camera (aarch64 prebuilt)";
    homepage = "https://github.com/denialwm/phonewave";
    license = licenses.mit;
    platforms = [ "aarch64-linux" ];
  };
}
