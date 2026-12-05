{
  lib,
  flake,
  stdenv,
  mkUpdater,
  rustPlatform,
  fetchFromGitHub,
  fetchNpmDeps,
  cargo-tauri,
  nodejs,
  npmHooks,
  pkg-config,
  wrapGAppsHook3,
  makeBinaryWrapper,
  rcodesign,
  aws-lc,
  dbus,
  glib-networking,
  gst_all_1,
  libayatana-appindicator,
  webkitgtk_4_1,
  xdg-utils,
  cacert,
  procps,
  ps,
  nix-update,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "proton-lumo";
  version = "0.5.11";

  src = fetchFromGitHub {
    owner = "ProtonLumo";
    repo = "lumo-desktop";
    # Upstream does not push tags; this is the merge commit of the release branch.
    rev = "8009991dd07446206fbd65e101406c4b9d1a22b7";
    hash = "sha256-hDtRhM712sTNyReJXSZRFOc92Zhzn6bn6H+JQG1hSFk=";
  };

  cargoRoot = "src-tauri";
  buildAndTestSubdir = finalAttrs.cargoRoot;
  cargoHash = "sha256-81DOyNG/8AneUSW+1xbudlnITLCWvVejvOvEBPCLi1c=";

  npmDeps = fetchNpmDeps {
    name = "${finalAttrs.pname}-${finalAttrs.version}-npm-deps";
    inherit (finalAttrs) src;
    hash = "sha256-7rG2tsf8McHaytY2Kj78UpCH7G+GuIw3ouTBWKbmj4U=";
  };

  strictDeps = true;
  __structuredAttrs = true;

  patches = [
    # Updates are delivered through Nix, not the in-app updater
    ./disable-updater.patch
  ];

  postPatch = ''
    # disable-updater.patch only covers update checks made through updater.rs
    if grep -rn --include='*.rs' --exclude=updater.rs \
      -e updater_builder -e UpdaterExt -e '\.updater()' src-tauri/src; then
      echo "Found an update check outside updater.rs; extend disable-updater.patch" >&2
      exit 1
    fi
  ''
  + lib.optionalString stdenv.hostPlatform.isLinux ''

    substituteInPlace $cargoDepsCopy/*/libappindicator-sys-*/src/lib.rs \
      --replace-fail "libayatana-appindicator3.so.1" "${libayatana-appindicator}/lib/libayatana-appindicator3.so.1"

    # The autostart entry would otherwise point at the unwrapped binary in this store path
    substituteInPlace $cargoDepsCopy/*/tauri-plugin-autostart-*/src/lib.rs \
      --replace-fail "builder.set_app_path(&current_exe.display().to_string());" \
                     'builder.set_app_path("${finalAttrs.meta.mainProgram}");'
  ''
  + lib.optionalString stdenv.hostPlatform.isDarwin ''

    # The tauri hook shares one cargo target directory with the helper build.
    # codesign is not available in the sandbox, and strip would replace the
    # signature anyway, so postFixup signs the bundle.
    substituteInPlace scripts/build-tools-helper.mjs \
      --replace-fail "join(crateDir, 'target', target, 'release', 'lumo-tools')" \
                     "join(process.env.CARGO_TARGET_DIR, target, 'release', 'lumo-tools')" \
      --replace-fail "run('codesign', ['--force', '--sign', '-', ...launchConstraint, appDir])" ""
  '';

  nativeBuildInputs = [
    cargo-tauri.hook
    nodejs
    npmHooks.npmConfigHook
    pkg-config
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [ wrapGAppsHook3 ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    makeBinaryWrapper
    rcodesign
  ];

  buildInputs = [
    aws-lc
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    dbus
    glib-networking
    libayatana-appindicator
    webkitgtk_4_1
    # Microphone capture for dictation
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
  ];

  # Proton's Developer ID is not available here; postFixup signs the bundle ad hoc
  tauriBuildFlags = lib.optionals stdenv.hostPlatform.isDarwin [ "--no-sign" ];

  # Upstream defaults to Proton's internal development environment. This origin
  # is also the only remote page granted IPC and microphone access.
  env.LUMO_URL = "https://lumo.proton.me";

  postInstall =
    lib.optionalString stdenv.hostPlatform.isLinux ''
      # The bundler files the 256px icon in the directory for 512px HiDPI icons
      mv $out/share/icons/hicolor/256x256{@2,}
      install -Dm644 src-tauri/icons/icon.png $out/share/icons/hicolor/512x512/apps/lumo-desktop.png
    ''
    + lib.optionalString stdenv.hostPlatform.isDarwin ''
      makeBinaryWrapper "$out/Applications/Lumo.app/Contents/MacOS/lumo-desktop" "$out/bin/lumo-desktop"
    '';

  # Sign-in happens in the default browser
  preFixup = lib.optionalString stdenv.hostPlatform.isLinux ''
    gappsWrapperArgs+=(--suffix PATH : ${lib.makeBinPath [ xdg-utils ]})
  '';

  # The helper keeps its own bundle identifier, which is what makes macOS
  # attribute the tools to it instead of to Lumo
  postFixup = lib.optionalString stdenv.hostPlatform.isDarwin ''
    app="$out/Applications/Lumo.app"
    rcodesign sign "$app/Contents/Helpers/Lumo Tools.app"
    rcodesign sign "$app"
  '';

  nativeCheckInputs = [
    # reqwest refuses to build a client without CA certificates
    cacert
  ]
  # The bash connector tests call ps
  ++ lib.optionals stdenv.hostPlatform.isLinux [ procps ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [ ps ];

  # The tools, OAuth and mail tests bind local sockets
  __darwinAllowLocalNetworking = true;

  # The filesystem tests canonicalize paths under /System/Volumes/Data, which
  # the build sandbox denies by default
  sandboxProfile = lib.optionalString stdenv.hostPlatform.isDarwin ''
    (allow file-read* (subpath "/System/Volumes"))
  '';

  # tests/disclaimed_tools.rs expects the helper in its own crate's target
  # directory, but the tauri hook builds everything into one shared directory.
  # The filesystem tests also reach their temp directory through
  # /System/Volumes/Data, which does not contain the build directory under /nix.
  preCheck = lib.optionalString stdenv.hostPlatform.isDarwin ''
    mkdir -p tools-helper/target
    ln -s "$PWD/target/${stdenv.hostPlatform.rust.rustcTarget}/release" tools-helper/target/release
    buildTmpdir=$TMPDIR
    TMPDIR=$(mktemp -d /private/tmp/proton-lumo-check.XXXXXX)
    export TMPDIR
  '';
  postCheck = lib.optionalString stdenv.hostPlatform.isDarwin ''
    rm -rf "$TMPDIR"
    TMPDIR=$buildTmpdir
    export TMPDIR
  '';

  # Upstream runs its test suite in the dev profile; the release profile would
  # link every test binary with fat LTO
  checkType = "debug";
  checkFeatures = [ "test-utils" ];

  passthru = {
    category = "AI Assistants";
    updater = mkUpdater {
      kind = "script";
      tools = [ nix-update ];
    };
  };

  meta = {
    description = "Desktop app for Lumo, Proton's AI assistant";
    homepage = "https://proton.me/lumo";
    changelog = "https://github.com/ProtonLumo/lumo-desktop/blob/${finalAttrs.src.rev}/changelog.md";
    license = lib.licenses.gpl3Only;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ hackardoX ];
    mainProgram = "lumo-desktop";
    platforms = lib.platforms.all;
  };
})
