{
  lib,
  linuxKernel,
  writeText,
  sources,
  features ? { },
  ...
}:

let
  # Isolate config contents via writeText so editing unrelated files in the
  # flake root (e.g. hosts/gaokun3/*) never invalidates the kernel hash.
  # Because writeText yields a derivation (builtins.isPath == false), we MUST
  # parse configText purely in Nix and pass `config` explicitly; otherwise
  # linuxKernel.manualConfig leaves `config = {}` (isModular = false) and skips
  # building the `modules` output.
  configText = builtins.readFile ./gaokun3.config;
  readConfigText =
    text:
    let
      matchLine =
        line:
        let
          m = lib.match "(CONFIG_[^=]+)=([ym])" line;
        in
        lib.optional (m != null) {
          name = lib.elemAt m 0;
          value = lib.elemAt m 1;
        };
    in
    lib.listToAttrs (lib.concatMap matchLine (lib.splitString "\n" text));

  # Derive kernel version purely from upstream Makefile (tracked via the
  # `gaokun3-linux` dev-branch flake input) and CONFIG_LOCALVERSION so
  # `nix flake update` tracks upstream kernel bumps cleanly without manual edits.
  makefilePath = "${sources.linux}/Makefile";
  hasMakefile = builtins.pathExists makefilePath;
  makefileLines = lib.optionals hasMakefile (lib.splitString "\n" (builtins.readFile makefilePath));
  parseMakeVar =
    name: default:
    let
      matches = lib.concatMap (
        line:
        let
          m = lib.match "${name}[[:space:]]*=[[:space:]]*([^[:space:]]*)[[:space:]]*" line;
        in
        lib.optional (m != null) (lib.elemAt m 0)
      ) makefileLines;
    in
    if matches != [ ] then lib.head matches else default;

  kVersion =
    if hasMakefile then
      "${parseMakeVar "VERSION" "7"}.${parseMakeVar "PATCHLEVEL" "4"}.${parseMakeVar "SUBLEVEL" "0"}${parseMakeVar "EXTRAVERSION" ""}"
    else
      "7.4.0";

  localVersion =
    let
      matches = lib.concatMap (
        line:
        let
          m = lib.match ''CONFIG_LOCALVERSION="([^"]*)"'' line;
        in
        lib.optional (m != null) (lib.elemAt m 0)
      ) (lib.splitString "\n" configText);
    in
    if matches != [ ] then lib.head matches else "-gaokun3-desktop";

  stableConfig = writeText "gaokun3.config" configText;
in
linuxKernel.manualConfig {
  pname = "linux-gaokun3";
  version = kVersion;
  modDirVersion = "${kVersion}${localVersion}";
  src = sources.linux;
  configfile = stableConfig;
  config = readConfigText configText;
  # Tracks official github:gaokun3/linux/dev (which includes the official
  # FTE7001 retry fix, Himax HX83121A pen driver, and all gaokun3 patches).
  kernelPatches = [ ];
  extraMakeFlags = [ "LOCALVERSION=" ];
  features = {
    efiBootStub = true;
    netfilterRPFilter = true;
  }
  // features;
}
