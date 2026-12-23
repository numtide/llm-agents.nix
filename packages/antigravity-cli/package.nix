{
  mkUpdater,
  lib,
  flake,
  stdenv,
  fetchurl,
  formatelf,
  makeWrapper,
  versionCheckHook,
  versionCheckHomeHook,
  codesignCheckHook,
  mkCodesignCheck,
}:

let
  versionData = builtins.fromJSON (builtins.readFile ./hashes.json);
  inherit (versionData) version urls hashes;

  platform = stdenv.hostPlatform.system;

  srcFor =
    system:
    fetchurl {
      url = urls.${system} or (throw "Unsupported system: ${system}");
      hash = hashes.${system} or (throw "Unsupported system: ${system}");
    };
  teamId = "EQHXZ8M8AV";
in
stdenv.mkDerivation {
  pname = "antigravity-cli";
  inherit version;

  src = srcFor platform;

  nativeBuildInputs = [ makeWrapper ] ++ lib.optionals stdenv.hostPlatform.isLinux [ formatelf ];

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    (lib.getLib stdenv.cc.cc)
  ];

  dontStrip = true;

  sourceRoot = ".";

  installPhase = ''
    runHook preInstall

    install -Dm755 antigravity $out/bin/agy
    # Nix pins the version, so agy's self-updater can only nag about a
    # release the store already controls.
    wrapProgram $out/bin/agy \
      --set AGY_CLI_DISABLE_AUTO_UPDATE true

    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHomeHook
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    codesignCheckHook
    versionCheckHook
  ];
  codesignTeamId = teamId;

  installCheckPhase = lib.optionalString stdenv.hostPlatform.isLinux ''
    runHook preInstallCheck

    grep -q AGY_CLI_DISABLE_AUTO_UPDATE $out/bin/agy
    $out/bin/agy --help >/dev/null

    runHook postInstallCheck
  '';

  passthru.category = "AI Coding Agents";

  passthru.updater = mkUpdater { kind = "script"; };
  passthru.tests.codesign = mkCodesignCheck {
    name = "antigravity-cli";
    inherit teamId;
    srcs = [ (srcFor "aarch64-darwin") ];
  };

  meta = with lib; {
    description = "CLI for Google Antigravity, an agentic development platform";
    homepage = "https://antigravity.google/";
    changelog = "https://antigravity.google/cli";
    license = flake.lib.licenses.unfree;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    maintainers = with maintainers; [ ryoppippi ];
    mainProgram = "agy";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
}
