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
  version = "0.0.21";

  src = fetchFromGitHub {
    owner = "vercel-labs";
    repo = "fx";
    tag = "v${finalAttrs.version}";
    hash = "sha256-taTdhXTUJkCG9xg3UE/yMI6e020S8SDTrzRYekzq/VE=";
  };

  nativeBuildInputs = [ zig_0_17.hook ];

  zigBuildFlags = [ "-Doptimize=ReleaseSafe" ];

  # The install step compiles again with different build options, and the
  # farm kills builds that print nothing for 20 minutes.
  dontBuild = true;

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
