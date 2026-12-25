# FlClash + NixOS TUN mode integration (declarative flclash-helper.service)
#
# - FlClash runs TUN via a root helper daemon (`FlClashHelperService`) listening on
#   `/run/flclash/helper.sock`, validating peer UID/GID (`FLCLASH_HELPER_OWNER_UID` /
#   `FLCLASH_HELPER_OWNER_GID`) and verifying the SHA-256 of the sibling `FlClashCore`.
# - Provisioning the systemd unit declaratively makes TUN work out of the box on NixOS
#   without attempting to write into read-only `/etc/systemd/system`.
# - `networking.firewall.checkReversePath = "loose"` prevents NixOS's strict rpfilter
#   from dropping TUN policy-routed traffic (for Linux + Droidloom + KVM).
{
  flclash-aur,
}:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.flclash;
  defaultPkg = pkgs.callPackage ./package.nix {
    flclashAur = flclash-aur;
  };
in
{
  options.services.flclash = {
    enable = lib.mkEnableOption "FlClash proxy client with NixOS TUN support";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPkg;
      description = "FlClash package derivation to install.";
    };

    tunHelper.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable declarative flclash-helper.service and loose rpfilter for TUN mode.";
    };

    ownerUid = lib.mkOption {
      type = lib.types.int;
      default = 1000;
      description = "UID allowed to talk to /run/flclash/helper.sock.";
    };

    ownerGid = lib.mkOption {
      type = lib.types.int;
      default = 100;
      description = "GID allowed to talk to /run/flclash/helper.sock (default: users=100).";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package
    ];

    networking.firewall.checkReversePath = lib.mkIf cfg.tunHelper.enable (lib.mkDefault "loose");

    systemd.services.flclash-helper = lib.mkIf cfg.tunHelper.enable {
      description = "FlClash Helper starts the FlClash Core with the privileges TUN mode needs.";
      after = [
        "nftables.service"
        "iptables.service"
      ];
      wantedBy = [ "multi-user.target" ];
      path = [
        pkgs.iproute2
        pkgs.iptables
        pkgs.nftables
      ];
      environment = {
        FLCLASH_HELPER_OWNER_UID = toString cfg.ownerUid;
        FLCLASH_HELPER_OWNER_GID = toString cfg.ownerGid;
      };
      serviceConfig = {
        Type = "simple";
        ExecStart = ''"${cfg.package}/opt/FlClash/FlClashHelperService"'';
        Group = toString cfg.ownerGid;
        RuntimeDirectory = "flclash";
        RuntimeDirectoryMode = "0755";
        Restart = "on-failure";
        RestartSec = "5";
      };
      startLimitIntervalSec = 60;
      startLimitBurst = 5;
    };
  };
}
