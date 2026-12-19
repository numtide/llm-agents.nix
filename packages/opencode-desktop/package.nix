{
  alsa-lib,
  bun,
  cctools,
  copyDesktopItems,
  darwin,
  fetchFromGitHub,
  fetchurl,
  flake,
  fontconfig,
  formatelf,
  lib,
  libpulseaudio,
  libx11,
  libxcb,
  libxkbcommon,
  makeBinaryWrapper,
  makeDesktopItem,
  mkUpdater,
  models-dev,
  nasm,
  nodejs,
  pkg-config,
  ripgrep,
  rustPlatform,
  sqlite,
  stdenv,
  stdenvNoCC,
  vulkan-loader,
  wayland,
  writableTmpDirAsHomeHook,
  xcbuild,
  xdg-utils,
  zig_0_17,
  zstd,
}:

let
  versionData = lib.importJSON ./hashes.json;
  inherit (versionData) version;
  inherit (stdenv.hostPlatform) isDarwin isLinux isx86_64;

  src = fetchFromGitHub {
    owner = "anomalyco";
    repo = "opencode";
    tag = "v${version}";
    inherit (versionData) hash;
  };

  # The desktop's terminal crate links a pinned libghostty-vt, which its
  # build.rs would otherwise download and compile with its own Zig.
  libghostty-vt = stdenv.mkDerivation (finalAttrs: {
    pname = "opencode-libghostty-vt";
    version = versionData.ghosttyVersion;

    src = fetchurl {
      url = "https://tip.files.ghostty.org/${versionData.ghosttyCommit}/libghostty-vt-source.tar.gz";
      hash = versionData.ghosttyHash;
    };

    zigDeps = zig_0_17.fetchDeps {
      inherit (finalAttrs) pname version src;
      fetchAll = true;
      hash = versionData.zigDepsHash;
    };

    nativeBuildInputs = [
      zig_0_17
    ]
    ++ lib.optionals isDarwin [
      # zig's macOS SDK detection shells out to xcode-select/xcrun, and
      # libghostty-vt's CombineArchivesStep to libtool.
      cctools
      xcbuild
    ];

    # Bundled Zig runtimes cause overlapping FDEs with ld.bfd 2.46.
    postPatch = lib.optionalString isLinux ''
      substituteInPlace src/build/GhosttyLibVt.zig \
        --replace-fail 'lib.bundle_compiler_rt = true;' 'lib.bundle_compiler_rt = false;' \
        --replace-fail 'lib.bundle_ubsan_rt = true;' 'lib.bundle_ubsan_rt = false;'
    '';

    preBuild = ''
      cp -rL ${finalAttrs.zigDeps} "$ZIG_GLOBAL_CACHE_DIR/p"
      chmod -R u+w "$ZIG_GLOBAL_CACHE_DIR/p"
    '';

    # The flags of packages/desktop/crates/terminal/build.rs, without -Dtarget:
    # zig would treat it as a cross target and miss the wrapped libc paths.
    dontSetZigDefaultFlags = true;
    zigBuildFlags = [
      "-Demit-lib-vt=true"
      "-Doptimize=ReleaseFast"
      "-Dsimd=true"
      "-Dcpu=baseline"
      "-Dversion-string=${versionData.ghosttyVersion}"
      "-Dapp-runtime=none"
      "-Demit-xcframework=false"
      "-Demit-themes=false"
    ];
  });

  # The server the desktop app runs. It is built from the same source, because
  # the app expects a CLI of its own version.
  cli = stdenvNoCC.mkDerivation (finalAttrs: {
    pname = "opencode-desktop-cli";
    inherit version src;

    node_modules = stdenvNoCC.mkDerivation {
      pname = "${finalAttrs.pname}-node_modules";
      inherit version src;

      nativeBuildInputs = [
        bun
        writableTmpDirAsHomeHook
      ];

      dontConfigure = true;

      buildPhase = ''
        runHook preBuild

        export BUN_INSTALL_CACHE_DIR=$(mktemp -d)
        bun install \
          --cpu="*" \
          --frozen-lockfile \
          --filter ./ \
          --filter ./packages/cli \
          --ignore-scripts \
          --no-progress \
          --os="*"

        bun --bun ./nix/scripts/canonicalize-node-modules.ts
        bun --bun ./nix/scripts/normalize-bun-binaries.ts

        runHook postBuild
      '';

      installPhase = ''
        runHook preInstall

        mkdir -p $out
        find . -type d -name node_modules -exec cp -R --parents {} $out \;

        # Windows executables fetched via --os="*" are never used on the
        # platforms we build for; drop them from the fixed output.
        find $out -type f -name '*.exe' -delete

        # Which musl packages bun skips depends on the host.
        find $out -name '*musl*' -prune -exec rm -rf {} +
        find $out -xtype l -delete

        runHook postInstall
      '';

      dontFixup = true;

      outputHash = versionData.nodeModulesHash;
      outputHashAlgo = "sha256";
      outputHashMode = "recursive";
    };

    nativeBuildInputs = [
      bun
      nodejs # for patchShebangs node_modules
      writableTmpDirAsHomeHook
    ]
    ++ lib.optionals isLinux [ formatelf ]
    ++ lib.optionals isDarwin [
      darwin.cctools
      darwin.sigtool
      darwin.autoSignDarwinBinariesHook
    ];

    strictDeps = true;

    env = {
      MODELS_DEV_API_JSON = "${models-dev}/dist/_api.json";
      NODE_OPTIONS = "--max-old-space-size=4096";
      OPENCODE_CHANNEL = "prod";
      OPENCODE_DISABLE_MODELS_FETCH = true;
      OPENCODE_VERSION = version;
    };

    # bun build --compile appends the CLI's bytecode to the executable.
    dontStrip = true;

    postPatch = ''
      # Relax Bun version check to be a warning instead of an error
      substituteInPlace packages/script/src/index.ts \
        --replace-fail 'throw new Error(`This script requires bun@''${expectedBunVersionRange}' \
                       'console.warn(`Warning: This script requires bun@''${expectedBunVersionRange}'
    '';

    configurePhase = ''
      runHook preConfigure

      cp -R ${finalAttrs.node_modules}/. .
      chmod -R u+w node_modules packages/*/node_modules
      patchShebangs node_modules packages/*/node_modules

      runHook postConfigure
    '';

    # The CLI unpacks its embedded PTY helper into the user's cache, where the
    # prebuilt one can't start on NixOS. Embed a patched copy.
    preBuild = lib.optionalString isLinux ''
      ptyBin=$(echo node_modules/.bun/@opencode+pty-linux-${stdenv.hostPlatform.node.arch}-gnu@*/node_modules/@opencode/pty-linux-${stdenv.hostPlatform.node.arch}-gnu/bin/opencode-pty)
      install -Dm755 "$ptyBin" "$TMPDIR/opencode-pty"
      formatelf \
        --set-interpreter ${stdenv.cc.bintools.dynamicLinker} \
        --set-rpath ${
          lib.makeLibraryPath [
            stdenv.cc.libc
            stdenv.cc.cc
          ]
        } \
        "$TMPDIR/opencode-pty"
      export OPENCODE_PTY_BIN="$TMPDIR/opencode-pty"
    '';

    buildPhase = ''
      runHook preBuild

      pushd packages/cli
      # The web UI is a separate wasm build of the desktop app.
      bun --bun ./script/build.ts --single --skip-install --skip-ripgrep --skip-web-ui
      popd

      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      install -Dm755 packages/cli/dist/cli-*/bin/opencode $out/bin/opencode-cli

      runHook postInstall
    '';

    # The native addons embedded in the Bun executable cannot be patched: the
    # file watcher needs libstdc++ and OpenTUI dlopen()s libwayland-client and
    # libxcb for the clipboard. Unlike DT_RUNPATH, the executable's DT_RPATH
    # also applies to lookups made by the libraries it loads.
    postFixup = lib.optionalString isLinux ''
      formatelf --force-rpath --set-rpath ${
        lib.makeLibraryPath [
          stdenv.cc.cc
          wayland
          libxcb
        ]
      } $out/bin/opencode-cli
    '';

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck
      test "$($out/bin/opencode-cli --version)" = "opencode v${version}"
      runHook postInstallCheck
    '';
  });
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "opencode-desktop";
  inherit version src;

  sourceRoot = "${finalAttrs.src.name}/packages/desktop";

  inherit (versionData) cargoHash;

  cargoBuildFlags = [
    "-p"
    "opencode-desktop"
  ];

  nativeBuildInputs = [
    makeBinaryWrapper
    pkg-config
  ]
  ++ lib.optionals isx86_64 [ nasm ]
  ++ lib.optionals isLinux [
    copyDesktopItems
    formatelf
  ]
  ++ lib.optionals isDarwin [ darwin.autoSignDarwinBinariesHook ];

  buildInputs = [
    sqlite
    zstd
  ]
  ++ lib.optionals isLinux [ stdenv.cc.cc.lib ];

  # Opened with dlopen() by the app.
  runtimeDependencies = map lib.getLib (
    lib.optionals isLinux [
      alsa-lib
      fontconfig
      libpulseaudio
      libx11
      libxcb
      libxkbcommon
      vulkan-loader
      wayland
    ]
  );

  strictDeps = true;

  env = {
    GHOSTTY_VT_LIB = "${libghostty-vt}/lib/libghostty-vt.a";
    OPENCODE_RUNE_BUILD_CHANNEL = "stable";
    # The service file of the CLI's prod channel.
    OPENCODE_RUNE_SERVICE_FILE = "service-prod.json";
    OPENCODE_RUNE_VERSION = finalAttrs.version;
    # Upstream's fat LTO needs more than 10 GB of memory, and thin LTO prints
    # nothing for longer than the 20 minutes the aarch64 builders allow.
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
    CARGO_PROFILE_RELEASE_LTO = "off";
  };

  postPatch = ''
    patchShebangs apps/desktop/scripts scripts

    # Run the bundled CLI from the store: a copy staged in the user's profile
    # outlives the libraries it was patched against.
    substituteInPlace apps/desktop/src/workspace/servers/sidecar/cli.rs \
      --replace-fail 'if packaged() || isolated {' 'if false && (packaged() || isolated) {'
  '';

  # Upstream keeps no tests in packages/desktop.
  doCheck = false;

  desktopItems = lib.optional isLinux (makeDesktopItem {
    name = "ai.opencode.desktop";
    desktopName = "OpenCode";
    exec = "opencode-desktop %U";
    icon = "opencode-desktop";
    startupWMClass = "ai.opencode.desktop";
    categories = [ "Development" ];
    mimeTypes = [ "x-scheme-handler/opencode" ];
  });

  postInstall =
    lib.optionalString isLinux ''
      for size in 16 22 24 32 48 64 128 256; do
        install -Dm644 "apps/desktop/assets/icon-prod/linux/$size.png" \
          "$out/share/icons/hicolor/''${size}x''${size}/apps/opencode-desktop.png"
      done
      install -Dm644 apps/desktop/assets/icon-prod/art-512.png \
        "$out/share/icons/hicolor/512x512/apps/opencode-desktop.png"

      resources=$out/share/opencode
    ''
    # The app finds its CLI and icon relative to the bundle.
    + lib.optionalString isDarwin ''
      contents=$out/Applications/OpenCode.app/Contents
      resources=$contents/Resources
      mkdir -p "$contents/MacOS"
      mv "$out/bin/opencode-desktop" "$contents/MacOS/OpenCode"
      install -Dm644 apps/desktop/assets/icon-prod/icon.icns "$resources/icon.icns"
      substitute ${./Info.plist} "$contents/Info.plist" \
        --subst-var-by version ${finalAttrs.version}
    ''
    + ''
      mkdir -p "$resources"
      ln -s ${cli}/bin/opencode-cli "$resources/opencode-cli"
      echo ${finalAttrs.version} > "$resources/opencode-cli.version"
      install -Dm644 -t "$out/share/doc/opencode-desktop" LICENSE THIRD_PARTY_NOTICES.md
    ''
    + (
      if isDarwin then
        ''
          makeWrapper "$contents/MacOS/OpenCode" "$out/bin/opencode-desktop" \
            --suffix PATH : ${lib.makeBinPath [ ripgrep ]}
        ''
      else
        ''
          wrapProgram "$out/bin/opencode-desktop" \
            --suffix PATH : ${
              lib.makeBinPath [
                ripgrep
                xdg-utils
              ]
            }
        ''
    );

  doInstallCheck = true;
  nativeInstallCheckInputs = [ writableTmpDirAsHomeHook ];
  installCheckPhase = ''
    runHook preInstallCheck
    $out/bin/opencode-desktop --version | grep -F "${finalAttrs.version}"
    cli=$(find $out -name opencode-cli)
    test "$("$cli" --version)" = "opencode v${finalAttrs.version}"
    runHook postInstallCheck
  '';

  passthru = {
    inherit cli libghostty-vt;
    updateOnNixbot = true;
    category = "AI Coding Agents";
    # Several hashes, and the libghostty-vt pin, change with each version.
    updater = mkUpdater { kind = "script"; };
  };

  meta = {
    description = "AI coding agent desktop client";
    homepage = "https://opencode.ai";
    changelog = "https://github.com/anomalyco/opencode/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ adithyagenie ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
    mainProgram = "opencode-desktop";
  };
})
