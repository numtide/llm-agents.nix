{
  buildNpmPackage,
  fetchurl,
  flake,
  git,
  jq,
  lib,
  lsof,
  makeWrapper,
  mkUpdater,
  nodejs_24,
  runCommand,
  sqlite,
  stdenv,
  util-linux,
  versionCheckHook,
}:

let
  hashes = lib.importJSON ./hashes.json;
  inherit (hashes) version;
  tarball = fetchurl {
    url = "https://registry.npmjs.org/agentrinse/-/agentrinse-${version}.tgz";
    hash = hashes.sourceHash;
  };
  runtimeTools = [
    git
    lsof
    sqlite
  ]
  ++ lib.optional stdenv.hostPlatform.isLinux util-linux;
in
buildNpmPackage {
  pname = "agentrinse";
  inherit version;
  nodejs = nodejs_24;
  src = runCommand "agentrinse-${version}-source" { nativeBuildInputs = [ jq ]; } ''
    mkdir -p "$out"
    tar -xzf ${tarball} -C "$out" --strip-components=1
    jq 'del(.devDependencies)' "$out/package.json" > manifest.json
    mv manifest.json "$out/package.json"
    cp ${./package-lock.json} "$out/package-lock.json"
  '';

  npmDepsFetcherVersion = 2;
  npmDepsHash = hashes.npmDepsHash;
  dontNpmBuild = true;
  # The npm release includes the compiled CLI. Koffi loads its native addon
  # from an architecture-specific optional dependency already in the lock.
  npmRebuildFlags = [ "--ignore-scripts" ];

  nativeBuildInputs = [ makeWrapper ];
  postFixup = ''
    wrapProgram "$out/bin/agentrinse" --suffix PATH : ${lib.makeBinPath runtimeTools}
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  postInstallCheck = ''
    export HOME="$TMPDIR/agentrinse-home"
    export OPENCLAW_STATE_DIR="$HOME/.openclaw-example"
    export XDG_STATE_HOME="$HOME/state"
    mkdir -p "$OPENCLAW_STATE_DIR/memory"
    ${nodejs_24}/bin/node -e 'require(process.argv[1]).sizeof("int")' \
      "$out/lib/node_modules/agentrinse/node_modules/koffi"
    "$out/bin/agentrinse" audit --providers openclaw --no-state --redact --json > report.json
    ${jq}/bin/jq -e '.status == "ok" and (.data.findings | length == 1) and
      all(.data.findings[]; .resource.adapter == "openclaw" and (.candidateActions | length == 0))' report.json
    test ! -e "$XDG_STATE_HOME"
  '';

  passthru.category = "Utilities";
  passthru.updater = mkUpdater {
    kind = "npm";
    purl = "pkg:npm/agentrinse";
    stripDevDependencies = true;
  };

  meta = {
    description = "Inventory agent storage and plan cleanup of developer workspaces";
    homepage = "https://github.com/vincentkoc/agentrinse";
    changelog = "https://github.com/vincentkoc/agentrinse/releases/tag/v${version}";
    license = lib.licenses.mit;
    sourceProvenance = [
      lib.sourceTypes.fromSource
      lib.sourceTypes.binaryNativeCode
    ];
    maintainers = [ flake.lib.maintainers.vincentkoc ];
    mainProgram = "agentrinse";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
}
