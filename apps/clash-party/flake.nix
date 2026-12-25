{
  description = "Clash Party (aarch64-linux) NixOS flake & TUN socket helper module — auto-tracking AUR .SRCINFO";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
    clash-party-aur = {
      url = "https://aur.archlinux.org/cgit/aur.git/snapshot/mihomo-party-bin.tar.gz";
      flake = false;
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      clash-party-aur,
    }:
    let
      mkClashParty =
        pkgs:
        pkgs.callPackage ./package.nix {
          clashPartyAur = clash-party-aur;
        };
    in
    {
      overlays.default = final: prev: {
        clash-party = mkClashParty prev;
      };

      packages.aarch64-linux =
        let
          pkgs = import nixpkgs {
            system = "aarch64-linux";
            config.allowUnfree = true;
          };
          clash-party = mkClashParty pkgs;
        in
        {
          inherit clash-party;
          default = clash-party;
        };

      nixosModules = {
        clash-party = import ./module.nix { inherit clash-party-aur; };
        default = self.nixosModules.clash-party;
      };
    };
}
