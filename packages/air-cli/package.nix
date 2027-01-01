{
  lib,
  flake,
  stdenvNoCC,
  platformSource,
  mkUpdater,
  versionCheckHook,
  versionCheckHomeHook,
  codesignCheckHook,
  mkCodesignCheck,
}:

let
  pname = "air-cli";
  source = platformSource {
    hashesFile = ./hashes.json;
    platforms = {
      x86_64-linux = "linux_x86_64";
      aarch64-linux = "linux_arm64";
      aarch64-darwin = "darwin_arm64";
    };
    urlTemplate = "https://download.jetbrains.com/air-cli/{version}/air-cli_{version}_{platform}.tar.gz";
  };
  teamId = "2ZEFAR8TH3";
in
stdenvNoCC.mkDerivation {
  inherit pname;
  inherit (source) version src;

  sourceRoot = ".";
  dontStrip = true;
  dontPatchELF = true; # The Linux binaries are statically linked.

  installPhase = ''
    runHook preInstall

    install -Dm755 air "$out/bin/air"

    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ]
  ++ lib.optionals stdenvNoCC.hostPlatform.isDarwin [ codesignCheckHook ];
  postInstallCheck = ''
    "$out/bin/air" agents --help
  '';
  codesignTeamId = teamId;

  passthru = {
    category = "AI Coding Agents";
    tests.codesign = mkCodesignCheck {
      name = pname;
      inherit teamId;
      srcs = source.darwinSrcs;
    };
    updater = mkUpdater (
      source.updater
      // {
        versionSource = {
          type = "text";
          url = "https://download.jetbrains.com/air-cli/stable/version.txt";
        };
      }
    );
  };

  meta = with lib; {
    description = "Connect AI coding agents to JetBrains Air";
    homepage = "https://www.jetbrains.com/air/";
    changelog = "https://blog.jetbrains.com/air/";
    license = flake.lib.licenses.unfree;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    maintainers = with flake.lib.maintainers; [ jh0nz ];
    mainProgram = "air";
    platforms = source.platforms;
  };
}
