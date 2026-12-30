{
  lib,
  flake,
  stdenv,
  fetchFromGitHub,
  fetchPnpmDeps,
  fetchurl,
  pnpm_11,
  pnpmConfigHook,
  pnpmBuildHook,
  nodejs_24,
  node-gyp,
  pkg-config,
  formatelf,
  playwright-driver,
  libsecret,
  libxkbcommon,
  python3,
  cacert,
  electron_44,
  makeBinaryWrapper,
  installShellFiles,
  makeDesktopItem,
  rustPlatform,
  versionCheckHook,
  versionCheckHomeHook,
  vulkan-loader,
  cctools,
  libicns,
  writeText,
  xcbuild,
  connectEnv ? { },
}:

let
  pname = "t3code";
  version = "0.1.18";
  # Upstream's lockfile needs pnpm >= 11.28.12 (pnpm/pnpm#17922); nixpkgs'
  # 11.27.0 rejects it with ERR_PNPM_OUTDATED_LOCKFILE.
  pnpm = pnpm_11.overrideAttrs (_: {
    version = "11.29.1";
    src = fetchurl {
      url = "https://registry.npmjs.org/pnpm/-/pnpm-11.29.1.tgz";
      hash = "sha256-gNs8Vqk+kVJo6eD0TPmN9BvoEaABS8Abu5wacy/CEc8=";
    };
  });

  src = fetchFromGitHub {
    owner = "pingdotgg";
    repo = "t3code";
    tag = "v${version}";
    hash = "sha256-XZCFcfX3hXEYxmWjqo+18tLf/pGuvkUye1K8WXK9L04=";
  };

  # The web build's third-party-licenses vite plugin downloads SPDX license
  # texts unless they are already cached under .generated/. Keep rev in sync
  # with SPDX_LICENSE_LIST_REVISION in scripts/lib/third-party-licenses.ts.
  spdxLicenses = fetchFromGitHub {
    owner = "spdx";
    repo = "license-list-data";
    rev = "c4a7237ec8f4654e867546f9f409749300f1bf4c";
    sparseCheckout = [ "json/details" ];
    hash = "sha256-DnrdJ13M8Vf8Dq8qKlO7Ad5jXa8L9YU9PBlpp7B9BoI=";
  };

  resourceMonitor = rustPlatform.buildRustPackage {
    pname = "t3code-resource-monitor";
    inherit version src;

    sourceRoot = "${src.name}/native/resource-monitor";
    checkFlags = [
      # inspects the test process's own RSS via procfs, 0 on some builders
      "--skip=tests::loads_details_when_an_existing_process_becomes_selected"
      # compares against ps, which the darwin sandbox lacks
      "--skip=mac_process_identities::reports_the_same_process_group_and_start_second_as_ps"
    ];
    cargoHash = "sha256-QartZALjE2BxgfKcV3CJjtG6oSNE/Vcbz2ESx1UrRbk=";
  };

  hyprlandSnapShot = rustPlatform.buildRustPackage {
    pname = "t3code-hyprland-snap-shot";
    inherit version src;

    sourceRoot = "${src.name}/native/hyprland-snap-shot";
    cargoHash = "sha256-oki1DAzUJ/8YIFhaJlw2wOukiQMcAaexdJqxDcFXFW4=";
  };

  kdeSnapShot = rustPlatform.buildRustPackage {
    pname = "t3code-kde-snap-shot";
    inherit version src;

    sourceRoot = "${src.name}/native/kde-snap-shot";
    # spawns dbus-daemon --session, unavailable in the sandbox
    checkFlags = [
      "--skip=transport_tests::"
      "--skip=feedback::tests::"
    ];
    cargoHash = "sha256-ZbetrRAvnNLLS51IwR9xLb1NhnpFQB4J1ahn4CthJy0=";
  };

  platformKey =
    {
      x86_64-linux = "linux-x64";
      aarch64-linux = "linux-arm64";
      aarch64-darwin = "darwin-arm64";
    }
    .${stdenv.hostPlatform.system};

  pnpmWorkspaces = [
    "@t3tools/monorepo"
    "t3..."
    "@t3tools/desktop..."
    "@t3tools/scripts..."
  ];

  appName = "T3 Code (Beta)";
  desktopIcon =
    if stdenv.hostPlatform.isDarwin then
      "assets/prod/black-macos-1024.png"
    else
      "assets/prod/black-universal-1024.png";

  macApp = {
    appId = "com.t3tools.t3code";
    productName = appName;
    asar = false;
    electronDist = "electron";
    electronVersion = electron_44.version;
    extraResources = [
      {
        from = "${resourceMonitor}/bin";
        to = "resource-monitor";
      }
    ];
    files = [ "index.js" ];
    mac = {
      icon = "icon.icns";
      identity = null;
      extendInfo = {
        LSEnvironment = {
          PATH = "@providerPath@:/usr/bin:/bin:/usr/sbin:/sbin";
          T3CODE_TELEMETRY_ENABLED = "false";
        };
        NSAppleEventsUsageDescription = "T3 Code lets commands run by terminals and coding agents control other apps.";
        NSLocalNetworkUsageDescription = "T3 Code connects to devices on your local network for remote environments and commands run by terminals and coding agents.";
      };
    };
    protocols = [
      {
        name = "T3 Code";
        schemes = [ "t3code" ];
      }
    ];
  };

  desktopItem = makeDesktopItem {
    name = "t3code";
    desktopName = appName;
    comment = "Control surface for coding agents";
    exec = "t3code-desktop %U";
    icon = "t3code";
    categories = [ "Development" ];
    mimeTypes = [ "x-scheme-handler/t3code" ];
    # On Wayland the app_id comes from app.setDesktopName(), which upstream
    # hardcodes to com.t3tools.T3Code.desktop. X11 uses `--class t3code`, which
    # shells still match to this entry by its t3code.desktop file name.
    startupWMClass = "com.t3tools.T3Code";
  };
