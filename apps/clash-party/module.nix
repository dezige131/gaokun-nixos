# Clash Party + NixOS TUN mode integration (privileged systemd socket helper)
#
# - Clash Party runs TUN via a socket-activated root helper service
#   (`/run/clash-party/helper.sock`, `clash-party-helper.{socket,service}`).
# - Because `/nix/store` is group-writable (`1775`), Clash Party verifies root-owned
#   regular copies staged under `/var/lib/clash-party/{clash-party-helper,cores/*}`
#   with matching SHA-256 hashes, and verifies `/etc/systemd/system/clash-party-helper.*`
#   byte-for-byte against its expected unit templates (`unitUpToDate: true`).
# - `networking.firewall.checkReversePath = "loose"` prevents NixOS's strict rpfilter
#   from dropping TUN policy-routed return traffic (for Linux + Droidloom + KVM).
{
  clash-party-aur,
}:
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.clash-party;
  defaultPkg = pkgs.callPackage ./package.nix {
    clashPartyAur = clash-party-aur;
  };
  blessedHelper = "/var/lib/clash-party/clash-party-helper";

  # Exact byte-for-byte unit templates matching services/helper/src/systemd.rs
  helperUnits = pkgs.runCommand "clash-party-helper-units" { } ''
    mkdir -p "$out/lib/systemd/system"
    cat > "$out/lib/systemd/system/clash-party-helper.socket" <<'EOF'
[Unit]
Description=Clash Party Privileged Helper Socket

[Socket]
ListenStream=/run/clash-party/helper.sock
SocketUser=root
SocketGroup=${toString cfg.ownerGid}
SocketMode=0660
DirectoryMode=0755
Accept=no
Backlog=64

[Install]
WantedBy=sockets.target
EOF

    cat > "$out/lib/systemd/system/clash-party-helper.service" <<'EOF'
[Unit]
Description=Clash Party Privileged Helper Service
Requires=clash-party-helper.socket
After=clash-party-helper.socket nftables.service iptables.service
StartLimitIntervalSec=60
StartLimitBurst=5

[Service]
Type=simple
ExecStart="${blessedHelper}" serve
UMask=0007
Environment=CLASH_PARTY_HELPER_OWNER_UID=${toString cfg.ownerUid}
Environment=CLASH_PARTY_HELPER_OWNER_GID=${toString cfg.ownerGid}
Environment=CLASH_PARTY_HELPER_IDLE_TIMEOUT=20s
KillMode=control-group
TimeoutStopSec=8s
Restart=on-failure
RestartSec=2s
EOF
  '';
in
{
  options.services.clash-party = {
    enable = lib.mkEnableOption "Clash Party proxy client with NixOS TUN socket helper";

    package = lib.mkOption {
      type = lib.types.package;
      default = defaultPkg;
      description = "Clash Party package derivation to install.";
    };

    tunHelper.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable declarative clash-party-helper.{socket,service} and loose rpfilter for TUN mode.";
    };

    ownerUid = lib.mkOption {
      type = lib.types.int;
      default = 1000;
      description = "UID allowed to talk to /run/clash-party/helper.sock.";
    };

    ownerGid = lib.mkOption {
      type = lib.types.int;
      default = 100;
      description = "GID allowed to talk to /run/clash-party/helper.sock (default: users=100).";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      cfg.package
    ];

    networking.firewall.checkReversePath = lib.mkIf cfg.tunHelper.enable (lib.mkDefault "loose");

    system.activationScripts.clash-party-helper = lib.mkIf cfg.tunHelper.enable (
      lib.stringAfter [ "var" ] ''
        ${pkgs.coreutils}/bin/install -d -m 0755 -o root -g root /var/lib/clash-party /var/lib/clash-party/cores
        ${pkgs.coreutils}/bin/install -m 0755 -o root -g root \
          "${cfg.package}/opt/clash-party/resources/helper/clash-party-helper" \
          "${blessedHelper}"
        for c in mihomo mihomo-alpha mihomo-smart; do
          if [ -f "${cfg.package}/opt/clash-party/resources/sidecar/$c" ]; then
            ${pkgs.coreutils}/bin/install -m 0755 -o root -g root \
              "${cfg.package}/opt/clash-party/resources/sidecar/$c" \
              "/var/lib/clash-party/cores/$c"
          fi
        done
      ''
    );

    systemd.packages = lib.mkIf cfg.tunHelper.enable [ helperUnits ];
    systemd.sockets.clash-party-helper = lib.mkIf cfg.tunHelper.enable {
      wantedBy = [ "sockets.target" ];
    };
    systemd.services.clash-party-helper = lib.mkIf cfg.tunHelper.enable {
      path = [
        pkgs.iproute2
        pkgs.iptables
        pkgs.nftables
      ];
    };
  };
}
