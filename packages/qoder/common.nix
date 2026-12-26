{
  lib,
  stdenv,
  fetchurl,
  formatelf,
  codesignCheckHook,
  mkCodesignCheck,
  dpkg,
  flake,
  mkUpdater,
  unzip,
  yq-go,
  makeWrapper,
  wrapGAppsHook3,
  adwaita-icon-theme,
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  atk,
  cairo,
  cups,
  dbus,
  expat,
  fontconfig,
  freetype,
  glib,
  gsettings-desktop-schemas,
  gtk3,
  libdrm,
  libgbm,
  libpulseaudio,
  libuuid,
  libX11,
  libxcb,
  libXcomposite,
  libXcursor,
  libXdamage,
  libXext,
  libXfixes,
  libXrandr,
  libXScrnSaver,
  libXtst,
  libxkbcommon,
  nspr,
  nss,
  pango,
  systemdLibs,
  # dlopen()ed from the bundled ANGLE libraries
  libglvnd,
  pciutils,
  vulkan-loader,
  # dlopen()ed at runtime, so autoPatchelfHook cannot see them in DT_NEEDED
  libayatana-appindicator,
  libnotify,
  libsecret,
  wayland,
  xdg-utils,
}:

{
  pname,
  appName,
  linuxInstallDir ? appName,
  homepage,
  changelog,
  sources,
  teamId,
}:

let
  inherit (stdenv.hostPlatform) isLinux system;
  source = sources.${system} or (throw "${pname} is unsupported on ${system}");
in
stdenv.mkDerivation {
  inherit pname;
  inherit (source) version;

  src = fetchurl { inherit (source) url hash; };

  doInstallCheck = !isLinux;
  nativeInstallCheckInputs = lib.optionals (!isLinux) [ codesignCheckHook ];
  codesignTeamId = teamId;

  strictDeps = true;
  nativeBuildInputs =
    lib.optionals isLinux [
      formatelf
      dpkg
      makeWrapper
      wrapGAppsHook3
    ]
    ++ lib.optionals (!isLinux) [ unzip ];

  buildInputs = lib.optionals isLinux [
    adwaita-icon-theme
    alsa-lib
    at-spi2-atk
    at-spi2-core
    atk
    cairo
    cups
    dbus
    expat
    fontconfig
    freetype
    stdenv.cc.cc.lib
    glib
    gsettings-desktop-schemas
    gtk3
    libdrm
    libgbm
    libpulseaudio
    libsecret
    libuuid
    libX11
    libxcb
    libXcomposite
    libXcursor
    libXdamage
    libXext
    libXfixes
    libXrandr
    libXScrnSaver
    libXtst
    libxkbcommon
    nspr
    nss
    pango
    systemdLibs
  ];

  runtimeDependencies = lib.optionals isLinux [
    libayatana-appindicator
    libnotify
    libpulseaudio
    libsecret
    wayland
  ];

  # The ELF fixup adds runtimeDependencies to the RUNPATH of executables
  # only. libGL and libvulkan are dlopen()ed from the bundled ANGLE libraries,
  # so their directories have to be appended to every ELF file instead.
  appendRunpaths = lib.optionals isLinux [
    "${libglvnd}/lib"
    "${lib.getLib pciutils}/lib"
    "${lib.getLib vulkan-loader}/lib"
  ];

  # Keep the vendor signature and entitlements intact on macOS.
  dontFixup = !isLinux;
  dontStrip = true;
  dontWrapGApps = true;
  autoPatchelfIgnoreMissingDeps = [
    "libc.musl-x86_64.so.1"
    "libc.musl-aarch64.so.1"
  ];

  unpackPhase = ''
    runHook preUnpack
    ${if isLinux then ''dpkg-deb -x "$src" .'' else ''unzip -q "$src"''}
    runHook postUnpack
  '';

  installPhase =
    if isLinux then
      ''
        runHook preInstall

        mkdir -p "$out/opt" "$out/bin" "$out/share"
        cp -a "opt/${linuxInstallDir}" "$out/opt/"
        cp -a usr/share/applications usr/share/icons "$out/share/"
        app="$out/opt/${linuxInstallDir}"

        # Ship the vendor user-namespace policy for hosts that restrict Chromium.
        # Give it a separate name so the native deb can keep its own profile.
        mkdir -p "$out/etc/apparmor.d"
        substitute "$app/resources/apparmor-profile" "$out/etc/apparmor.d/${pname}-nix" \
          --replace-fail 'profile "${pname}" "/opt/${linuxInstallDir}/${pname}"' \
            "profile \"${pname}-nix\" \"$app/${pname}\"" \
          --replace-fail '<local/${pname}>' '<local/${pname}-nix>'

        # NixOS uses Chromium's user-namespace sandbox.
        chmod 0755 "$app/chrome-sandbox"

        # The bundled Vulkan loader only searches FHS driver paths.
        ln -sfn "${lib.getLib vulkan-loader}/lib/libvulkan.so.1" "$app/libvulkan.so.1"

        substituteInPlace "$out/share/applications/${pname}.desktop" \
          --replace-fail "Exec=/opt/${linuxInstallDir}/${pname}" "Exec=$out/bin/${pname}"

        runHook postInstall
      ''
    else
      ''
        runHook preInstall

        mkdir -p "$out/Applications" "$out/bin"
        cp -a "${appName}.app" "$out/Applications/"
        ln -s "../Applications/${appName}.app/Contents/MacOS/${appName}" "$out/bin/${pname}"
        test -x "$out/bin/${pname}"

        runHook postInstall
      '';

  preFixup = lib.optionalString isLinux ''
    makeWrapper "$out/opt/${linuxInstallDir}/${pname}" "$out/bin/${pname}" \
      "''${gappsWrapperArgs[@]}" \
      --suffix PATH : "${lib.makeBinPath [ xdg-utils ]}"
  '';

  passthru = {
    category = "AI Coding Agents";
    tests.codesign = mkCodesignCheck {
      name = pname;
      inherit teamId;
      srcs = [ (fetchurl { inherit (sources.aarch64-darwin) url hash; }) ];
    };
    updater = mkUpdater {
      kind = "script";
      tools = [ yq-go ];
    };
  };

  meta = {
    description = "${appName} desktop agent workbench";
    inherit homepage changelog;
    license = flake.lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    maintainers = [ flake.lib.maintainers.yanghanlin ];
    mainProgram = pname;
    platforms = lib.attrNames sources;
  };
}
