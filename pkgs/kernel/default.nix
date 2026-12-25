{
  linuxKernel,
  writeText,
  sources,
  features ? { },
  ...
}:

let
  # Isolate config & patch contents via writeText so editing unrelated files in
  # the flake root (e.g. hosts/gaokun3/*) never invalidates the kernel hash.
  stableConfig = writeText "gaokun3.config" (builtins.readFile ./gaokun3.config);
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
