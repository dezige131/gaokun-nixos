{
  pkgs,
  ...
}:

let
  ucmDir = "${pkgs.gaokun3-ucm-conf}/share/alsa/ucm2";
in
{
  # Ensure lpasscc_sc8280xp loads before pinctrl_sc8280xp_lpass_lpi
  boot.extraModprobeConfig = ''
    softdep pinctrl_sc8280xp_lpass_lpi pre: lpasscc_sc8280xp
  '';

  # Point ALSA UCM2 (PipeWire, WirePlumber, alsaucm, desktop apps) at our
  # Gaokun3-patched UCM2 tree without triggering any alsa-lib rebuild.
  environment.variables.ALSA_CONFIG_UCM2 = ucmDir;
  environment.sessionVariables.ALSA_CONFIG_UCM2 = ucmDir;

  systemd.user.services.wireplumber.environment.ALSA_CONFIG_UCM2 = ucmDir;
  systemd.user.services.pipewire.environment.ALSA_CONFIG_UCM2 = ucmDir;
  systemd.user.services.pipewire-pulse.environment.ALSA_CONFIG_UCM2 = ucmDir;

  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
    wireplumber = {
      enable = true;
      extraConfig."51-gaokun-audio" = {
        "monitor.alsa.rules" = [
          {
            matches = [
              {
                "device.name" = "alsa_card.platform-sound";
                "alsa.card_name" = "SC8280XP-HUAWEI-GAOKUN3";
              }
            ];
            actions = {
              "update-props" = {
                "api.alsa.soft-mixer" = true;
              };
            };
          }
        ];
      };
    };
  };

  security.rtkit.enable = true;
}
