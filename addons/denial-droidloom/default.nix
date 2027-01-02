# Standalone NixOS module for integrating Denial (Wayland compositor) and
# Droidloom (Android apps in native Wayland windows) onto Huawei MateBook E Go
# (gaokun3 / SC8280XP / aarch64-linux), plus optional gaokun3-dev/mesa Turnip
# patches and Linux 7.4 Rust Binder kernel support.
#
# All Denial and Droidloom versions & SHA256 hashes are read purely from the
# `denial-aarch64-db` and `droidloom-aarch64-db` flake inputs — just run
# `nix flake update` like any normal NixOS flake!
{
  denial-aarch64-db,
  denial-phone-aarch64-db,
  droidloom-aarch64-db,
}:
{
  self,
  config,
  lib,
  pkgs,
  ...
}:

let
  cfgDenial = config.gaokun3.denial;
  cfgDroidloom = config.gaokun3.droidloom;
  cfgMesa = config.gaokun3.mesa;

  denialPkg = pkgs.callPackage ./pkgs/denial.nix {
    denialDb = denial-aarch64-db;
    withPluginManager = cfgDenial.plugins.enable;
  };

  hasDenialApps =
    cfgDenial.apps.files.enable || cfgDenial.apps.gallery.enable || cfgDenial.apps.camera.enable;

  denialAppsPkg = pkgs.callPackage ./pkgs/denial-apps.nix {
    denialPhoneDb = denial-phone-aarch64-db;
    withFiles = cfgDenial.apps.files.enable;
    withGallery = cfgDenial.apps.gallery.enable;
    withCamera = cfgDenial.apps.camera.enable;
  };

  braunPkg = pkgs.callPackage ./pkgs/braun.nix {
    denialPhoneDb = denial-phone-aarch64-db;
    libcamera-gaokun = pkgs.libcamera-gaokun or null;
  };

  droidloomPkg = pkgs.callPackage ./pkgs/droidloom.nix {
    droidloomDb = droidloom-aarch64-db;
    inherit (cfgDroidloom) gapps;
    withGui = cfgDroidloom.gui;
  };

  droidloomPwLocationShim = pkgs.callPackage ./pkgs/droidloom-pw-location-shim.nix { };

  gaokun3MesaPkg = import ./pkgs/mesa-gaokun3.nix { inherit pkgs; };

  gaokun3Sources = pkgs.gaokun3Sources or (pkgs.callPackage (self + "/pkgs/sources.nix") { });
  baseConfigFile =
    if builtins.pathExists (self + "/pkgs/kernel/gaokun3.config") then
      self + "/pkgs/kernel/gaokun3.config"
    else
      self + "/pkgs/gaokun3.config";
  baseKernelPatch =
    if builtins.pathExists (self + "/pkgs/kernel/patches/0001-fpcmd-fte7001-retry.patch") then
      self + "/pkgs/kernel/patches/0001-fpcmd-fte7001-retry.patch"
    else if builtins.pathExists (self + "/pkgs/patches/0001-fpcmd-fte7001-retry.patch") then
      self + "/pkgs/patches/0001-fpcmd-fte7001-retry.patch"
    else
      null;
  binderKernel = import ./pkgs/kernel-binder.nix {
    inherit pkgs baseConfigFile baseKernelPatch;
    kernelSrc = gaokun3Sources.linux;
  };
