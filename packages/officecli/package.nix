{
  lib,
  stdenv,
  flake,
  buildDotnetModule,
  dotnetCorePackages,
  fetchFromGitHub,
  installAgentSkills,
  versionCheckHook,
}:

buildDotnetModule rec {
  pname = "officecli";
  version = "1.0.165";

  src = fetchFromGitHub {
    owner = "iOfficeAI";
    repo = "OfficeCLI";
    tag = "v${version}";
    hash = "sha256-uxf0lpKxbEJcWQyBofeIK5CkvdAQsWX/hfNAzyJvS1U=";
  };

  # nixpkgs' source-built SDK fails to bootstrap on aarch64-linux.
  dotnet-sdk =
    if stdenv.hostPlatform.isLinux && stdenv.hostPlatform.isAarch64 then
      dotnetCorePackages.sdk_10_0-bin
    else
      dotnetCorePackages.sdk_10_0;
  selfContainedBuild = true;
  projectFile = "src/officecli/officecli.csproj";
  executables = [ "officecli" ];
  nugetDeps = ./deps.json;

  makeWrapperArgs = [
    "--set"
    "OFFICECLI_NO_AUTO_INSTALL"
    "1"
    "--set"
    "OFFICECLI_SKIP_UPDATE"
    "1"
  ];

  nativeBuildInputs = [ installAgentSkills ];
  dontInstallAgentSkills = true;

  postInstall = ''
    installSkill skills/officecli
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  postInstallCheck = ''
    test -f "$out/share/skills/officecli/officecli/SKILL.md"
  '';

  passthru.category = "Utilities";

  meta = with lib; {
    description = "CLI for creating and editing Office Open XML documents";
    homepage = "https://github.com/iOfficeAI/OfficeCLI";
    changelog = "https://github.com/iOfficeAI/OfficeCLI/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ smdex ];
    mainProgram = "officecli";
    platforms = platforms.unix;
  };
}
