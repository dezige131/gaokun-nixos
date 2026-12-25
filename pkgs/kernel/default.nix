{
  lib,
  linuxKernel,
  writeText,
  sources,
  features ? { },
  ...
}:

let
  # Isolate config & patch contents via writeText so editing unrelated files in
  # the flake root (e.g. hosts/gaokun3/*) never invalidates the kernel hash.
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

  stableConfig = writeText "gaokun3.config" configText;
  stablePatch = writeText "0001-fpcmd-fte7001-retry.patch" (
    builtins.readFile ./patches/0001-fpcmd-fte7001-retry.patch
  );
in
linuxKernel.manualConfig {
  pname = "linux-gaokun3";
  version = "7.4.0";
  modDirVersion = "7.4.0-gaokun3-desktop";
  src = sources.linux;
  configfile = stableConfig;
  config = readConfigText configText;
  # Include gaokun3/linux PR #1 (fpcmd/focaltech-read-retry) to retry malformed
  # FTE7001 register replies during fingerprint enrollment polling.
  kernelPatches = [
    {
      name = "fpcmd-fte7001-retry";
      patch = stablePatch;
    }
  ];
  extraMakeFlags = [ "LOCALVERSION=" ];
  features = {
    efiBootStub = true;
    netfilterRPFilter = true;
  }
  // features;
}
