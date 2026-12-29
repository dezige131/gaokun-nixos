{
  lib,
  pkgs,
  nixpkgs,
  gaokun3-linux ? null,
  libfprint-gaokun-src ? null,
  gaokun3-drivers ? null,
  ...
}:

let
  hasLocalInstall = builtins.pathExists ./local-install.nix;
  gaokun3LinuxMakefile =
    if gaokun3-linux != null && builtins.pathExists "${gaokun3-linux}/Makefile" then
      pkgs.writeTextDir "Makefile" (
        lib.concatStringsSep "\n" (
          lib.take 10 (lib.splitString "\n" (builtins.readFile "${gaokun3-linux}/Makefile"))
        )
        + "\n"
      )
    else
      null;

  # Curated /usr/share/fonts directory for Linux ARM64 Flutter (< 3.50) apps
  # (e.g. PiliPlus on flutter347, LocalSend on flutter341) whose prebuilt
  # libflutter_linux_gtk.so lacks fontconfig (flutter/flutter#180235) and falls
  # back to SkFontMgr_New_Custom_Directory("/usr/share/fonts/").
  #
  # Because SkFontMgr_Custom::onMatchFamilyStyleCharacter() unconditionally
  # returns nullptr, apps that leave fontFamily unset (such as PiliPlus) can
  # ONLY resolve fonts whose family name matches Flutter's hardcoded Linux
  # default list: Ubuntu, Adwaita Sans, Cantarell, DejaVu Sans, Liberation Sans,
  # Arial. We keep this directory strictly separate from fontconfig (/etc/fonts),
  # exclude CFF2 variable fonts, and alias:
  #   - Cantarell & Arial (shared-table .ttc) -> static Noto Sans CJK SC
  #     (placed before DejaVu Sans so both Material blackHelsinki and bare
  #     TextStyle(fontFamily: null) widgets like AlertDialog/SnackBar render CJK)
  #   - Liberation Sans (after Cantarell & DejaVu Sans) -> Noto Color Emoji
  flutterArm64Fonts =
    pkgs.runCommand "gaokun3-flutter-arm64-fonts"
      {
        nativeBuildInputs = [ pkgs.python3 ];
      }
      ''
        mkdir -p "$out"

        # Symlink static fonts (skip CFF2 VF fonts and huge dead-script sets
        # so Flutter startup scanning stays fast and deterministic).
        for src in \
          "${pkgs.dejavu_fonts}/share/fonts/truetype"/DejaVuSans*.ttf \
          "${pkgs.dejavu_fonts}/share/fonts/truetype"/DejaVuSerif*.ttf \
          "${pkgs.jetbrains-mono}/share/fonts/truetype"/JetBrainsMono-*.ttf \
          "${pkgs.noto-fonts}/share/fonts/noto"/NotoSans.ttf \
          "${pkgs.noto-fonts}/share/fonts/noto"/NotoSans-Italic.ttf \
          "${pkgs.noto-fonts}/share/fonts/noto"/NotoSerif.ttf \
          "${pkgs.noto-fonts}/share/fonts/noto"/NotoSerif-Italic.ttf \
          "${pkgs.noto-fonts-cjk-sans-static}/share/fonts/opentype/noto-cjk"/NotoSansCJK-*.ttc \
          "${pkgs.noto-fonts-cjk-serif-static}/share/fonts/opentype/noto-cjk"/NotoSerifCJK-*.ttc \
          "${pkgs.noto-fonts-color-emoji}/share/fonts/noto"/NotoColorEmoji.ttf; do
          [ -e "$src" ] && ln -sf "$src" "$out/"
        done

        PYTHONPATH="${pkgs.python3Packages.fonttools}/${pkgs.python3.sitePackages}" \
          python3 - "${pkgs.noto-fonts-cjk-sans-static}/share/fonts" "${pkgs.noto-fonts-color-emoji}/share/fonts" "$out" <<'PYEOF'
        import glob
        import os
        import sys
        from fontTools.ttLib import TTCollection, TTFont

        cjk_root, emoji_root, out_dir = sys.argv[1:4]

        def set_family(font, family, style):
            name_table = font["name"]
            keep_ids = {0, 3, 5, 7, 8, 9, 10, 11, 12, 13, 14}
            name_table.names = [r for r in name_table.names if r.nameID in keep_ids]
            full_name = f"{family} {style}" if style != "Regular" else family
            ps_name = "-".join(["".join(family.split()), style])
            for plat, enc, lang in ((3, 1, 0x0409), (1, 0, 0)):
                name_table.setName(family, 1, plat, enc, lang)
                name_table.setName(style, 2, plat, enc, lang)
                name_table.setName(full_name, 4, plat, enc, lang)
                name_table.setName(ps_name, 6, plat, enc, lang)
                name_table.setName(family, 16, plat, enc, lang)
                name_table.setName(style, 17, plat, enc, lang)

        def find_sc_index(ttc_path):
            ttc = TTCollection(ttc_path, lazy=True)
            try:
                for idx, font in enumerate(ttc.fonts):
                    nt = font["name"]
                    names = {nt.getDebugName(1), nt.getDebugName(16)}
                    if any(n and "Noto Sans CJK SC" in n for n in names):
                        return idx
            finally:
                for font in ttc.fonts:
                    font.close()
            return 2

        for style in ("Regular", "Medium", "Bold"):
            matches = glob.glob(os.path.join(cjk_root, "**", f"NotoSansCJK-{style}.ttc"), recursive=True)
            if not matches:
                raise RuntimeError(f"NotoSansCJK-{style}.ttc not found under {cjk_root}")
            src = matches[0]
            sc_idx = find_sc_index(src)
            ttc = TTCollection()
            for alias in ("Cantarell", "Arial"):
                f = TTFont(src, fontNumber=sc_idx, lazy=True)
                set_family(f, alias, style)
                ttc.fonts.append(f)
            ttc.save(os.path.join(out_dir, f"FlutterFallback-CJK-{style}.ttc"), shareTables=True)
            for f in ttc.fonts:
                f.close()

        emoji_matches = glob.glob(os.path.join(emoji_root, "**", "NotoColorEmoji.ttf"), recursive=True)
        if not emoji_matches:
            raise RuntimeError(f"NotoColorEmoji.ttf not found under {emoji_root}")
        ef = TTFont(emoji_matches[0], lazy=True)
        set_family(ef, "Liberation Sans", "Regular")
        ef.save(os.path.join(out_dir, "FlutterFallback-Emoji-LiberationSans.ttf"))
        ef.close()
        PYEOF
      '';
