# Vendored from upstream's own from-source nix expression:
#   https://github.com/getpaseo/paseo/blob/v0.3.1/nix/desktop-package.nix
#
# Adaptations for this repo:
#   - src: fetchFromGitHub of the release tag instead of `cleanSourceWith ./..`
#     (the source filter is unnecessary for a fetched tarball).
#   - version: pinned explicitly (upstream reads ../package.json at eval time).
#   - npmDeps: built from npmDepsHash with npmDepsFetcherVersion = 2 (repo
#     convention) instead of reusing the daemon package's FOD.
#   - electron: nixpkgs' electron_44, the major upstream pins.
#   - meta/passthru: this repo's maintainer and category conventions.
#   - Linux installPhase: instead of copying the whole monorepo (packages/ +
#     node_modules/, ~1.3 GB with all devDependencies), reuse upstream's
#     @vercel/nft runtime tracer (scripts/trace-daemon.mjs, also used by their
#     daemon package) plus a supplemental trace of the Electron entry points
#     to ship only the files loaded at runtime.
#   - node-pty: set npm_config_build_from_source so its install script deletes
#     the bundled manylinux prebuilds and compiles it against nix libraries,
#     wherever npm places the package. The prebuilt pty.node has no rpath and
#     needs a system libstdc++.so.6, which fails to dlopen on NixOS and silently
#     breaks the terminal feature.
#   - Darwin: follow upstream's v0.21.3 electron-builder bundle layout.
{
  lib,
  stdenv,
  flake,
  buildNpmPackage,
  fetchFromGitHub,
  nodejs_22,
  python3,
  makeWrapper,
  copyDesktopItems,
  makeDesktopItem,
  electron_44,
  libuv,
  formatelf,
  gcc-unwrapped,
  xcbuild,
}:

let
  inherit (stdenv.hostPlatform) isDarwin isLinux;
