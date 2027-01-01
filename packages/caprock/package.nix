{
  lib,
  flake,
  buildGoModule,
  buildNpmPackage,
  fetchFromGitHub,
  versionCheckHook,
}:

let
  version = "0.255.0";

  src = fetchFromGitHub {
    owner = "dspv";
    repo = "caprock";
    tag = "v${version}";
    hash = "sha256-E4lNaKOJUQ48Ans5dL8+crQm1lNaDLqMFrPnReUVoQI=";
  };

  frontend = buildNpmPackage {
    pname = "caprock-frontend";
    inherit version src;
    sourceRoot = "${src.name}/ui";
    npmDepsHash = "sha256-DB7Ok+h8XtbAI1rjrLOvql3Txzxb3/DRD+xDM+fxM/I=";
    npmDepsFetcherVersion = 2;

    # vite.config.ts writes to ../internal/api/dist, outside the writable
    # sourceRoot.
    npmBuildFlags = [
      "--"
      "--outDir"
      "dist"
    ];

    installPhase = ''
      runHook preInstall
      cp -r dist $out
      runHook postInstall
    '';
  };
in
buildGoModule {
  pname = "caprock";
  inherit version src;

  vendorHash = "sha256-cZIKq3+56FWkKqo1pHOoLINAXuFArIRxqXeRN/2byTk=";

  # The daemon looks for the other two beside its own binary.
  subPackages = [
    "cmd/caprock"
    "cmd/caprock-hook"
    "cmd/caprock-pty-host"
  ];

  env.CGO_ENABLED = "0";

  ldflags = [
    "-s"
    "-w"
    "-X github.com/dspv/caprock/internal/version.Version=${version}"
  ];

  # The tag carries a committed dashboard that can lag behind ui/.
  preBuild = ''
    rm -rf internal/api/dist
    cp -r ${frontend} internal/api/dist
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgramArg = "version";

  passthru = {
    category = "Usage Analytics";
    inherit frontend;
  };

  meta = {
    description = "Local record of coding-agent sessions, with their cost, plan limits and search";
    homepage = "https://github.com/dspv/caprock";
    changelog = "https://github.com/dspv/caprock/releases/tag/v${version}";
    license = lib.licenses.asl20;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ dspv ];
    mainProgram = "caprock";
    platforms = lib.platforms.unix;
  };
}