in
{
  imports = [
    ./filesystems.nix
    ../../hardware/gaokun3
  ]
  ++ lib.optional hasLocalInstall ./local-install.nix;

  networking = {
    hostName = lib.mkDefault "nixos";
    networkmanager.enable = true;
  };

  # Time zone & internationalization (English + Chinese UTF-8 + fcitx5)
  time.timeZone = "Asia/Shanghai";
  i18n = {
    defaultLocale = "zh_CN.UTF-8";
    # Use prebuilt full glibcLocales from cache.nixos.org (includes zh_CN.UTF-8 & en_US.UTF-8)
    supportedLocales = [ "all" ];
    extraLocaleSettings = {
      LC_ALL = "zh_CN.UTF-8";
    };
    inputMethod = {
      enable = true;
      type = "fcitx5";
      # Native Wayland text-input protocol (waylandFrontend) does not use legacy GTK3 IM cache
      enableGtk3 = false;
      fcitx5 = {
        waylandFrontend = true;
        addons = with pkgs; [
          fcitx5-rime
          qt6Packages.fcitx5-chinese-addons
        ];
      };
    };
  };

  fonts = {
    # Disable nixpkgs default font bundle because graphical-desktop.nix enables
    # it and pulls in CFF2 variable CJK fonts (NotoSansCJK-VF.otf.ttc), which
    # break Flutter/Skia glyph rendering. Keep all non-VF default fonts below.
    enableDefaultPackages = false;
    packages = with pkgs; [
      dejavu_fonts
      freefont_ttf
      gyre-fonts
      liberation_ttf
      unifont
      noto-fonts
      # Static CJK fonts instead of CFF2 variable fonts (NotoSansCJK-VF.otf.ttc).
      noto-fonts-cjk-sans-static
      noto-fonts-cjk-serif-static
      noto-fonts-color-emoji
      jetbrains-mono
    ];
    fontconfig.defaultFonts = {
      sansSerif = [
        "Noto Sans"
        "Noto Sans CJK SC"
        "Source Han Sans SC"
      ];
      serif = [
        "Noto Serif"
        "Noto Serif CJK SC"
      ];
      monospace = [
        "JetBrains Mono"
        "Noto Sans Mono CJK SC"
      ];
      emoji = [ "Noto Color Emoji" ];
    };
  };

  # KDE Plasma 6 (Wayland, pure Qt6, trimmed preinstalled apps) + SDDM on Wayland
  # (required for DRM panel orientation and ready for future Wayland compositors
  # such as denialwm/denial).
  services = {
    desktopManager.plasma6 = {
      enable = true;
      enableQt5Integration = false;
    };
    displayManager.sddm = {
      enable = true;
      wayland.enable = true;
      settings = {
        General.InputMethod = "";
        Wayland.CompositorCommand = lib.concatStringsSep " " [
          "${lib.getBin pkgs.kdePackages.kwin}/bin/kwin_wayland"
          "--no-global-shortcuts"
          "--no-kactivities"
          "--no-lockscreen"
          "--locale1"
          "--inputmethod"
          "${pkgs.kdePackages.plasma-keyboard}/bin/plasma-keyboard"
        ];
      };
    };
    orca.enable = false;
    openssh = {
      enable = true;
      settings = {
        PasswordAuthentication = true;
        PermitRootLogin = "no";
      };
    };
  };

  # Exclude unused KDE preinstalled apps (keep konsole, dolphin, ark, spectacle,
  # and touch keyboard / auto-rotation components).
  environment.plasma6.excludePackages = with pkgs.kdePackages; [
    elisa
    okular
    gwenview
    kate
    khelpcenter
    krdp
    qrca
    discover
    baloo-widgets
    dolphin-plugins
  ];

  # Pre-warm kwin_wayland and Mesa shared libraries into the Linux page cache
  # before SDDM starts its hardcoded 15-second Wayland socket watcher timeout
  # (prevents repeated kwin_wayland kills when cold-booting from slow USB 2.0).
  systemd.services.display-manager.serviceConfig = {
    TimeoutStartSec = "180s";
    ExecStartPre =
      let
        prewarm = pkgs.writeShellScript "gaokun3-prewarm-kwin" ''
          set +e
          bins=(
            "${pkgs.kdePackages.kwin}/bin/.kwin_wayland-wrapped"
            "${pkgs.kdePackages.sddm.unwrapped}/bin/sddm-greeter-qt6"
          )
          {
            for b in "''${bins[@]}"; do
              [ -r "$b" ] && echo "$b"
              ${pkgs.glibc.bin}/bin/ldd "$b" 2>/dev/null | ${pkgs.gawk}/bin/awk '/=> \// { print $3 }'
            done
            ${pkgs.findutils}/bin/find "${pkgs.kdePackages.kwin}/lib/qt-6/plugins" -type f -name '*.so*' 2>/dev/null
            for p in /run/opengl-driver/lib/libgallium-*.so /run/opengl-driver/lib/libEGL_mesa.so* /run/opengl-driver/lib/libgbm.so* /run/opengl-driver/lib/libGLX_mesa.so* /run/opengl-driver/lib/dri/*.so; do
              [ -r "$p" ] && echo "$p"
            done
          } | ${pkgs.coreutils}/bin/sort -u | while IFS= read -r f; do
            ${pkgs.coreutils}/bin/cat "$f" >/dev/null 2>&1 || true
          done
          exit 0
        '';
      in
      "-${prewarm}";
  };

  # KVM / QEMU / libvirt virtualization host stack (powered by direct EL2 boot)
  virtualisation = {
    libvirtd = {
      enable = true;
      qemu = {
        package = pkgs.qemu_kvm;
        runAsRoot = true;
        swtpm.enable = true;
      };
    };
    spiceUSBRedirection.enable = true;
  };

  programs = {
    # Disable KDE PIM (Akonadi + MariaDB), which otherwise bootstraps a 120+ MB
    # InnoDB database on first login and severely stalls slow USB flash drives.
    kde-pim.enable = false;
    # Required by Calamares (kpmcore graphical partitioner)
    partition-manager.enable = true;
    virt-manager.enable = true;
    firefox.enable = true;
  };

  # Required for Calamares GUI elevation via pkexec
  security.polkit.enablePkexecWrapper = true;

  # On Live USB only, allow wheel users to launch the NixOS graphical installer
  # without an extra Polkit password prompt, keep journald in RAM (zero USB 2.0
  # log flushes), and skip the KSplash screen so the desktop appears immediately.
  security.polkit.extraConfig = lib.mkIf (!hasLocalInstall) ''
    polkit.addRule(function(action, subject) {
      if (action.id == "io.calamares.gaokun3.pkexec" && subject.isInGroup("wheel")) {
        return polkit.Result.YES;
      }
    });
  '';

  services.journald.settings.Journal = lib.mkIf (!hasLocalInstall) {
    Storage = "volatile";
    RuntimeMaxUse = "64M";
  };

  environment.etc."xdg/ksplashrc" = lib.mkIf (!hasLocalInstall) {
    text = ''
      [KSplash]
      Engine=none
      Theme=None
    '';
  };

  # Disable Baloo background file indexing by default to prevent heavy random
  # write stalls when running from USB media (can still be re-enabled in System Settings).
  environment.etc."xdg/baloofilerc".text = ''
    [Basic Settings]
    Indexing-Enabled=false
  '';

  # Keep XDG user directories in English (Desktop, Downloads, Pictures, ...)
  # even when the system UI locale is zh_CN.UTF-8, so terminal paths stay
  # convenient, Dolphin's default Places bind to English paths on first login,
  # and apps expecting ~/Pictures/Wallpapers (e.g. Denial) work out of the box.
  systemd.user.services.xdg-user-dirs = {
    description = "Create standard English XDG user directories";
    before = [ "graphical-session-pre.target" ];
    wantedBy = [ "default.target" ];
    serviceConfig = {
      Type = "oneshot";
      Environment = [ "LC_ALL=C.UTF-8" ];
      ExecStart = "${pkgs.xdg-user-dirs}/bin/xdg-user-dirs-update";
    };
  };

  environment.etc."xdg/autostart/xdg-user-dirs.desktop".text = ''
    [Desktop Entry]
    Type=Application
    Name=User folders update
    TryExec=${pkgs.xdg-user-dirs}/bin/xdg-user-dirs-update
    Exec=${pkgs.coreutils}/bin/env LC_ALL=C.UTF-8 ${pkgs.xdg-user-dirs}/bin/xdg-user-dirs-update
    StartupNotify=false
    NoDisplay=true

    X-GNOME-Autostart-Phase=EarlyInitialization
    X-KDE-autostart-phase=1
    X-systemd-skip=true
  '';

  # Default live/USB admin user (standard NixOS Live: nixos / nixos, passwordless
  # sudo on Live media). Disabled automatically on systems installed via Calamares,
  # which writes the user's chosen account into hosts/gaokun3/local-install.nix.
  users.users.nixos = lib.mkIf (!hasLocalInstall) {
    isNormalUser = true;
    uid = 1000;
    description = "NixOS Live";
    initialPassword = "nixos";
    extraGroups = [
      "wheel"
      "networkmanager"
      "libvirtd"
      "kvm"
      "video"
      "audio"
      "input"
    ];
  };

  security.sudo.wheelNeedsPassword = lib.mkIf (!hasLocalInstall) false;

  # Expose curated /usr/share/fonts for ARM64 Flutter (< 3.50) apps whose Skia
  # engine scans it directly without fontconfig, and place a desktop launcher
  # for the graphical installer on Live USB media only.
  systemd.tmpfiles.rules =
    [
      "d /usr/share 0755 root root -"
      "L+ /usr/share/fonts - - - - ${flutterArm64Fonts}"
    ]
    ++ lib.optionals (!hasLocalInstall) [
      "d /home/nixos/Desktop 0755 nixos users -"
      "C+ /home/nixos/Desktop/install-nixos.desktop 0755 nixos users - ${pkgs.calamares-gaokun3}/share/applications/calamares-gaokun3.desktop"
    ];

  # Nix settings: flakes enabled + TUNA mirror alongside cache.nixos.org
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    substituters = [
      "https://mirrors.tuna.tsinghua.edu.cn/nix-channels/store"
      "https://cache.nixos.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
    ];
    trusted-users = [
      "root"
      "@wheel"
    ];
  };

  nixpkgs.config.allowUnfree = true;

  environment.systemPackages =
    (with pkgs; [
      btrfs-progs
      vim
      nano
      git
      htop
      btop
      curl
      wget
      rsync
      usbutils
      pciutils
      lshw
      lm_sensors
      alsa-utils
      v4l-utils
      libva-utils
      vulkan-tools
      mesa-demos
      dnsmasq
      iproute2
      virt-viewer
      efibootmgr
      parted
      dosfstools
      e2fsprogs
      zstd
    ])
    # Keep the graphical installer only on Live USB media; omit it from installed systems.
    ++ lib.optional (!hasLocalInstall) pkgs.calamares-gaokun3;

  # Keep the exact pinned nixpkgs source tree, small driver inputs, and a tiny
  # kernel Makefile header (never the ~1.2 GB full kernel tree) inside the Live
  # image's /nix/store so Calamares offline installation works with zero network.
  environment.etc."gaokun3-nixpkgs-src".source = nixpkgs;
  environment.etc."gaokun3-linux-makefile" = lib.mkIf (!hasLocalInstall && gaokun3LinuxMakefile != null) {
    source = gaokun3LinuxMakefile;
  };
  environment.etc."gaokun3-libfprint-src" = lib.mkIf (!hasLocalInstall && libfprint-gaokun-src != null) {
    source = libfprint-gaokun-src;
  };
  environment.etc."gaokun3-drivers-src" = lib.mkIf (!hasLocalInstall && gaokun3-drivers != null) {
    source = gaokun3-drivers;
  };
  nix.registry.nixpkgs.flake = nixpkgs;
  system.extraDependencies = with pkgs; [
    stdenvNoCC
    perl
    cpio
    kmod
    kmod.dev
    zstd
    gnused
    gnugrep
    gawk
    findutils
    coreutils
    getconf
    installShellFiles
    libcap-text-verifier
    libxslt.bin
    makeShellWrapper
    nukeReferences
    texinfo
    lndir
  ];

  # Copy the flake configuration to /etc/nixos so the user can directly edit and
  # run `sudo nixos-rebuild switch --flake /etc/nixos#gaokun3` on the device.
  system.stateVersion = "26.05";
}
