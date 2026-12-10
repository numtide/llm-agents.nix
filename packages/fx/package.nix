{
  lib,
  stdenv,
  flake,
  fetchFromGitHub,
  zig_0_17,
  versionCheckHook,
  versionCheckHomeHook,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "fx";
  version = "0.0.20";

  src = fetchFromGitHub {
    owner = "vercel-labs";
    repo = "fx";
    tag = "v${finalAttrs.version}";
    hash = "sha256-zZLMPM8X0vvn7I+EpsQ0wkH0IvB0QYGuAXsxk1qyAWs=";
  };

  nativeBuildInputs = [ zig_0_17.hook ];

  zigBuildFlags = [ "-Doptimize=ReleaseSafe" ];

  doCheck = false;

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "AI Coding Agents";

  meta = with lib; {
    description = "Tiny, open, embeddable, native coding agent";
    homepage = "https://github.com/vercel-labs/fx";
    changelog = "https://github.com/vercel-labs/fx/releases/tag/v${finalAttrs.version}";
    license = licenses.asl20;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ jossephus ];
    mainProgram = "fx";
    platforms = platforms.unix;
  };
})
