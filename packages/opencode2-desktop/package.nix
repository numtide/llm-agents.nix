{
  mkUpdater,
  lib,
  flake,
  platformSource,
  stdenvNoCC,
  bintools,
  formatelf,
  makeWrapper,
  copyDesktopItems,
  makeDesktopItem,
  _7zz,
  codesignCheckHook,
  mkCodesignCheck,

  alsa-lib,
  fontconfig,
  libpulseaudio,
  libx11,
  libxcb,
  libxkbcommon,
  ripgrep,
  stdenv,
  vulkan-loader,
  wayland,
  xdg-utils,
}:

let
  source = platformSource {
    hashesFile = ./hashes.json;
    platforms = {
      x86_64-linux = "linux-amd64.deb";
      aarch64-linux = "linux-arm64.deb";
      aarch64-darwin = "mac-arm64.dmg";
    };
    urlTemplate = "https://opencode.ai/files/bin/{version}/opencode-desktop-{platform}";
  };

  desktopEntry = {
    name = "opencode2-desktop";
    desktopName = "OpenCode 2";
    comment = "Open source AI coding agent";
    exec = "opencode2-desktop %U";
    icon = "opencode2-desktop";
    startupWMClass = "ai.opencode.desktop";
    categories = [ "Development" ];
    mimeTypes = [ "x-scheme-handler/opencode" ];
  };

  inherit (stdenvNoCC.hostPlatform) isLinux;

  # From `codesign -dv --verbose=4 OpenCode.app` on the upstream DMG:
  # Developer ID Application: Anomaly Innovations, Inc. (5NZ4Q7NXJ4)
  teamId = "5NZ4Q7NXJ4";
in
stdenvNoCC.mkDerivation {
  pname = "opencode2-desktop";
  inherit (source) version src;

  dontStrip = true;

  nativeBuildInputs =
    # The DMG is APFS, which undmg can't read.
    lib.optionals stdenvNoCC.hostPlatform.isDarwin [ _7zz ]
    ++ lib.optionals isLinux [
      formatelf
      copyDesktopItems
      makeWrapper
    ];

  desktopItems = lib.optionals isLinux [
    (makeDesktopItem desktopEntry)
    # Wayland compositors look up the window icon by app ID.
    (makeDesktopItem (
      desktopEntry
      // {
        name = desktopEntry.startupWMClass;
        noDisplay = true;
        mimeTypes = [ ];
      }
    ))
  ];

  sourceRoot = lib.optionalString (!isLinux) ".";

  unpackPhase = lib.optionalString isLinux ''
    runHook preUnpack
    ${lib.getExe' bintools "ar"} x $src
    tar xf data.tar.xz
    runHook postUnpack
  '';

  installPhase =
    if isLinux then
      ''
        runHook preInstall

        # The app looks for its CLI in ../share/opencode.
        install -Dm755 usr/bin/opencode $out/libexec/opencode2-desktop/bin/opencode
        install -Dm755 -t $out/libexec/opencode2-desktop/share/opencode \
          usr/share/opencode/opencode-cli
        install -Dm644 -t $out/libexec/opencode2-desktop/share/opencode \
          usr/share/opencode/opencode-cli.version

        for size in 16 22 24 32 48 64 128 256 512; do
          install -Dm644 \
            usr/share/icons/hicolor/''${size}x''${size}/apps/opencode.png \
            $out/share/icons/hicolor/''${size}x''${size}/apps/opencode2-desktop.png
        done

        # The rg embedded in the aarch64 CLI can't start on NixOS.
        makeWrapper $out/libexec/opencode2-desktop/bin/opencode \
          $out/bin/opencode2-desktop \
          --suffix PATH : ${
            lib.makeBinPath [
              ripgrep
              xdg-utils
            ]
          }

        runHook postInstall
      ''
    else
      ''
        runHook preInstall

        mkdir -p "$out/Applications" $out/bin
        cp -R OpenCode.app "$out/Applications/OpenCode 2.app"
        ln -s "$out/Applications/OpenCode 2.app/Contents/MacOS/OpenCode" \
          $out/bin/opencode2-desktop

        runHook postInstall
      '';

  postFixup = lib.optionalString isLinux ''
    # Opened with dlopen() by the app.
    formatelf --set-rpath ${
      lib.makeLibraryPath [
        alsa-lib
        fontconfig
        libpulseaudio
        libx11
        libxcb
        libxkbcommon
        vulkan-loader
        wayland
      ]
    } $out/libexec/opencode2-desktop/bin/opencode

    # The native addons embedded in the CLI's Bun executable cannot be patched:
    # the file watcher needs libstdc++ and OpenTUI dlopen()s libwayland-client
    # and libxcb for the clipboard. Unlike DT_RUNPATH, the executable's DT_RPATH
    # also applies to lookups made by the libraries it loads.
    formatelf --force-rpath --set-rpath ${
      lib.makeLibraryPath [
        stdenv.cc.cc
        wayland
        libxcb
      ]
    } $out/libexec/opencode2-desktop/share/opencode/opencode-cli
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = lib.optionals stdenvNoCC.hostPlatform.isDarwin [ codesignCheckHook ];
  codesignTeamId = teamId;
  installCheckPhase = lib.optionalString isLinux ''
    runHook preInstallCheck
    $out/bin/opencode2-desktop --version | grep -F "${source.version}"
    HOME=$TMPDIR $out/libexec/opencode2-desktop/share/opencode/opencode-cli --version \
      | grep -F "${source.version}"
    runHook postInstallCheck
  '';

  passthru.category = "AI Coding Agents";

  passthru.updater = mkUpdater { kind = "script"; };
  passthru.tests.codesign = mkCodesignCheck {
    name = "opencode2-desktop";
    inherit teamId;
    srcs = source.darwinSrcs;
  };

  meta = with lib; {
    description = "OpenCode 2 desktop client";
    homepage = "https://opencode.ai";
    changelog = "https://github.com/anomalyco/opencode/commits/v2";
    downloadPage = "https://opencode.ai/v2/docs#desktop";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    maintainers = with flake.lib.maintainers; [ iainlane ];
    mainProgram = "opencode2-desktop";
    platforms = source.platforms;
    # Let opencode-desktop own the shared app-ID entry when both are installed.
    priority = lib.meta.defaultPriority + 1;
  };
}
