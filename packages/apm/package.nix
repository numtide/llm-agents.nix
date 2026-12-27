{
  lib,
  python3,
  fetchFromGitHub,
  fetchPypi,
  installAgentSkills,
  versionCheckHook,
  versionCheckHomeHook,
}:

let
  # apm requires the security fixes of filelock 4.3 and relies on it refusing
  # symlinked lock paths. Its sdist needs build plugins nixpkgs lacks, so use
  # the pure-Python wheel.
  filelock' =
    if lib.versionAtLeast python3.pkgs.filelock.version "4.3.3" then
      python3.pkgs.filelock
    else
      python3.pkgs.buildPythonPackage rec {
        pname = "filelock";
        version = "4.3.3";
        format = "wheel";

        src = fetchPypi {
          inherit pname version format;
          dist = "py3";
          python = "py3";
          hash = "sha256-oDwdrFT/4kvQ6EeLN6oZ2PiRhqnMyQ4qysiK2Anes7M=";
        };

        pythonImportsCheck = [ "filelock" ];

        meta = {
          inherit (python3.pkgs.filelock.meta) description homepage license;
          sourceProvenance = with lib.sourceTypes; [ fromSource ];
        };
      };
in
python3.pkgs.buildPythonApplication (finalAttrs: {
  pname = "apm-cli";
  version = "1.0.2";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "microsoft";
    repo = "apm";
    tag = "v${finalAttrs.version}";
    hash = "sha256-/cwPrKoR5gkVZo/372ZNLcvO//X5hg4s5Zyz2mZ4FBM=";
  };

  build-system = with python3.pkgs; [
    setuptools
  ];

  dependencies = with python3.pkgs; [
    click
    colorama
    filelock'
    gitpython
    python-frontmatter
    pyyaml
    requests
    rich
    rich-click
    ruamel-yaml
    toml
    tomlkit
    # truststore has no runtime dependencies; nixpkgs lists its test
    # dependencies (aiohttp, httpx, pyopenssl, trustme) as such.
    (truststore.overridePythonAttrs { dependencies = [ ]; })
    watchdog
    websockets
  ];

  # websockets<17 pin; the sync client apm uses is unchanged in 17.
  # truststore>=0.10.5; nixpkgs has 0.10.4.
  # tomlkit>=0.15.3; nixpkgs has 0.15.2.
  pythonRelaxDeps = [
    "tomlkit"
    "truststore"
    "websockets"
  ];

  # apm never imports these: the optional `llm` runtime is an executable it
  # looks up on PATH, like copilot or codex.
  pythonRemoveDeps = [
    "llm"
    "llm-github-models"
  ];

  pythonImportsCheck = [ "apm_cli" ];

  nativeBuildInputs = [ installAgentSkills ];

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];
  versionCheckProgramArg = [ "--version" ];

  # The usage guide is hidden under .apm; exclude templates and test fixtures.
  dontInstallAgentSkills = true;
  postInstall = ''
    installSkill packages/apm-guide/.apm/skills/apm-usage apm
  '';

  postInstallCheck = ''
    test -f "$out/share/skills/apm/apm-usage/SKILL.md"
    test -f "$out/share/skills/apm/apm-usage/commands.md"
  '';

  passthru.category = "Utilities";

  meta = with lib; {
    description = "Agent Package Manager — dependency manager for AI agents";
    homepage = "https://github.com/microsoft/apm";
    changelog = "https://github.com/microsoft/apm/releases/tag/v${finalAttrs.version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    platforms = platforms.all;
    mainProgram = "apm";
  };
})