in
stdenv.mkDerivation {
  inherit
    pname
    version
    src
    pnpmWorkspaces
    ;

  outputs = [
    "out"
    "desktop"
  ]
  ++ lib.optional stdenv.hostPlatform.isDarwin "app";

  strictDeps = true;
  __structuredAttrs = true;

  # Public production identifiers, also embedded in upstream release builds.
  # loadRepoEnv supplies the corresponding VITE_* values for the web frontend.
  env = {
    T3CODE_RELAY_URL = "https://relay.t3.codes";
    T3CODE_CLERK_PUBLISHABLE_KEY = "pk_live_Y2xlcmsudDMuY29kZXMk";
    T3CODE_CLERK_JWT_TEMPLATE = "t3-relay";
    T3CODE_CLERK_CLI_OAUTH_CLIENT_ID = "hzxSgY2cH10sDU2r";
  }
  // connectEnv;

  pnpmDeps = fetchPnpmDeps {
    inherit
      pnpm
      pname
      version
      src
      pnpmWorkspaces
      ;
    fetcherVersion = 4;
    hash = "sha256-HfaF4cv73rptmz3Fsjq6j8SjrxEgdrjrp0HPliLL5Gg=";
  };

  nativeBuildInputs = [
    cacert
    installShellFiles
    makeBinaryWrapper
    node-gyp
    nodejs_24
    pnpm
    pnpmBuildHook
    pnpmConfigHook
    python3
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    formatelf
    pkg-config
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    cctools.libtool
    libicns
    xcbuild
  ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    # build:desktop compiles native/browser-secret against it
    libsecret
    # for autoPatchelf of prebuilt native modules
    libxkbcommon # xa11y
    stdenv.cc.cc.lib
    vulkan-loader # transcribe-cpp GPU backend
  ];

  # We run electron on an unpacked tree, so app.isPackaged is false and the
  # backend would treat the store path as the workspace root (#9182).
  postPatch = ''
    substituteInPlace apps/desktop/src/app/DesktopEnvironment.ts \
      --replace-fail "backendCwd: input.isPackaged ? homeDirectory : appRoot," "backendCwd: homeDirectory," \
      --replace-fail "const appRoot = input.isPackaged ? input.appPath : rootDir;" "const appRoot = rootDir;"

    spdxRev=$(sed -n 's/^const SPDX_LICENSE_LIST_REVISION = "\(.*\)";/\1/p' scripts/lib/third-party-licenses.ts)
    if [[ "$spdxRev" != "${spdxLicenses.rev}" ]]; then
      echo "error: upstream pins SPDX license-list-data $spdxRev, update spdxLicenses" >&2
      exit 1
    fi
    spdxVer=$(sed -n 's/^const SPDX_LICENSE_LIST_VERSION = "\(.*\)";/\1/p' scripts/lib/third-party-licenses.ts)
    mkdir -p .generated/third-party-licenses/spdx
    ln -s ${spdxLicenses}/json/details ".generated/third-party-licenses/spdx/$spdxVer"
  ''
  # T3 downloads Chrome for Testing's headless shell into $T3CODE_HOME on first
  # use, where it cannot load its libraries. Use the nixpkgs build instead.
  + lib.optionalString stdenv.hostPlatform.isLinux ''
    headlessShell=$(echo ${playwright-driver.components.chromium-headless-shell}/chrome-headless-shell-*/chrome-headless-shell)
    test -x "$headlessShell"
    substituteInPlace apps/server/src/preview/PreviewBrowser.ts \
      --replace-fail \
        'const executable = path.join(installRoot, release.version, executableName);' \
        "const executable = \"$headlessShell\";"
  '';

  preBuild = ''
    export pnpm_config_verify_deps_before_run=false

    node scripts/update-release-package-versions.ts ${version}

    upstream_electron=$(node -p "require('./apps/desktop/package.json').dependencies.electron")
    upstream_major=''${upstream_electron#^}
    upstream_major=''${upstream_major%%.*}
    nix_major=${lib.versions.major electron_44.version}
    if (( upstream_major > nix_major )); then
      echo "error: upstream expects Electron $upstream_electron but nixpkgs provides ${electron_44.version}" >&2
      exit 1
    fi

    export npm_config_nodedir=${nodejs_24}
    export ELECTRON_SKIP_BINARY_DOWNLOAD=1
    pnpm rebuild --pending "''${pnpmInstallFlags[@]}" \
      --filter '!@t3tools/monorepo'
  '';

  pnpmBuildScript = "build:desktop";

  # Dependencies include prebuilt artifacts for foreign systems and statically
  # linked executables, which must not be patched or audited as host binaries.
  dontPatchELF = true;
  dontAutoPatchelf = true;
  noAuditTmpdir = true;

  installPhase = ''
    runHook preInstall

    # Deploy isolated production graphs instead of the whole workspace store.
    pnpm --filter t3 deploy --prod --offline "$out/libexec/t3code/apps/server"

    mkdir -p "$out/libexec/t3code/apps/server/dist/resource-monitor/${platformKey}"
    install -Dm755 ${resourceMonitor}/bin/t3-resource-monitor \
      "$out/libexec/t3code/apps/server/dist/resource-monitor/${platformKey}/t3-resource-monitor"

    mkdir -p "$out/bin"
    makeWrapper ${lib.getExe nodejs_24} "$out/bin/t3" \
      --add-flags "$out/libexec/t3code/apps/server/dist/bin.mjs"

    pnpm --filter @t3tools/desktop deploy --prod --offline "$desktop/libexec/t3code/apps/desktop"
    cp -r --no-preserve=mode apps/desktop/dist-electron "$desktop/libexec/t3code/apps/desktop/"
    mkdir -p "$desktop/libexec/t3code/apps/desktop/prod-resources"
    install -Dm444 ${desktopIcon} \
      "$desktop/libexec/t3code/apps/desktop/prod-resources/icon.png"

    ln -s "$out/libexec/t3code/apps/server" "$desktop/libexec/t3code/apps/server"

    mkdir -p "$desktop/libexec/t3code/apps/desktop/prod-resources/resource-monitor"
    ln -s \
      "$out/libexec/t3code/apps/server/dist/resource-monitor/${platformKey}/t3-resource-monitor" \
      "$desktop/libexec/t3code/apps/desktop/prod-resources/resource-monitor/t3-resource-monitor"

    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      install -Dm755 native/browser-secret/build/${stdenv.hostPlatform.node.arch}/t3-browser-secret \
        "$desktop/libexec/t3code/apps/desktop/prod-resources/browser-secret/t3-browser-secret"
      install -Dm755 ${hyprlandSnapShot}/bin/t3-hyprland-snap-shot \
        "$desktop/libexec/t3code/native/hyprland-snap-shot/target/release/t3-hyprland-snap-shot"
      install -Dm755 ${kdeSnapShot}/bin/t3-kde-snap-shot \
        "$desktop/libexec/t3code/native/kde-snap-shot/target/release/t3-kde-snap-shot"
    ''}

    find "$out/libexec/t3code" "$desktop/libexec/t3code" -xtype l -delete

    # Native modules ship prebuilds for every platform, and node-pty also
    # bundles Windows-only ConPTY binaries.
    find "$out/libexec/t3code" "$desktop/libexec/t3code" \
      \( -path '*/prebuilds/*' ! -path '*/prebuilds/*/*' ! -name ${platformKey} \
        -o -path '*/node-pty/third_party' \) \
      -prune -exec rm -r {} +

    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      mkdir -p "$desktop/bin"
      makeWrapper ${lib.getExe electron_44} "$desktop/bin/t3code-desktop" \
        --add-flags "$desktop/libexec/t3code/apps/desktop" \
        --inherit-argv0
    ''}

    mkdir -p "$desktop/share/icons/hicolor/scalable/apps"
    install -Dm444 ${desktopIcon} "$desktop/share/icons/t3code.png"
    install -Dm444 assets/prod/logo.svg "$desktop/share/icons/hicolor/scalable/apps/t3code.svg"
    cp -r ${desktopItem}/share/applications "$desktop/share/"

    ${lib.optionalString stdenv.hostPlatform.isDarwin ''
      find "$out/libexec/t3code" "$desktop/libexec/t3code" \
        -path '*/node-pty/prebuilds/darwin-*/spawn-helper' \
        -exec chmod 755 {} +

      mkdir mac
      png2icns mac/icon.icns ${desktopIcon}
      cp -R ${electron_44.dist} mac/electron
      chmod -R u+w mac/electron
      echo "require('$desktop/libexec/t3code/apps/desktop');" > mac/index.js
      echo '{ "name": "t3code", "productName": "${appName}", "version": "${version}" }' > mac/package.json
      node apps/desktop/node_modules/electron-builder/cli.js --dir --publish never \
        --projectDir mac --config ${writeText "electron-builder.json" (builtins.toJSON macApp)}
      mkdir -p "$app/Applications"
      cp -R mac/dist/mac*/*.app "$app/Applications/"
    ''}

    runHook postInstall
  '';

  # Electron, unlike node, does not already have libstdc++ loaded for
  # prebuilt native modules (#10125). Limited to .node/.so because the trees
  # also hold static-pie executables; musl prebuilds would fail autoPatchelf.
  postFixup = lib.optionalString stdenv.hostPlatform.isLinux ''
    find "$out/libexec/t3code" "$desktop/libexec/t3code" -type f -name '*.node' \
      \( -name '*musl*' -o -path '*/musl_*/*' \) -delete
    mapfile -d "" nativeLibs < <(
      find "$out/libexec/t3code" "$desktop/libexec/t3code" -type f \
        \( -name '*.node' -o -name '*.so' -o -name '*.so.*' \) -print0
    )
    autoPatchelf -- "''${nativeLibs[@]}"
  '';

  postInstall = ''
    for shell in bash fish zsh; do
      installShellCompletion --cmd t3 --"$shell" <("$out/bin/t3" --completions "$shell")
    done
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];
  versionCheckProgramArg = [ "--version" ];

  passthru = {
    category = "AI Coding Agents";
    inherit
      appName
      hyprlandSnapShot
      kdeSnapShot
      resourceMonitor
      ;
  };

  meta = {
    description = "Control surface for coding agents";
    homepage = "https://t3.codes";
    changelog = "https://github.com/pingdotgg/t3code/releases/tag/v${version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ dancodes ];
    mainProgram = "t3";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
}
