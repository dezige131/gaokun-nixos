{
  description = "Gaokun3 aarch64 NixOS Flake for Denial + Droidloom (+ optional gaokun3-dev/mesa & Linux 7.4 Rust Binder) — tracked natively via `nix flake update`";

  inputs = {
    # Official aarch64 pacman repository databases (~1.5 KB each).
    # Tracking them as native `tarball+` flake inputs lets standard `nix flake update`
    # automatically track new Denial and Droidloom releases directly in flake.lock
    # with zero scripts and zero hardcoded SHA256 hashes!
    denial-aarch64-db = {
      url = "tarball+https://packages.denialwm.org/arch/aarch64/denial.db.tar.zst";
      flake = false;
    };

    denial-phone-aarch64-db = {
      url = "tarball+https://packages.denialwm.org/phone/aarch64/denial-phone.db.tar.zst";
      flake = false;
    };

    droidloom-aarch64-db = {
      url = "tarball+https://denialwm.github.io/droidloom/aarch64/droidloom.db.tar.gz";
      flake = false;
    };
  };

  outputs =
    {
      self,
      denial-aarch64-db,
      denial-phone-aarch64-db,
      droidloom-aarch64-db,
    }:
    {
      nixosModules = {
        default = import ./default.nix {
          inherit denial-aarch64-db denial-phone-aarch64-db droidloom-aarch64-db;
        };
        denial-droidloom = self.nixosModules.default;
      };
    };
}
