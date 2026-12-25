{
  lib,
  stdenvNoCC,
  makeWrapper,
  calamares,
  calamares-nixos-extensions,
}:

let
  extensions = stdenvNoCC.mkDerivation {
    pname = "calamares-gaokun3-extensions";
    version = "1.0.0";

    dontUnpack = true;
    dontBuild = true;

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/etc/calamares/modules" \
               "$out/lib/calamares/modules/nixos" \
               "$out/share/calamares"

      # Reuse official NixOS branding, module descriptors, and baseline configs
      cp -r "${calamares-nixos-extensions}/share/calamares/." "$out/share/calamares/"
      cp -r "${calamares-nixos-extensions}/etc/calamares/modules/." "$out/etc/calamares/modules/"
      cp -r "${calamares-nixos-extensions}/lib/calamares/modules/nixos/module.desc" \
        "$out/lib/calamares/modules/nixos/module.desc"
      chmod -R u+w "$out"

      # Install Gaokun3 customized settings, mirror/offline QML page, and installer backend
      cp "${./calamares-gaokun3}/settings.conf" "$out/etc/calamares/settings.conf"
      substituteInPlace "$out/etc/calamares/settings.conf" --replace-fail "@out@" "$out"

      cp "${./calamares-gaokun3}/welcome.conf" "$out/etc/calamares/modules/welcome.conf"
      cp "${./calamares-gaokun3}/users.conf" "$out/etc/calamares/modules/users.conf"
      cp "${./calamares-gaokun3}/mirror.conf" "$out/etc/calamares/modules/mirror.conf"
      cp "${./calamares-gaokun3}/notesqml@mirror.qml" \
        "$out/share/calamares/branding/nixos/notesqml@mirror.qml"
      install -Dm0755 "${./calamares-gaokun3}/main.py" \
        "$out/lib/calamares/modules/nixos/main.py"

      runHook postInstall
    '';
  };
in
stdenvNoCC.mkDerivation {
  pname = "calamares-gaokun3";
  version = "3.4.2-gaokun3";

  dontUnpack = true;
  dontBuild = true;

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" \
             "$out/share/applications" \
             "$out/share/polkit-1/actions" \
             "$out/share/icons"

    # Copy Calamares icons if present
    if [ -d "${calamares}/share/icons" ]; then
      cp -r "${calamares}/share/icons/." "$out/share/icons/"
    fi

    # Direct wrapper invoked by pkexec (matches io.calamares.gaokun3.policy):
    # restores caller's Wayland socket (PKEXEC_UID) and prepends Gaokun3 extensions.
    cat > "$out/bin/calamares-gaokun3" <<'EOF'
#!/bin/sh
export PATH="/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:''${PATH:-}"
if [ -n "''${PKEXEC_UID:-}" ]; then
  if [ -z "''${XDG_RUNTIME_DIR:-}" ] && [ -d "/run/user/$PKEXEC_UID" ]; then
    export XDG_RUNTIME_DIR="/run/user/$PKEXEC_UID"
  fi
  if [ -z "''${WAYLAND_DISPLAY:-}" ] && [ -n "''${XDG_RUNTIME_DIR:-}" ]; then
    for s in "$XDG_RUNTIME_DIR"/wayland-*; do
      case "$s" in
        *.lock) continue ;;
      esac
      if [ -S "$s" ]; then
        export WAYLAND_DISPLAY="$(basename "$s")"
        break
      fi
    done
  fi
fi
export XDG_DATA_DIRS="@extensions@/share:''${XDG_DATA_DIRS:-}"
export XDG_CONFIG_DIRS="@extensions@/etc:''${XDG_CONFIG_DIRS:-}"
exec "@calamares@/bin/calamares" --xdg-config "$@"
EOF
    substituteInPlace "$out/bin/calamares-gaokun3" \
      --replace-fail "@extensions@" "${extensions}" \
      --replace-fail "@calamares@" "${calamares}"
    chmod 0755 "$out/bin/calamares-gaokun3"

    # Polkit action allowing GUI elevation directly for $out/bin/calamares-gaokun3
    cat > "$out/share/polkit-1/actions/io.calamares.gaokun3.policy" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC
 "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1.0/policyconfig.dtd">
<policyconfig>
  <vendor>NixOS</vendor>
  <action id="io.calamares.gaokun3.pkexec">
    <description>Install NixOS</description>
    <description xml:lang="zh_CN">安装 NixOS</description>
    <message>Authentication is required to run the NixOS Installer</message>
    <message xml:lang="zh_CN">需要管理员权限以运行 NixOS 图形安装器</message>
    <icon_name>calamares</icon_name>
    <defaults>
      <allow_any>auth_admin</allow_any>
      <allow_inactive>auth_admin</allow_inactive>
      <allow_active>auth_admin</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">$out/bin/calamares-gaokun3</annotate>
    <annotate key="org.freedesktop.policykit.exec.allow_gui">true</annotate>
  </action>
</policyconfig>
EOF

    cat > "$out/share/applications/calamares-gaokun3.desktop" <<EOF
[Desktop Entry]
Type=Application
Version=1.0
Name=Install NixOS
Name[zh_CN]=安装 NixOS
GenericName=System Installer
GenericName[zh_CN]=系统图形安装器
Comment=Install NixOS with mirror selector and offline support
Comment[zh_CN]=使用 NixOS 图形安装器安装到内置硬盘（支持换源与离线安装）
Exec=/run/wrappers/bin/pkexec $out/bin/calamares-gaokun3
Icon=calamares
Terminal=false
StartupNotify=true
Categories=Qt;System;
EOF

    runHook postInstall
  '';

  passthru = {
    inherit extensions;
  };

  meta = {
    description = "Customized NixOS Calamares graphical installer for Huawei MateBook E Go (gaokun3) with mirror selector and offline EL2 Flake install";
    license = lib.licenses.gpl3Plus;
    platforms = lib.platforms.linux;
    mainProgram = "calamares-gaokun3";
  };
}