in
buildNpmPackage (finalAttrs: {
  pname = "paseo-desktop";
  version = "0.23.3";

  src = fetchFromGitHub {
    owner = "getpaseo";
    repo = "paseo";
    tag = "v${finalAttrs.version}";
    hash = "sha256-Mh2xPVSSajsQu/QZJwsBiZzV9h5RbjGcN2V1uZa81Rs=";
  };

  nodejs = nodejs_22;

  npmDepsHash = "sha256-ivsKqG59e6kqud5AzNg0R0k9TlpGCCc/BD96Tbj0Cw0=";
  npmDepsFetcherVersion = 2;

  # Prevent onnxruntime-node's install script from running during automatic
  # npm rebuild. We manually rebuild only node-pty in buildPhase.
  npmRebuildFlags = [ "--ignore-scripts" ];

  # On Linux the app runs unpackaged, which upstream takes for a development
  # run: it then downloads React DevTools from Google at the first start.
  postPatch = ''
    substituteInPlace packages/desktop/src/main.ts \
      --replace-fail 'const { loadReactDevTools } = await import("./features/react-devtools.js");' "" \
      --replace-fail 'await loadReactDevTools();' ""
  '';

  nativeBuildInputs = [
    python3 # for node-gyp (node-pty)
    makeWrapper
  ]
  ++ lib.optionals isLinux [
    copyDesktopItems
    formatelf
  ]
  ++ lib.optionals isDarwin [
    xcbuild
  ];

  buildInputs = lib.optionals isLinux [
    libuv
    gcc-unwrapped.lib
  ];

  dontNpmBuild = true;

  env = {
    EXPO_NO_TELEMETRY = "1";
    # Expo's web build pulls in some pre-bundled assets; ensure it doesn't try
    # to phone home during the build.
    CI = "1";
  }
  // lib.optionalAttrs isDarwin {
    # Metro can exhaust the default heap on smaller macOS builders.
    NODE_OPTIONS = "--max-old-space-size=4096";
  };

  buildPhase = ''
    runHook preBuild

    # --ignore-scripts also skips the root postinstall that applies patches/
    npm run postinstall

    # Native deps (terminal emulation; libuv-linked on Linux).
    # Without npm_config_build_from_source, node-pty keeps its prebuilt binary.
    npm_config_build_from_source=true npm rebuild node-pty --workspace=@getpaseo/server

    # Server workspaces (highlight + relay + protocol + client + server + cli)
    npm run build:server

    # App workspace deps not covered by build:server
    npm run build --workspace=@getpaseo/expo-two-way-audio

    # Expo web export for the Electron renderer
    ( cd packages/app && PASEO_WEB_PLATFORM=electron npx expo export --platform web )

    # Desktop main process (tsc only — NOT electron-builder)
    npm run build:main --workspace=@getpaseo/desktop
    ${lib.optionalString isDarwin ''
      # electron-builder rewrites the helper plists in its input distribution.
      cp -R ${electron_44.dist} "$TMPDIR/electron-dist"
      chmod -R u+w "$TMPDIR/electron-dist"
      (
        cd packages/desktop
        # Use the prebuilt icon; compiling the Icon Composer document requires Xcode.
        CSC_IDENTITY_AUTO_DISCOVERY=false npm exec --offline -- electron-builder \
          --config electron-builder.yml --dir --mac --publish never \
          --config.electronDist="$TMPDIR/electron-dist" \
          --config.electronVersion=${electron_44.version} \
          --config.mac.identity=null \
          --config.mac.hardenedRuntime=false \
          --config.mac.notarize=false \
          --config.mac.icon=assets/icon.icns
      )
    ''}
    runHook postBuild
  '';

  installPhase =
    if isDarwin then
      ''
        runHook preInstall

        mkdir -p "$out/Applications" "$out/bin"
        mv packages/desktop/release/mac-arm64/Paseo.app "$out/Applications/"
        contents="$out/Applications/Paseo.app/Contents"
        # Electron locates its helpers relative to the executable, not a symlink.
        makeWrapper "$contents/MacOS/Paseo" "$out/bin/paseo-desktop"

        plutil -lint "$contents/Info.plist"
        test -f "$contents/Resources/app-dist/index.html"
        test -x "$contents/Frameworks/Paseo Helper (Plugin).app/Contents/MacOS/Paseo Helper (Plugin)"
        ELECTRON_RUN_AS_NODE=1 "$out/bin/paseo-desktop" -e '
          const fromServer = require("node:module").createRequire(process.argv[1]);
          const pty = fromServer("node-pty");
          const child = pty.spawn("${stdenv.shell}", ["-c", "test -t 0"]);
          const timer = setTimeout(() => { child.kill(); process.exit(1); }, 10000);
          child.onExit(({ exitCode, signal }) => {
            clearTimeout(timer);
            process.exitCode = signal || exitCode;
          });
        ' "$contents/Resources/app.asar/node_modules/@getpaseo/server/package.json"

        runHook postInstall
      ''
    else
      ''
        runHook preInstall

        mkdir -p $out/share/paseo-desktop $out/bin

        # Compute the runtime file closure:
        #  - upstream's tracer covers the daemon + CLI (spawned by the desktop
        #    app's daemon-manager via @getpaseo/server and @getpaseo/cli);
        #  - a supplemental @vercel/nft trace covers the Electron main/preload
        #    entry points, the CLI passthrough module (dist/run.js) that the
        #    desktop app imports at runtime, and the @getpaseo/server exports
        #    barrel, which the CLI loads via require.resolve() where nft can't
        #    follow it.
        node scripts/trace-daemon.mjs > runtime-files.txt
        node --input-type=module -e '
          import { nodeFileTrace } from "@vercel/nft";
          const { fileList } = await nodeFileTrace(
            [
              "packages/desktop/dist/main.js",
              "packages/desktop/dist/preload.js",
              "packages/server/dist/server/server/exports.js",
              "node_modules/@getpaseo/cli/dist/run.js",
            ],
            {
              base: process.cwd(),
              ignore: ["**/*.test.js", "**/*.e2e.test.js"],
            },
          );
          for (const f of [...fileList].sort()) console.log(f);
        ' >> runtime-files.txt

        # trace-daemon.mjs lists the node-pty addon that node loads. It must be the
        # compiled one, not a prebuild.
        grep '/node-pty/build/Release/pty\.node$' runtime-files.txt

        # Files read via fs APIs rather than require(): the pre-exported Expo web
        # renderer (served through the paseo:// protocol handler), desktop assets
        # (window icons), and the agent skills directory.
        {
          find packages/app/dist -type f
          echo packages/app/package.json
          find packages/desktop/assets -type f
          echo packages/desktop/package.json
          if [ -d skills ]; then find skills -type f; fi
          # Root package.json lets node resolve the workspace layout.
          echo package.json
        } >> runtime-files.txt

        # Materialize the traced closure, preserving directory structure and the
        # node_modules/@getpaseo/* workspace symlinks (tar archives symlinks
        # as-is, which node's module resolution requires).
        sort -u runtime-files.txt | tar cf - --no-recursion -T - \
          | tar xf - -C $out/share/paseo-desktop

        # The trace pulls in prebuilt addons for every platform (musl, arm, ia32).
        find $out/share/paseo-desktop -name '*.node' -path '*/@electron-internal/extract-zip/*' \
          ! -name 'index.${
            if stdenv.hostPlatform.isAarch64 then "linux-arm64-gnu" else "linux-x64-gnu"
          }.node' -delete

        # Hicolor icon for desktop environments
        install -Dm644 packages/desktop/assets/icon.png \
          $out/share/icons/hicolor/512x512/apps/paseo-desktop.png

        # Launcher wraps nixpkgs electron.
        # --no-sandbox: Chromium's setuid sandbox can't live in /nix/store
        # (immutable, no setuid).
        #
        # EXPO_DEV_URL: We run unpackaged via `electron path/to/main.js`, so
        # `app.isPackaged` is false. In that mode main.ts loads `DEV_SERVER_URL`
        # (defaults to http://localhost:8081 — the Expo dev server, which doesn't
        # exist here). Point it at the `paseo://` protocol handler instead, which
        # serves from `__dirname/../../app/dist` (our install layout matches).
        makeWrapper ${electron_44}/bin/electron $out/bin/paseo-desktop \
          --add-flags "$out/share/paseo-desktop/packages/desktop/dist/main.js" \
          --add-flags "--no-sandbox" \
          --set EXPO_DEV_URL "paseo://app/"

        copyDesktopItems

        runHook postInstall
      '';

  desktopItems = lib.optionals isLinux [
    (makeDesktopItem {
      name = "paseo-desktop";
      desktopName = "Paseo";
      genericName = "AI Coding Agents";
      comment = "Self-hosted daemon for AI coding agents";
      exec = "paseo-desktop";
      icon = "paseo-desktop";
      categories = [ "Development" ];
      startupWMClass = "Paseo";
    })
  ];

  passthru.category = "Voice & Transcription";

  meta = {
    description = "Voice-controlled desktop development environment for AI coding agents";
    homepage = "https://paseo.sh";
    changelog = "https://github.com/getpaseo/paseo/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.fromSource ];
    maintainers = with flake.lib.maintainers; [ smdex ];
    mainProgram = "paseo-desktop";
    platforms = lib.platforms.linux ++ [ "aarch64-darwin" ];
  };
})
