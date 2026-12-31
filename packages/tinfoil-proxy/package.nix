{
  lib,
  flake,
  buildGoModule,
  fetchFromGitHub,
  versionCheckHook,
}:

buildGoModule (finalAttrs: {
  pname = "tinfoil-proxy";
  version = "0.3.0";

  src = fetchFromGitHub {
    owner = "tinfoilsh";
    repo = "tinfoil-proxy";
    tag = "v${finalAttrs.version}";
    hash = "sha256-O/HO89hyxotXwYfY12BNb5gKWyvHnZklj/HTeM4rxWQ=";
  };

  vendorHash = "sha256-Yfx4XHDZXYN3EIp27mpWUQJTk6lxcyd8h6dfbmGrwFc=";

  # Upstream's Dockerfile injects the version with -X main.buildVersion=$VERSION.
  # Nix strips the binary itself, so only the version injection is needed here.
  ldflags = [ "-X=main.buildVersion=${finalAttrs.version}" ];

  # We manually set the buildVersion via ldflags, so verify it actually shows up
  # in the installed binary.
  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgramArg = [ "--version" ];

  passthru.category = "Utilities";

  meta = with lib; {
    description = "Local proxy that secures connections to Tinfoil enclaves";
    homepage = "https://github.com/tinfoilsh/tinfoil-proxy";
    changelog = "https://github.com/tinfoilsh/tinfoil-proxy/releases/tag/v${finalAttrs.version}";
    license = licenses.asl20;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ markasoftware ];
    mainProgram = "tinfoil-proxy";
    platforms = platforms.unix;
  };
})
