{
  mkUpdater,
  fetchurl,
  lib,
  flake,
  makeWrapper,
  stdenvNoCC,
  unzip,
  codesignCheckHook,
  mkCodesignCheck,
}:

let
  # update.py refreshes these from the app's Sparkle feed. The URL contains a
  # build number that cannot be derived from the version.
  versionData = builtins.fromJSON (builtins.readFile ./hashes.json);

  teamId = "Q6L2SF6YDW";
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "claude-duet";
  inherit (versionData) version;

  src = fetchurl { inherit (versionData) url hash; };

  nativeBuildInputs = [
    makeWrapper
    unzip
  ];

  # The default unpack phase would cd into the single top-level .app it
  # detects; keep the extraction root so installPhase can copy the bundle.
  sourceRoot = ".";

  # Preserve the upstream code signature; fixup could modify sealed files.
  dontFixup = true;

  doInstallCheck = true;
  nativeInstallCheckInputs = [ codesignCheckHook ];
  codesignTeamId = teamId;

  installPhase = ''
    runHook preInstall

    # Aibo is the internal name; upstream's disk image installs it as Claude Duet.
    mkdir -p $out/Applications $out/bin
    cp -a Aibo.app "$out/Applications/Claude Duet.app"
    makeWrapper "$out/Applications/Claude Duet.app/Contents/MacOS/Aibo" $out/bin/claude-duet

    runHook postInstall
  '';

  passthru = {
    category = "AI Assistants";
    updater = mkUpdater { kind = "script"; };
    tests.codesign = mkCodesignCheck {
      name = finalAttrs.pname;
      inherit teamId;
      srcs = [ finalAttrs.src ];
    };
  };

  meta = {
    description = "Desktop app for Claude Duet, Anthropic's proactive AI agent for work";
    homepage = "https://claude.com/product/claude-duet";
    # No versioned changelog exists.
    changelog = "https://claude.com/product/claude-duet";
    license = flake.lib.licenses.unfree;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    maintainers = with lib.maintainers; [ sei40kr ];
    mainProgram = "claude-duet";
    platforms = [ "aarch64-darwin" ];
  };
})
