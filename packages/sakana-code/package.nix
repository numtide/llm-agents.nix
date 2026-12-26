{
  lib,
  flake,
  stdenv,
  platformSource,
  makeWrapper,
  versionCheckHook,
  versionCheckHomeHook,
  codesignCheckHook,
  mkCodesignCheck,
  mkUpdater,
}:

let
  source = platformSource {
    hashesFile = ./hashes.json;
    platforms = {
      x86_64-linux = "linux-x86_64";
      aarch64-linux = "linux-aarch64";
      aarch64-darwin = "darwin-aarch64";
    };
    urlTemplate = "https://dl.code.sakana.ai/cli/v1/{platform}/{version}/sakana.tar.gz";
  };
  teamId = "CR7HKR93G3";
in
stdenv.mkDerivation {
  pname = "sakana-code";
  inherit (source) version src;

  # The tarball holds the single `sakana` binary at its root.
  sourceRoot = ".";

  nativeBuildInputs = [ makeWrapper ];

  # The Linux build is a static-pie executable and the darwin one is a signed
  # universal binary: neither needs patching, and stripping would break the
  # signature.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 sakana $out/bin/sakana

    runHook postInstall
  '';

  # A release build updates itself into $SAKANA_HOME/cli; the Nix store copy
  # must not. --argv0 keeps the process name `sakana` instead of
  # `.sakana-wrapped`.
  postFixup = ''
    wrapProgram $out/bin/sakana \
      --argv0 sakana \
      --set SAKANA_DISABLE_AUTOUPDATE 1
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [ codesignCheckHook ];
  codesignTeamId = teamId;

  passthru.category = "AI Coding Agents";
  passthru.tests.codesign = mkCodesignCheck {
    name = "sakana-code";
    inherit teamId;
    srcs = source.darwinSrcs;
  };
  passthru.updater = mkUpdater (
    source.updater
    // {
      versionSource = {
        type = "text";
        url = "https://dl.code.sakana.ai/cli/feeds/stable";
      };
    }
  );

  meta = with lib; {
    description = "Coding agent from Sakana AI, built for Sakana Fugu";
    homepage = "https://sakana.ai/code/";
    changelog = "https://github.com/SakanaAI/SakanaCode/releases";
    downloadPage = "https://sakana.ai/code/";
    license = licenses.asl20;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    maintainers = with flake.lib.maintainers; [ siraken ];
    mainProgram = "sakana";
    platforms = source.platforms;
  };
}
