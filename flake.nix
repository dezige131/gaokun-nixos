{
  description = "NixOS port & Live/Install image for Huawei MateBook E Go 2022/2023 (gaokun3 / SC8280XP) with direct EL2/KVM boot";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/23bf3288d87fd6d46b0f2ef6e7050b770839f5d6";
  };

  outputs =
    {
      self,
      nixpkgs,
    }:
    let
      gaokun3Overlay = import ./pkgs;

      mkGaokun3System =
        {
          extraModules ? [ ],
        }:
        nixpkgs.lib.nixosSystem {
          system = "aarch64-linux";
          specialArgs = {
            inherit self nixpkgs;
          };
          modules = [
            {
              nixpkgs.overlays = [ gaokun3Overlay ];
            }
            ./hosts/gaokun3/configuration.nix
          ]
          ++ extraModules;
        };

      # Cross-compile the Linux 7.4 kernel natively on x86_64-linux hosts so
      # image builds take minutes instead of compiling the kernel under QEMU.
      x86CrossKernel =
        let
          pkgsX86 = import nixpkgs {
            system = "x86_64-linux";
          };
          sourcesX86 = pkgsX86.callPackage ./pkgs/sources.nix { };
        in
        pkgsX86.pkgsCross.aarch64-multiplatform.callPackage ./pkgs/kernel {
          sources = sourcesX86;
        };
    in
    {
      overlays.default = gaokun3Overlay;

      nixosModules = {
        gaokun3 = ./hardware/gaokun3;
        default = ./hardware/gaokun3;
      };

      nixosConfigurations = {
        # Standard native aarch64-linux configuration — use this on the device:
        #   sudo nixos-rebuild switch --flake /etc/nixos#gaokun3
        gaokun3 = mkGaokun3System { };

        # Offline/Calamares installation target: reuses the prebuilt Linux 7.4
        # EL2 kernel already present in /nix/store (passed via environment vars
        # with --impure) so graphical installation completes in minutes with
        # zero kernel compilation and zero internet downloads.
        gaokun3-calamares = mkGaokun3System {
          extraModules = [
            (
              { pkgs, lib, ... }:
              let
                kOut = builtins.getEnv "GAOKUN3_PREBUILT_KERNEL";
                kMods = builtins.getEnv "GAOKUN3_PREBUILT_MODULES";
                mkPrebuiltKernel = lib.makeOverridable (
                  {
                    features ? { },
                    ...
                  }:
                  pkgs.stdenvNoCC.mkDerivation {
                    pname = "linux-gaokun3";
                    version = "7.4.0";
                    outputs = [
                      "out"
                      "modules"
                      "dev"
                    ];
                    dontUnpack = true;
                    dontBuild = true;
                    dontFixup = true;
                    installPhase = ''
                      mkdir -p "$out" "$modules" "$dev"
                      ln -s "${builtins.storePath kOut}"/* "$out/"
                      ln -s "${builtins.storePath kMods}"/* "$modules/"
                    '';
                    passthru = {
                      inherit (pkgs.linux_gaokun3)
                        baseVersion
                        buildDTBs
                        config
                        configfile
                        kernelAtLeast
                        kernelOlder
                        kernelPatches
                        modDirVersion
                        target
                        version
                        withRust
                        ;
                      features =
                        (pkgs.linux_gaokun3.features or {
                          efiBootStub = true;
                          netfilterRPFilter = true;
                        })
                        // features;
                      isZen = false;
                      isHardened = false;
                      isLibre = false;
                    };
                  }
                );
              in
              lib.mkIf (kOut != "" && kMods != "") {
                boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor (mkPrebuiltKernel { }));
              }
            )
          ];
        };

        # Accelerated image-build target for x86_64-linux build hosts:
        # identical aarch64-linux NixOS system, with the Linux 7.4 kernel
        # cross-compiled on x86_64 -> aarch64.
        gaokun3-x86build = mkGaokun3System {
          extraModules = [
            (
              { pkgs, lib, ... }:
              {
                boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor x86CrossKernel);
              }
            )
          ];
        };
      };

      packages = {
        x86_64-linux = {
          linux-gaokun3-cross = x86CrossKernel;
          toplevel = self.nixosConfigurations.gaokun3-x86build.config.system.build.toplevel;
        };
        aarch64-linux =
          let
            pkgs = import nixpkgs {
              system = "aarch64-linux";
              overlays = [ gaokun3Overlay ];
            };
          in
          {
            inherit (pkgs)
              linux_gaokun3
              gaokun3-firmware
              gaokun3-el2-assets
              gaokun3-sensors-config
              gaokun3-ucm-conf
              pd-mapper
              hexagonrpc-gaokun
              libssc-gaokun
              iio-sensor-proxy-gaokun
              qcom-va-driver
              libfprint-gaokun
              fprintd-gaokun
              libcamera-gaokun
              gaokun3-spa-plugins
              calamares-gaokun3
              ;
            # Optional prebuild target for Droidloom's Linux 7.4 Rust Binder kernel
            # (produces the exact same /nix/store path as addons/denial-droidloom).
            linux-gaokun3-binder = import ./addons/denial-droidloom/pkgs/kernel-binder.nix {
              inherit pkgs;
              baseConfigFile = ./pkgs/kernel/gaokun3.config;
              baseKernelPatch = ./pkgs/kernel/patches/0001-fpcmd-fte7001-retry.patch;
              kernelSrc = pkgs.gaokun3Sources.linux;
            };
            toplevel = self.nixosConfigurations.gaokun3.config.system.build.toplevel;
          };
      };
    };
}
