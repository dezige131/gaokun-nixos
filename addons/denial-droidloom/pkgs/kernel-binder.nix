# Linux 7.4.0 Gaokun3 EL2 kernel with Rust Binder enabled for Droidloom.
#
# Why this is needed on Linux 7.4:
#   - Upstream Linux 7.4 removed the legacy C binder driver (fd2bc059ed);
#     only Rust Binder (CONFIG_ANDROID_BINDER_IPC_RUST, which includes binderfs)
#     exists in drivers/android/Kconfig.
#   - As documented in gaokun3-dev/linux-patches/flavors/android/config/kernel-config-7.4.sh,
#     CONFIG_SCHEDSTATS=y MUST also be enabled alongside CONFIG_RUST=y so
#     bindgen does not misalign `struct task_struct` by 48 bytes.
#   - nixpkgs' linuxKernel.manualConfig automatically enables rustc +
#     rust-bindgen-unwrapped + RUST_LIB_SRC whenever CONFIG_RUST=y is present.
{
  pkgs,
  baseConfigFile,
  baseKernelPatch,
  kernelSrc,
}:

let
  inherit (pkgs) lib;

  # Parse baseConfigFile purely in Nix (avoiding IFD) so linuxKernel.manualConfig
  # sees CONFIG_MODULES=y, CONFIG_RUST=y, CONFIG_ANDROID_BINDER_IPC_RUST=y, and
  # CONFIG_SCHEDSTATS=y and automatically injects rustc + rust-bindgen + RUST_LIB_SRC.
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

  # Isolate config & patch file contents via pkgs.writeText so editing unrelated
  # files in /etc/nixos (e.g. hosts/gaokun3/*, denial-droidloom-enable.nix) does
  # NOT change the flake root store path seen by the kernel derivation and does
  # NOT trigger an unnecessary full Linux 7.4 kernel rebuild.
  baseConfigText = builtins.readFile baseConfigFile;
  baseConfigStore = pkgs.writeText "gaokun3-base.config" baseConfigText;
  stableKernelPatch = pkgs.writeText "0001-fpcmd-fte7001-retry.patch" (
    builtins.readFile baseKernelPatch
  );

  binderConfigAttrs =
    (builtins.removeAttrs (readConfigText baseConfigText) [
      "CONFIG_GCC_PLUGINS"
    ])
    // {
      CONFIG_RUST = "y";
      CONFIG_ANDROID_BINDER_IPC_RUST = "y";
      CONFIG_SCHEDSTATS = "y";
      CONFIG_EROFS_FS = "y";
      CONFIG_EROFS_FS_XATTR = "y";
      CONFIG_EROFS_FS_POSIX_ACL = "y";
      CONFIG_EROFS_FS_SECURITY = "y";
      CONFIG_EROFS_FS_ZIP = "y";
      CONFIG_EROFS_FS_ZIP_LZMA = "y";
      CONFIG_EROFS_FS_ZIP_DEFLATE = "y";
      CONFIG_EROFS_FS_ZIP_ZSTD = "y";
      CONFIG_EROFS_FS_PCPU_KTHREAD = "y";
      CONFIG_EROFS_FS_BACKED_BY_FILE = "y";
      CONFIG_XZ_DEC_MICROLZMA = "y";
      CONFIG_USERFAULTFD = "y";
    };

  binderConfig = pkgs.runCommand "gaokun3-7.4-binder.config" { } ''
    grep -vE '^(# )?CONFIG_(RUST|RUSTC_VERSION|RUSTC_LLVM_VERSION|RUSTC_LLVM_MAJOR_VERSION|ANDROID_BINDER_IPC_RUST|ANDROID_BINDER_DEVICES|SCHEDSTATS|GCC_PLUGINS|EROFS_FS.*|XZ_DEC_MICROLZMA|USERFAULTFD)(=| is not set)' \
      ${baseConfigStore} > "$out"

    cat >> "$out" <<'EOF'
    # Added for Droidloom Android container on Linux 7.4 (Rust Binder + binderfs + EROFS + userfaultfd)
    CONFIG_RUST=y
    CONFIG_ANDROID_BINDER_IPC_RUST=y
    CONFIG_ANDROID_BINDER_DEVICES="binder,hwbinder,vndbinder"
    CONFIG_SCHEDSTATS=y
    # CONFIG_GCC_PLUGINS is not set
    CONFIG_EROFS_FS=y
    CONFIG_EROFS_FS_XATTR=y
    CONFIG_EROFS_FS_POSIX_ACL=y
    CONFIG_EROFS_FS_SECURITY=y
    CONFIG_EROFS_FS_ZIP=y
    CONFIG_EROFS_FS_ZIP_LZMA=y
    CONFIG_EROFS_FS_ZIP_DEFLATE=y
    CONFIG_EROFS_FS_ZIP_ZSTD=y
    CONFIG_EROFS_FS_PCPU_KTHREAD=y
    CONFIG_EROFS_FS_BACKED_BY_FILE=y
    CONFIG_XZ_DEC_MICROLZMA=y
    CONFIG_USERFAULTFD=y
    EOF
  '';
in
pkgs.linuxKernel.manualConfig {
  pname = "linux-gaokun3-binder";
  version = "7.4.0";
  modDirVersion = "7.4.0-gaokun3-desktop";
  src = kernelSrc;
  configfile = binderConfig;
  config = binderConfigAttrs;
  kernelPatches = [
    {
      name = "fpcmd-fte7001-retry";
      patch = stableKernelPatch;
    }
  ];
  extraMakeFlags = [ "LOCALVERSION=" ];
  features = {
    efiBootStub = true;
    netfilterRPFilter = true;
  };
}
