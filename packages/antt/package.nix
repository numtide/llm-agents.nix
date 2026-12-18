{
  lib,
  fetchFromGitHub,
  rustPlatform,
  installAgentSkills,
  versionCheckHook,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "antt";
  version = "0-unstable-2026-12-17";

  # `rattle` builds from this source too, so it has the folders that only `rattle` needs.
  src = fetchFromGitHub {
    owner = "anthropics";
    repo = "rattle";
    rev = "3237c1496bb7566637d2bacf51c67d8c984d4e56";
    # This leaves out `antt/mathlib`, which is 380 MB.
    sparseCheckout = [
      "antt/crates"
      "antt/kernels"
      "antt/lib"
      "antt/port"
      "antt/third_party"
      "antt/tools"
      "rattle"
      "skills"
      "x86-model"
    ];
    hash = "sha256-bTXcR3Kl8yRD9LJwhRZTm2oCBzu0EXDCjn6Xkzlu5Vs=";
  };

  sourceRoot = "${finalAttrs.src.name}/antt";

  cargoHash = "sha256-rX0ecr89gEW//Z46Fq0+i+Eu8AaPQnJaEsVklfUI9A8=";

  # Upstream pins a nightly toolchain.
  env.RUSTC_BOOTSTRAP = 1;

  cargoBuildFlags = [
    "--package"
    "antt"
  ];
  cargoTestFlags = finalAttrs.cargoBuildFlags;

  nativeBuildInputs = [ installAgentSkills ];
  dontInstallAgentSkills = true;

  postInstall = ''
    mkdir -p $out/share/antt
    cp -rL lib port $out/share/antt/
    installSkill ../skills/antt
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  # Upstream has no releases, and its crates have no version.
  preVersionCheck = ''
    version=0.0.0
  '';

  passthru.category = "Utilities";

  meta = {
    description = "Proof assistant for dependent type theory, with a language server";
    homepage = "https://github.com/anthropics/rattle/tree/main/antt";
    changelog = "https://github.com/anthropics/rattle/commits/main";
    license = lib.licenses.asl20;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with lib.maintainers; [ kiara ];
    mainProgram = "antt";
    platforms = lib.platforms.linux;
  };
})
