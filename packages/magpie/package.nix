{
  lib,
  buildGoModule,
  fetchFromGitHub,
  stdenv,
  pkg-config,
  gtk3,
  webkitgtk_4_1,
  wrapGAppsHook3,
  makeDesktopItem,
  copyDesktopItems,
  imagemagick,
  bun,
  xdg-utils,
  versionCheckHook,
  versionCheckHomeHook,
}:

buildGoModule (finalAttrs: {
  pname = "magpie";
  version = "0.1.8243";

  src = fetchFromGitHub {
    owner = "yetone";
    repo = "magpie";
    tag = "v${finalAttrs.version}";
    hash = "sha256-9jIoyZJ2RiFvw5j3GZ//zgTjZ/n1AA/xVyLTKsBEwoc=";
  };

  vendorHash = "sha256-DFFpEFMM9EaScbjF5gpa5zxn/Bco/IXdcxU1apMoN1s=";

  # An exec wrapper breaks the tracking of the app by Launch Services, so on
  # macOS the binary itself sets the defaults of the Linux wrapper below.
  postPatch = lib.optionalString stdenv.hostPlatform.isDarwin ''
    cat > nix_defaults.go <<'EOF'
    package main

    import "os"

    func init() {
        os.Setenv("MAGPIE_BUN", "${lib.getExe bun}")
        if _, ok := os.LookupEnv("MAGPIE_NO_STATS"); !ok {
            os.Setenv("MAGPIE_NO_STATS", "1")
        }
    }
    EOF
  '';

  subPackages = [ "." ];

  tags = [ "production" ] ++ lib.optional stdenv.hostPlatform.isLinux "gtk3";

  env.CGO_ENABLED = "1";

  ldflags = [
    "-s"
    "-w"
    "-X main.version=v${finalAttrs.version}"
  ];

  # The full suite drives a live desktop, downloads Bun plugins and starts local
  # servers, and upstream changes it many times a day. Run only the tests of what
  # a Nix install needs: autostart, the profile link and no self-update. On macOS
  # the autostart tests need plutil and launchctl from the system.
  doCheck = stdenv.hostPlatform.isLinux;
  checkPhase = ''
    runHook preCheck
    export HOME=$(mktemp -d)
    tags=${lib.concatStringsSep "," finalAttrs.tags}
    go test -vet=off -tags "$tags" ./internal/autostart
    go test -vet=off -tags "$tags" ./internal/appdir ./internal/update \
      -run '^(TestLauncherNamesTheProfilesLink|TestPackagedBy.*)$'
    runHook postCheck
  '';

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    pkg-config
    wrapGAppsHook3
    copyDesktopItems
    imagemagick
  ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    gtk3
    webkitgtk_4_1
  ];

  # MAGPIE_EXECUTABLE: autostart, the magpie:// handler and the service start
  # the wrapper, through its profile link, and not .magpie-wrapped.
  # MAGPIE_NO_STATS and not DO_NOT_TRACK: magpie passes the latter on to Claude
  # Code, which then reads no feature flags and sends the full history each turn.
  preFixup = lib.optionalString stdenv.hostPlatform.isLinux ''
    gappsWrapperArgs+=(
      --prefix PATH : ${lib.makeBinPath [ xdg-utils ]}
      --set MAGPIE_BUN ${lib.getExe bun}
      --set MAGPIE_EXECUTABLE "$out/bin/magpie"
      --set-default MAGPIE_NO_STATS 1
    )
  '';

  desktopItems = lib.optionals stdenv.hostPlatform.isLinux [
    (makeDesktopItem {
      name = "magpie";
      desktopName = "magpie";
      comment = "Every agent's model. One place.";
      exec = "magpie %u";
      icon = "magpie";
      startupWMClass = "magpie";
      terminal = false;
      categories = [
        "Development"
        "Utility"
      ];
      mimeTypes = [ "x-scheme-handler/magpie" ];
    })
  ];

  postInstall =
    lib.optionalString stdenv.hostPlatform.isLinux ''
      install -Dm644 internal/gui/icon-1024.png \
        $out/share/icons/hicolor/512x512@2/apps/magpie.png
      mkdir -p $out/share/icons/hicolor/512x512/apps
      magick internal/gui/icon-1024.png -resize 512x512 \
        $out/share/icons/hicolor/512x512/apps/magpie.png
    ''
    + lib.optionalString stdenv.hostPlatform.isDarwin ''
      app="$out/Applications/magpie.app"
      mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
      mv "$out/bin/magpie" "$app/Contents/MacOS/magpie"
      ln -s "$app/Contents/MacOS/magpie" "$out/bin/magpie"
      cp build/darwin/magpie.icns build/darwin/Assets.car "$app/Contents/Resources/"
      substitute build/darwin/Info.plist "$app/Contents/Info.plist" \
        --replace-fail '@VERSION@' '${finalAttrs.version}'
    '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];
  versionCheckProgramArg = "--version";

  passthru.category = "Utilities";

  meta = {
    description = "Manage models, providers, and accounts for AI coding agents in one place";
    homepage = "https://github.com/yetone/magpie";
    changelog = "https://github.com/yetone/magpie/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with lib.maintainers; [ xyenon ];
    mainProgram = "magpie";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
