{
  lib,
  buildGoModule,
  fetchFromGitHub,
  makeWrapper,
  versionCheckHook,
  versionCheckHomeHook,
}:

buildGoModule rec {
  pname = "openface";
  version = "0.3.6";

  src = fetchFromGitHub {
    owner = "openface-ai";
    repo = "openface";
    tag = "v${version}";
    hash = "sha256-6MaSQZbu22sQOFoabqcuM5xSxoebyqb/a8VuKyTSTiw=";
  };

  vendorHash = "sha256-62yIE8Ej63reMWDZVT+2ILe1oEgxQ/HB4lav+I2/kO8=";

  subPackages = [
    "cmd/openface"
    "cmd/openface-api"
    "cmd/openface-seeder"
  ];

  env.CGO_ENABLED = "0";

  ldflags = [
    "-s"
    "-w"
  ];

  nativeBuildInputs = [ makeWrapper ];

  # The Nix store is read-only, thus `openface update` cannot replace the binary.
  postInstall = ''
    wrapProgram $out/bin/openface --set-default OPENFACE_NO_UPDATE_CHECK 1
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];
  versionCheckProgramArg = [ "--version" ];

  passthru.category = "Utilities";

  meta = with lib; {
    description = "Censorship-resistant BitTorrent archive, CLI and Hugging Face proxy for open-weight AI models";
    homepage = "https://openface.co";
    changelog = "https://github.com/openface-ai/openface/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with maintainers; [ kiara ];
    mainProgram = "openface";
    platforms = platforms.unix;
  };
}
