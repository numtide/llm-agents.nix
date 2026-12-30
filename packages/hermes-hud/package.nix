{
  lib,
  flake,
  python3,
  fetchFromGitHub,
  git,
  procps,
  tzdata,
}:

python3.pkgs.buildPythonApplication rec {
  pname = "hermes-hud";
  version = "0.6.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "joeynyc";
    repo = "hermes-hud";
    tag = "v${version}";
    hash = "sha256-YMHMwESgj1zouneuUldN6KsEFtAOEFRwiLY5bU42kzQ=";
  };

  build-system = with python3.pkgs; [
    setuptools
  ];

  dependencies = with python3.pkgs; [
    pyyaml
    textual
    # upstream "neofetch" extra: needed for --neofetch/--br/--fsociety modes
    pyfiglet
  ];

  pythonImportsCheck = [ "hermes_hud" ];

  nativeCheckInputs = [
    python3.pkgs.pytestCheckHook
    # tests create git repos to exercise the projects collector
    git
    # the health collector runs ps to look up a pid
    procps
    # tests set TZ to a named zone
    tzdata
  ];

  passthru.category = "AI Assistants";

  meta = with lib; {
    description = "TUI consciousness monitor for Hermes Agent";
    homepage = "https://github.com/joeynyc/hermes-hud";
    changelog = "https://github.com/joeynyc/hermes-hud/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ smdex ];
    platforms = platforms.unix;
    mainProgram = "hermes-hud";
  };
}
