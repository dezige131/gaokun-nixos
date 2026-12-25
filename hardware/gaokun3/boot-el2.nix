{
  config,
  lib,
  pkgs,
  ...
}:

let
  el2Assets = pkgs.gaokun3-el2-assets;
  fw = pkgs.gaokun3-firmware;
  esp = config.boot.loader.efi.efiSysMountPoint;
  hasLocalInstall = builtins.pathExists ../../hosts/gaokun3/local-install.nix;
  liveEntryTitle = "NixOS Live";
in
{
  # Direct Linux EL2/KVM boot using the gaokun3 EL2 DTB
  # (drops cluster_pd idle states, disables gpu_zap_shader to trigger slbounce,
  # enables pcie_smmu, marks ADSP/NSP0/SLPI qcom,broken-reset for qebspil,
  # sets SCM SELF_OWNER, and enables non-TZ Iris video firmware loading).
  hardware.deviceTree = {
    enable = true;
    name = lib.mkDefault "qcom/sc8280xp-huawei-gaokun3-el2.dtb";
  };

  # Clean standard NixOS distro branding
  system.nixos.distroName = lib.mkDefault "NixOS";

  boot.loader = {
    timeout = lib.mkDefault 5;
    efi = {
      efiSysMountPoint = lib.mkDefault "/boot";
      canTouchEfiVariables = lib.mkDefault false;
    };
    systemd-boot = {
      enable = true;
      configurationLimit = lib.mkDefault 10;
      sortKey = lib.mkDefault "00-nixos";

      # After systemd-boot generates the single NixOS BLS entry (\loader\entries\nixos-*.conf)
      # and updates \EFI\systemd\systemd-bootaa64.efi, install and synchronize:
      #  1. Visor BootManager at \EFI\visor\ and \EFI\BOOT\BOOTAA64.EFI
      #  2. EL2 UEFI drivers (qebspilaa64.efi + slbounceaa64.efi) for both Visor and systemd-boot
      #  3. Microsoft-signed \tcblaunch.exe at ESP root
      #  4. DSP firmware (\firmware\qcom\sc8280xp\HUAWEI\gaokun3\*.mbn) for qebspil
      #  5. Clean single boot entry naming (NixOS Live on USB; standard NixOS when installed)
      extraInstallCommands = ''
        set -euo pipefail
        export PATH="${
          lib.makeBinPath [
            pkgs.coreutils
            pkgs.gawk
            pkgs.gnugrep
            pkgs.gnused
          ]
        }:''${PATH:-}"
        ESP="${esp}"

        # 1. Install Visor assets and binary (preserve user-modified boot.conf)
        mkdir -p "$ESP/EFI/visor/drivers" "$ESP/EFI/systemd/drivers" "$ESP/EFI/BOOT"
        cp -a "${el2Assets}/visor/assets/." "$ESP/EFI/visor/"
        chmod -R u+w "$ESP/EFI/visor"
        install -Dm0644 "${el2Assets}/visor/visor_aa64.efi" "$ESP/EFI/visor/visor_aa64.efi"
        if [ ! -s "$ESP/EFI/visor/boot.conf" ]; then
          install -Dm0644 "${el2Assets}/visor/boot.conf" "$ESP/EFI/visor/boot.conf"
        fi

        # 2. Deploy EL2 UEFI drivers into BOTH Visor and systemd-boot driver dirs
        for drv in qebspilaa64.efi slbounceaa64.efi; do
          install -Dm0644 "${el2Assets}/el2/$drv" "$ESP/EFI/visor/drivers/$drv"
          install -Dm0644 "${el2Assets}/el2/$drv" "$ESP/EFI/systemd/drivers/$drv"
        done

        # 3. Deploy tcblaunch.exe at ESP root for slbounce
        install -Dm0644 "${el2Assets}/el2/tcblaunch.exe" "$ESP/tcblaunch.exe"

        # 4. Deploy ADSP/CDSP/SLPI firmware at ESP /firmware/... for qebspil
        mkdir -p "$ESP/firmware/qcom/sc8280xp/HUAWEI/gaokun3"
        for dsp in qcadsp8280.mbn qccdsp8280.mbn qcslpi8280.mbn; do
          install -Dm0644 \
            "${fw}/share/gaokun3/firmware-esp/firmware/qcom/sc8280xp/HUAWEI/gaokun3/$dsp" \
            "$ESP/firmware/qcom/sc8280xp/HUAWEI/gaokun3/$dsp"
        done

        # 5. Activate Visor at the UEFI fallback path (\EFI\BOOT\BOOTAA64.EFI)
        #    while keeping \EFI\systemd\systemd-bootaa64.efi intact as backup.
        install -Dm0644 "${el2Assets}/visor/visor_aa64.efi" "$ESP/EFI/BOOT/BOOTAA64.EFI"

        # 6. Remove any legacy extra debug/fallback entries so only the single main entry remains
        rm -f "$ESP/loader/entries/gaokun3-el1-fallback.conf" \
              "$ESP/loader/entries/gaokun3-el2-safe-display.conf"

        # 7. Pin Visor's default= to the main NixOS BLS entry ID
        default_conf="$(${pkgs.gawk}/bin/awk '$1 == "default" { print $2; exit }' "$ESP/loader/loader.conf" 2>/dev/null || true)"
        default_id="''${default_conf%.conf}"
        if [ -n "$default_id" ] && [[ "$default_id" != *"*"* ]]; then
          if ${pkgs.gnugrep}/bin/grep -q '^default=' "$ESP/EFI/visor/boot.conf"; then
            ${pkgs.gnused}/bin/sed -i "s|^default=.*|default=$default_id|" "$ESP/EFI/visor/boot.conf"
          else
            printf '\ndefault=%s\n' "$default_id" >> "$ESP/EFI/visor/boot.conf"
          fi
        fi

        ${lib.optionalString (!hasLocalInstall) ''
          # 8. On Live USB images, give the single boot entry a clean, standard "NixOS Live" title
          if [ -n "$default_conf" ] && [ -f "$ESP/loader/entries/$default_conf" ]; then
            ${pkgs.gnused}/bin/sed -i \
              -e 's|^title .*|title ${liveEntryTitle}|' \
              -e '/^version /d' \
              "$ESP/loader/entries/$default_conf"
          fi
        ''}
      '';
    };
  };
}
