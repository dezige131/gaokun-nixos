{
  description = "FlClash (aarch64-linux) NixOS flake & TUN helper module — auto-tracking AUR .SRCINFO";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
    flclash-aur = {
      url = "https://aur.archlinux.org/cgit/aur.git/snapshot/flclash-bin.tar.gz";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      flclash-aur,
    }:
    let
      mkFlclash =
        pkgs:
        pkgs.callPackage ./package.nix {
          flclashAur = flclash-aur;
        };
    in
    {
      overlays.default = final: prev: {
        flclash = mkFlclash prev;
      };

      packages.aarch64-linux =
        let
          pkgs = import nixpkgs {
            system = "aarch64-linux";
            config.allowUnfree = true;
          };
          flclash = mkFlclash pkgs;
        in
        {
          inherit flclash;
          default = flclash;
        };

      nixosModules = {
        flclash = import ./module.nix { inherit flclash-aur; };
        default = self.nixosModules.flclash;
      };
    };
}
