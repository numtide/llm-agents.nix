{
  lib,
  stdenvNoCC,
  platformSource,
  mkUpdater,
  installShellFiles,
  makeWrapper,
  versionCheckHook,
  versionCheckHomeHook,
}:

let
  source = platformSource {
    hashesFile = ./hashes.json;
    platforms = {
      x86_64-linux = "linux_amd64";
      aarch64-linux = "linux_arm64";
      aarch64-darwin = "darwin_arm64";
    };
    urlTemplate = "https://github.com/higgsfield-ai/cli/releases/download/v{version}/hf_{version}_{platform}.tar.gz";
  };
in
stdenvNoCC.mkDerivation {
  pname = "higgsfield-cli";
  inherit (source) version src;

  sourceRoot = ".";

  nativeBuildInputs = [
    installShellFiles
    makeWrapper
  ];

  # Upstream's optional `hf` shortcut is left out: it collides with the
  # Hugging Face CLI.
  installPhase = ''
    runHook preInstall

    install -Dm755 hf $out/bin/higgsfield
    wrapProgram $out/bin/higgsfield --set HIGGSFIELD_NO_UPDATE_CHECK 1
    ln -s higgsfield $out/bin/higgs

    runHook postInstall
  '';

  postInstall = lib.optionalString (stdenvNoCC.buildPlatform.canExecute stdenvNoCC.hostPlatform) ''
    export HOME=$(mktemp -d)
    installShellCompletion --cmd higgsfield \
      --bash <($out/bin/higgsfield completion bash) \
      --fish <($out/bin/higgsfield completion fish) \
      --zsh <($out/bin/higgsfield completion zsh)
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "Utilities";
  passthru.updater = mkUpdater (
    source.updater
    // {
      versionSource = {
        type = "github";
        owner = "higgsfield-ai";
        repo = "cli";
      };
    }
  );

  meta = {
    description = "Generate images, videos, audio and 3D assets with Higgsfield AI from the terminal";
    homepage = "https://github.com/higgsfield-ai/cli";
    changelog = "https://github.com/higgsfield-ai/cli/releases/tag/v${source.version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    maintainers = with lib.maintainers; [ sei40kr ];
    mainProgram = "higgsfield";
    inherit (source) platforms;
  };
}
