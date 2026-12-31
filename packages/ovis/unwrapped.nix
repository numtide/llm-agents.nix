{
  lib,
  stdenv,
  flake,
  fetchFromGitHub,
  bun2nixLib,
  rustPlatform,
  bun,
  formatelf,
  mkUpdater,
  runCommand,
  patch,
}:
let
  versionData = builtins.fromJSON (builtins.readFile ./hashes.json);
  inherit (versionData) version hash cargoHash;
  src = fetchFromGitHub {
    owner = "devswha";
    repo = "ovis";
    tag = "v${version}";
    inherit hash;
  };
  # Mirrors upstream package.json; reading it from src would need IFD.
  patchedDependencies = {
    "@capacitor/barcode-scanner@3.1.5" = "apps/mobile/patches/@capacitor%2Fbarcode-scanner@3.1.5.patch";
    "@tanstack/highlight@1.2.12" = "patches/@tanstack%2Fhighlight@1.2.12.patch";
  };
  # fetchBunDeps ignores overrides for packages absent from bun.nix, which would drop a patch silently.
  missingPatched = lib.filter (name: !(bunPackages ? ${name})) (lib.attrNames patchedDependencies);
  bunPackages = import ./bun.nix { fetchurl = lib.id; };
  # The server prefers this host over the Node sidecar, which stays as its fallback.
  ptySidecar = rustPlatform.buildRustPackage {
    pname = "ovis-pty-sidecar";
    inherit version src cargoHash;
    cargoRoot = "crates/pty-sidecar";
    buildAndTestSubdir = "crates/pty-sidecar";
  };
in
stdenv.mkDerivation {
  pname = "ovis-unwrapped";
  inherit version src;

  nativeBuildInputs = [
    bun2nixLib.hook
    bun
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [ formatelf ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.lib ];

  bunDeps =
    assert lib.assertMsg (
      missingPatched == [ ]
    ) "ovis: patched dependencies missing from bun.nix: ${toString missingPatched}";
    bun2nixLib.fetchBunDeps {
      bunNix = ./bun.nix;
      # The hook removes patchedDependencies; its cache must already contain the patches.
      # The helper imports patch files at evaluation time, which requires IFD for fetched sources.
      overrides = lib.mapAttrs (
        name: patchFile: pkg:
        runCommand "patched-${lib.strings.sanitizeDerivationName name}" { nativeBuildInputs = [ patch ]; }
          ''
            mkdir -p $out
            cp -r ${pkg}/. $out/
            chmod -R u+w $out
            patch -p1 -d $out < ${src}/${patchFile}
          ''
      ) patchedDependencies;
    };
  # As in upstream's bunfig.toml: apps/web is no workspace and finds @ovis/sdk only in the root node_modules.
  # Darwin's default clonefile copies the store cache's read-only dir perms, which blocks nested node_modules.
  bunInstallFlags = [
    "--linker=hoisted"
    "--backend=hardlink"
  ];
  dontUseBunBuild = true;
  dontUseBunInstall = true;
  dontRunLifecycleScripts = true;

  # Both programs are updated through Nix, never through the web UI.
  postPatch = ''
    substituteInPlace apps/host/index.ts \
      --replace-fail 'herdrUpdate: new HerdrUpdater(), ' ""
  '';

  buildPhase = ''
    runHook preBuild
    bun run build
    # Upstream's own installer, so the file and its ownership banner match a manual
    # install. It writes under $HOME, which bun2nix's hook points at a scratch directory.
    bun scripts/install-pi-integration.ts
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    mkdir -p $out/share/ovis/bin
    # node_modules links every workspace, so all of apps and packages have to be there.
    # The server imports install.sh as text when it starts.
    cp -r server apps packages skills dist node_modules package.json bunfig.toml install.sh $out/share/ovis/
    # For pi's extension directory; the server itself never loads it.
    install -Dm644 $HOME/.pi/agent/extensions/herdr-web-ui.js $out/share/ovis/integrations/pi/herdr-web-ui.js

    # Where the server looks without OVIS_PTY_SIDECAR_BIN, which the servers it starts for
    # herdr-core's other machines never inherit; the record vouches for this binary and version.
    sidecar=${lib.getExe' ptySidecar "ovis-pty-sidecar"}
    ln -s $sidecar $out/share/ovis/bin/ovis-pty-sidecar
    printf '{"version":"%s","sha256":"%s"}\n' ${version} "$(sha256sum $sidecar | cut -d' ' -f1)" \
      > $out/share/ovis/bin/ovis-pty-sidecar.json
    ${lib.optionalString (stdenv.hostPlatform.isLinux && !stdenv.hostPlatform.isMusl) ''
      # musl variants cannot run on the glibc host and fail ELF dependency checks.
      find "$out/share/ovis/node_modules" \
        -type d -name '*-musl' -prune -exec rm -rf -- {} +
      find "$out/share/ovis/node_modules" \
        -type f -name '*-musl.node' -delete
    ''}
    runHook postInstall
  '';

  passthru.ptySidecar = ptySidecar;
  passthru.updater = mkUpdater {
    kind = "bun-github";
    purl = "pkg:github/devswha/ovis";
    # Builds only the sidecar's vendor FOD to recover the hash.
    flakeAttr = ".#ovis.ptySidecar.cargoDeps";
    depHashKey = "cargoHash";
  };

  meta = with lib; {
    description = "Browser and phone client for herdr terminal workspaces";
    homepage = "https://github.com/devswha/ovis";
    changelog = "https://github.com/devswha/ovis/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [
      fromSource
      binaryNativeCode
    ];
    maintainers = with flake.lib.maintainers; [ mulatta ];
    platforms = platforms.unix;
  };
}
