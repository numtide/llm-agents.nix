# Adapted from https://github.com/getpaseo/paseo/blob/v0.13.2/nix/package.nix.
{
  lib,
  stdenv,
  flake,
  buildNpmPackage,
  fetchFromGitHub,
  nodejs_22,
  python3,
  makeWrapper,
  formatelf,
  libuv,
  versionCheckHook,
  versionCheckHomeHook,
}:

buildNpmPackage (finalAttrs: {
  pname = "paseo";
  version = "0.22.0";

  src = fetchFromGitHub {
    owner = "getpaseo";
    repo = "paseo";
    tag = "v${finalAttrs.version}";
    hash = "sha256-CB+gBpF3A3IsqBpYuJmY0xVEDJYF9CVdcpsmiJ50UG4=";
  };

  nodejs = nodejs_22;

  npmDepsHash = "sha256-lL5E99eLe3YtGZCmb5MzCdgOK3iz0uJ08JLfFq+EpyQ=";
  npmDepsFetcherVersion = 2;

  # Skip dependency install scripts that download binaries outside the sandbox.
  # Apply the monorepo patches and rebuild only node-pty explicitly below.
  npmRebuildFlags = [ "--ignore-scripts" ];

  nativeBuildInputs = [
    python3
    makeWrapper
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [ formatelf ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    libuv
    stdenv.cc.cc.lib
  ];

  dontNpmBuild = true;

  buildPhase = ''
    runHook preBuild

    npm run postinstall
    npm_config_build_from_source=true npm_config_nodedir=${finalAttrs.nodejs} \
      npm rebuild node-pty --workspace @getpaseo/server

    npm run build:server
    # the browser UI the daemon serves with PASEO_WEB_UI_ENABLED
    npm run build --workspace=@getpaseo/expo-two-way-audio
    npm run build:daemon-web-ui

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    # Upstream traces the daemon, CLI, workers, native addons and runtime assets.
    mkdir -p "$out/libexec/paseo"
    node scripts/trace-daemon.mjs > daemon-files.txt
    while IFS= read -r path; do
      [ -z "$path" ] && continue
      mkdir -p "$out/libexec/paseo/$(dirname "$path")"
      cp -aT "$path" "$out/libexec/paseo/$path"
    done < daemon-files.txt

    cp package.json "$out/libexec/paseo/"
    cp -r packages/server/dist/server/web-ui "$out/libexec/paseo/packages/server/dist/server/"

    # Terminal shell hooks execute the retained CLI without a system Node.
    patchShebangs --build "$out/libexec/paseo"

    mkdir -p "$out/bin"
    makeWrapper ${finalAttrs.nodejs}/bin/node "$out/bin/paseo-server" \
      --add-flags "$out/libexec/paseo/packages/server/dist/scripts/supervisor-entrypoint.js" \
      --set PASEO_NODE_ENV production
    makeWrapper ${finalAttrs.nodejs}/bin/node "$out/bin/paseo" \
      --add-flags "$out/libexec/paseo/packages/cli/dist/index.js" \
      --set NODE_PATH "$out/libexec/paseo/node_modules"

    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  postInstallCheck = ''
    test -f "$out/libexec/paseo/packages/server/dist/server/web-ui/index.html"
  '';

  passthru.category = "Workflow & Project Management";
  passthru.updateOnNixbot = true;

  meta = {
    description = "Self-hosted daemon and CLI for orchestrating coding agents";
    homepage = "https://paseo.sh";
    changelog = "https://github.com/getpaseo/paseo/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.fromSource ];
    maintainers = with flake.lib.maintainers; [ sleroq ];
    mainProgram = "paseo";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
})
