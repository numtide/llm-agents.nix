{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  nodejs-slim,
}:
let
  # Copied from Hermes' pm/lock.json packages.pnpm without reshaping it.
  pin = builtins.fromJSON (builtins.readFile ./pnpm-pin.json);
  platforms = {
    aarch64-darwin = "darwin-arm64";
    x86_64-darwin = "darwin-x64";
    aarch64-linux = "linux-arm64";
    x86_64-linux = "linux-x64";
  };
  system = stdenv.hostPlatform.system;
  target = platforms.${system} or (throw "Hermes pnpm has no binary for ${system}");
  artifacts = pin.artifacts.${target};
  fetchArtifact = prefix:
    fetchurl (
      lib.findSingle (artifact: lib.hasPrefix prefix artifact.url)
        (throw "Hermes pnpm pin is missing ${prefix} for ${target}")
        (throw "Hermes pnpm pin has multiple matches for ${prefix} on ${target}")
        artifacts
    );
in
stdenv.mkDerivation (finalAttrs: {
  pname = "hermes-pnpm";
  inherit (pin) version;

  src = fetchArtifact "https://registry.npmjs.org/@pnpm/exe.${target}/";
  launcher = fetchArtifact "https://registry.npmjs.org/pnpm/";

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ autoPatchelfHook ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.lib ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin"
    install -m755 pnpm "$out/pnpm"
    ln -s ../pnpm "$out/bin/pnpm"

    # Use only dist/ from the launcher archive: it contains bundled node-gyp,
    # while the launcher script itself would try to download pnpm at runtime.
    tar -xzf "$launcher" -C "$out" --strip-components=1 package/dist

    runHook postInstall
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck
    test -f "$out/dist/node_modules/node-gyp/bin/node-gyp.js"
    test "$(cd "$TMPDIR" && "$out/bin/pnpm" --version)" = ${lib.escapeShellArg finalAttrs.version}
    runHook postInstallCheck
  '';

  # fetchPnpmDeps uses this Node to run its SQLite store normalizer.
  passthru = { inherit nodejs-slim; };

  meta = {
    description = "Pinned pnpm executable for the Hermes workspace";
    homepage = "https://pnpm.io/";
    license = lib.licenses.mit;
    mainProgram = "pnpm";
    platforms = builtins.attrNames platforms;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
})