in
{
  options.gaokun3 = {
    denial = {
      enable = lib.mkEnableOption "Denial Wayland compositor & Flutter/GPUI desktop shell (aarch64)";

      plugins.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Install Denial Plugin Manager (`denial-plugins`, build kit, and
          matching Dart SDK) so Settings' Plugins page and `denial-plugins` CLI
          can install, develop, and hot-swap Denial desktop shell plugins out of
          the box.
        '';
      };

      apps = {
        files.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Install Denial's native GPUI file manager (`denial-app-files`).";
        };
        gallery.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Install Denial's native GPUI photo & video gallery (`denial-app-gallery`).";
        };
        camera.enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = ''
            Install Denial's native GPUI camera app (`denial-app-camera`) and
            the Qualcomm `qcom-camss` camera service (`braun`) with Gaokun3
            sensor profiles (`ov13b10` + `hi846`).
          '';
        };
      };

      polkitAgent = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Run Denial's built-in PolicyKit authentication agent inside Denial sessions.";
        };
        command = lib.mkOption {
          type = lib.types.str;
          default = "${denialPkg}/bin/denial-polkit-agent";
          description = "Executable path for the Denial PolicyKit agent.";
        };
      };

      ddc.enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable I2C device access for external monitor DDC/CI controls in Denial.";
      };
    };

    droidloom = {
      enable = lib.mkEnableOption "Droidloom Android-in-Wayland runtime (aarch64)";

      gapps = lib.mkEnableOption "Google Play services & Play Store (must be chosen before first Android start)";

      gui = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Install the optional GPUI Droidloom manager window (droidloom-gui).";
      };

      autoStart = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Automatically start the Droidloom Android container on graphical login.
          Disabled by default so desktop login is not slowed down by Android cold boot;
          start on demand via `droidloomctl start`, Droidloom GUI, or launching any Android app.
        '';
      };

      enableBinderKernel = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Rebuild the Gaokun3 Linux 7.4 EL2 kernel with CONFIG_RUST=y,
          CONFIG_ANDROID_BINDER_IPC_RUST=y, and CONFIG_SCHEDSTATS=y (required
          by Droidloom because Linux 7.4 removed the legacy C binder driver).
          Disable temporarily if you want to install packages first without a kernel rebuild.
        '';
      };
    };

    mesa = {
      useGaokun3Mesa = lib.mkEnableOption ''
        Use Mesa patched with gaokun3-dev/mesa (mesa-26.3.3-gaokun3) Freedreno/Turnip a6xx fixes
        (a6xx preemption + realtime queue priority, NV12/P010 2D paths, Genshin/semaphore fixes).
        Applied only to hardware.graphics.package so KDE/Qt6 packages do not rebuild
      '';
    };
  };

  config = lib.mkMerge [
    # -------------------------------------------------------------------------
    # 1. Denial Wayland Compositor (coexists cleanly with KDE Plasma 6 in SDDM)
    # -------------------------------------------------------------------------
    (lib.mkIf cfgDenial.enable {
      environment.systemPackages =
        [
          denialPkg
          pkgs.zenity
        ]
        ++ lib.optional hasDenialApps denialAppsPkg
        ++ lib.optional cfgDenial.apps.camera.enable braunPkg;

      fonts.packages = [
        pkgs.source-han-sans
        pkgs.noto-fonts-color-emoji
      ];

      services.displayManager.sessionPackages = [ denialPkg ];
      services.graphical-desktop.enable = true;

      security.polkit.enable = true;
      security.rtkit.enable = true;
      hardware.i2c.enable = lib.mkDefault cfgDenial.ddc.enable;
      programs.dconf.enable = lib.mkDefault true;
      programs.xwayland.enable = lib.mkDefault true;

      services.dbus.packages =
        [ denialPkg ] ++ lib.optional cfgDenial.apps.camera.enable braunPkg;
      systemd.packages =
        [ denialPkg ] ++ lib.optional cfgDenial.apps.camera.enable braunPkg;

      users.groups = lib.mkIf cfgDenial.apps.camera.enable {
        braun = { };
      };
      users.users = lib.mkIf cfgDenial.apps.camera.enable {
        braun = {
          isSystemUser = true;
          group = "braun";
          description = "Braun camera service";
          extraGroups = [
            "video"
            "render"
          ];
        };
      };

      # Ensure braun finds sensor profiles at its compiled-in /usr/share/braun/sensors path
      # (and install Gaokun3 factory colour + 17x13 LSC calibrations under /etc/braun).
      systemd.tmpfiles.rules = lib.mkIf cfgDenial.apps.camera.enable [
        "L+ /usr/share/braun/sensors - - - - ${braunPkg}/share/braun/sensors"
      ];
      environment.etc."braun/ov13b10.toml" =
        lib.mkIf (cfgDenial.apps.camera.enable && (pkgs.libcamera-gaokun or null) != null)
          {
            source = lib.mkDefault "${braunPkg}/share/braun/calibrations/ov13b10.toml";
          };
      environment.etc."braun/hi846.toml" =
        lib.mkIf (cfgDenial.apps.camera.enable && (pkgs.libcamera-gaokun or null) != null)
          {
            source = lib.mkDefault "${braunPkg}/share/braun/calibrations/hi846.toml";
          };

      # Ensure Denial's default local wallpaper and user applications folders exist out of the box
      systemd.user.tmpfiles.rules = [
        "d %h/Pictures/Wallpapers 0755 - - -"
        "d %h/.local/share/applications 0755 - - -"
      ];

      # On NixOS, /run/current-system is a symlink into an immutable /nix/store
      # directory, so Denial's inotify watch on /run/current-system/sw/share/applications
      # stays bound to the previous generation's inode across `nixos-rebuild switch`.
      # Triggering a transient .desktop event in the watched user applications dir
      # after activation prompts Denial's launcher to rescan all XDG_DATA_DIRS live.
      system.userActivationScripts.denialLauncherRescan = {
        deps = [ "tmpfiles" ];
        text = ''
          if [ -S "''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/denial/control.sock" ]; then
            appdir="''${XDG_DATA_HOME:-$HOME/.local/share}/applications"
            mkdir -p "$appdir"
            marker="$appdir/.denial-nixos-rescan.desktop"
            touch "$marker" && rm -f "$marker"
          fi
        '';
      };

      environment.etc."systemd/system-sleep/denial-suspend-mode".source =
        "${denialPkg}/lib/systemd/system-sleep/denial-suspend-mode";
      environment.etc."geoclue/conf.d/90-denial.conf".source =
        "${denialPkg}/etc/geoclue/conf.d/90-denial.conf";
      # On Qualcomm msm_dpu (SC8280XP), SDDM's kwin_wayland leaves the primary
      # DRM plane at zpos=255 (normalized-zpos=1) while overlay and cursor
      # planes stay at zpos=0 (normalized-zpos=0), and Denial does not reprogram
      # plane zpos. As a result, hardware overlay/underlay promotion hides the
      # desktop shell behind the wallpaper, and the hardware cursor plane
      # (plane-6) renders invisibly behind the opaque primary framebuffer.
      # Disabling hardware plane promotion and the hardware cursor plane keeps
      # both the desktop shell and mouse cursor composited cleanly onto the
      # primary 120Hz Vulkan Impeller plane.
      environment.etc."denial/session.conf".text = lib.mkDefault ''
        # Gaokun3 (SC8280XP / msm_dpu): avoid primary zpos=255 covering overlay & cursor zpos=0
        export DENIAL_PLANES=off
        export DENIAL_NO_HARDWARE_CURSOR=1
        # Use mobile shell profile on this tablet so touch/stylus taps automatically open the OSK
        export DENIAL_SHELL_PROFILE=mobile
      '';
      environment.etc."denial/outputs.conf".text = lib.mkDefault ''
        # Huawei MateBook E Go (gaokun3) 12.35" 1600x2560 portrait panel:
        # 2.0x HiDPI scaling (1280x800 logical, crisp integer scaling for touch).
        # Do NOT set transform=DSI-1,270 here: Denial composes outputs.conf's
        # transform as a permanent baseline ON TOP of iio-sensor-proxy's
        # sensor_rotation, while ACCEL_MOUNT_MATRIX already aligns the sensor
        # to the native portrait panel (matching systemd 60-sensor.hwdb and
        # KWin, reporting right-up -> Rotate270 in normal landscape). Setting
        # transform=270 here would add an extra +90° CW to every orientation.
        primary=DSI-1
        scale=DSI-1,2.0
      '';
      # Denial applies a 1.25x handheld shell UI scale to DSI-* panels when
      # scale > 1.0, shrinking gaokun3's 12.35" desktop top bar so the right-side
      # battery pill collides with the centered workspace indicator. Pin DSI-1's
      # default shell scale to 1.0 (100%) and unlock automatic orientation by
      # default (so Denial starts upright in landscape via iio-sensor-proxy and
      # rotates accurately in all four directions) via Denial's XDG system
      # defaults layer; mode = "0644" is required because deniald opens
      # settings.json with O_NOFOLLOW and rejects NixOS's default /etc symlinks.
      environment.etc."xdg/denial/settings.json" = {
        mode = "0644";
        text = lib.mkDefault ''
          {
            "appearance": {
              "shellScales": {
                "DSI-1": 1.0
              }
            },
            "rotationLock": {
              "enabled": false
            }
          }
        '';
      };

      systemd.user.services.denial-polkit-agent = {
        enable = cfgDenial.polkitAgent.enable;
        description = "PolicyKit authentication agent for Denial";
        documentation = [ "https://github.com/denialwm/denial" ];
        wantedBy = [ "denial-session.target" ];
        partOf = [ "denial-session.target" ];
        after = [ "graphical-session-pre.target" ];
        serviceConfig = {
          ExecStart = [
            ""
            cfgDenial.polkitAgent.command
          ];
          Restart = "on-failure";
          RestartSec = "250ms";
        };
      };

      xdg.portal = {
        enable = lib.mkDefault true;
        wlr = {
          enable = true;
          settings.screencast = {
            chooser_type = "dmenu";
            chooser_cmd = "GDK_DEBUG=no-portals ${pkgs.zenity}/bin/zenity --list --title='Share your screen' --text='Choose a source to share' --column='Source' --width=520 --height=320";
          };
        };
        extraPortals = [
          denialPkg
          pkgs.xdg-desktop-portal-gtk
        ];
        config.denial = {
          default = [ "gtk" ];
          "org.freedesktop.impl.portal.Settings" = [
            "denial"
            "gtk"
          ];
          "org.freedesktop.impl.portal.Access" = [
            "denial"
            "gtk"
          ];
          "org.freedesktop.impl.portal.AppChooser" = [
            "denial"
            "gtk"
          ];
          "org.freedesktop.impl.portal.FileChooser" = [
            "denial"
            "gtk"
          ];
          "org.freedesktop.impl.portal.RemoteDesktop" = "denial";
          "org.freedesktop.impl.portal.Inhibit" = "denial";
          "org.freedesktop.impl.portal.ScreenCast" = "wlr";
          "org.freedesktop.impl.portal.Screenshot" = "wlr";
        };
      };
    })

    # -------------------------------------------------------------------------
    # 2. Droidloom Android-in-Wayland Runtime
    # -------------------------------------------------------------------------
    (lib.mkIf cfgDroidloom.enable {
      environment.systemPackages = [
        droidloomPkg
        pkgs.android-tools
        pkgs.e2fsprogs
        pkgs.gnutar
        pkgs.iproute2
        pkgs.iptables
        pkgs.nftables
        pkgs.zstd
      ];

      systemd.packages = [ droidloomPkg ];
      services.udev.packages = [ droidloomPkg ];
      security.polkit.enable = true;
      services.pipewire.enable = lib.mkDefault true;

      boot.kernelModules = [
        "veth"
        "nf_tables"
        "overlay"
        "squashfs"
        "fuse"
      ];

      systemd.mounts = [
        {
          what = "${droidloomPkg}/lib/droidloom";
          where = "/usr/lib/droidloom";
          type = "none";
          options = "bind,ro";
          wantedBy = [ "local-fs.target" ];
          mountConfig.LazyUnmount = true;
        }
      ];

      systemd.tmpfiles.rules =
        [
          "L+ /usr/share/droidloom - - - - ${droidloomPkg}/share/droidloom"
        ]
        ++ map (name: "L+ /usr/bin/${name} - - - - ${droidloomPkg}/bin/${name}") (
          [
            "droidloom-applications"
            "droidloom-audio"
            "droidloom-devices"
            "droidloom-doctor"
            "droidloom-gpu-server"
            "droidloom-supervisor"
            "droidloom-wayland"
            "droidloomctl"
            "droidloomd"
          ]
          ++ lib.optional cfgDroidloom.gui "droidloom-gui"
        );

      systemd.user.services.droidloom = {
        enableDefaultPath = false;
        restartIfChanged = false;
        wantedBy = lib.mkIf cfgDroidloom.autoStart [ "graphical-session.target" ];
      };

      systemd.user.services.droidloom-devices = {
        environment.LD_PRELOAD = "${droidloomPwLocationShim}/lib/libdroidloom-pw-location-shim.so";
      };

      systemd.services.droidloomd = {
        path = [ "/run/current-system/sw" ];
        restartIfChanged = false;
      };
    })

    # -------------------------------------------------------------------------
    # 3. Linux 7.4 Rust Binder kernel (required for Droidloom binderfs)
    #    Priority 90 overrides mkDefault (1000) in hardware/gaokun3/kernel.nix,
    #    while still letting #gaokun3-calamares's mkForce (50) reuse an
    #    already-built running kernel during quick rebuilds.
    # -------------------------------------------------------------------------
    (lib.mkIf (cfgDroidloom.enable && cfgDroidloom.enableBinderKernel) {
      boot.kernelPackages = lib.mkOverride 90 (pkgs.linuxPackagesFor binderKernel);
    })

    # -------------------------------------------------------------------------
    # 4. Optional gaokun3-dev/mesa Turnip a6xx override (zero KDE/Qt6 rebuild!)
    # -------------------------------------------------------------------------
    (lib.mkIf cfgMesa.useGaokun3Mesa {
      hardware.graphics.package = lib.mkForce gaokun3MesaPkg;
    })
  ];
}
