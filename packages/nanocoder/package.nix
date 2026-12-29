{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
  fetchPnpmDeps,
  pnpm_11,
  pnpmConfigHook,
  versionCheckHook,
}:

buildNpmPackage rec {
  pname = "nanocoder";
  version = "1.33.0";

  src = fetchFromGitHub {
    owner = "Nano-Collective";
    repo = "nanocoder";
    tag = "v${version}";
    hash = "sha256-dn2Mfm6sIPYL1EXpYPckI0dP3iwL94V/rcVJQakrqlU=";
  };

  npmDeps = null;
  pnpmDeps = fetchPnpmDeps {
    inherit pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 4;
    hash = "sha256-RxFpPH2C2UtH/eSPWwOX13xaJ1hk2SKo1QfP7wD2v1Q=";
  };

  nativeBuildInputs = [ pnpm_11 ];
  npmConfigHook = pnpmConfigHook;

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  dontNpmPrune = true; # hangs forever on both Linux/darwin

  # pnpm links the plugins/* workspace packages into node_modules, but
  # npm pack does not ship plugins/, leaving dangling symlinks in $out.
  preFixup = ''
    find $out/lib/node_modules/@nanocollective/nanocoder/node_modules -xtype l -delete
  '';

  passthru.category = "AI Coding Agents";

  meta = with lib; {
    description = "A beautiful local-first coding agent running in your terminal - built by the community for the community ⚒";
    homepage = "https://github.com/Nano-Collective/nanocoder";
    changelog = "https://github.com/Nano-Collective/nanocoder/releases";
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    license = licenses.mit;
    platforms = platforms.all;
    mainProgram = "nanocoder";
  };
}
