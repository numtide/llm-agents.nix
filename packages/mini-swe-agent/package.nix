{
  lib,
  python3,
  fetchFromGitHub,
  versionCheckHook,
  versionCheckHomeHook,
  gitMinimal,
}:

python3.pkgs.buildPythonApplication rec {
  pname = "mini-swe-agent";
  version = "3.1.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "SWE-agent";
    repo = "mini-swe-agent";
    tag = "v${version}";
    hash = "sha256-FXj7dxmdIkdyJOadB0Z7veZpjx6HPzVJiJ/iSxv4x2E=";
  };

  build-system = with python3.pkgs; [ setuptools ];

  dependencies = with python3.pkgs; [
    datasets
    jinja2
    litellm
    openai
    platformdirs
    prompt-toolkit
    pydantic
    python-dotenv
    pyyaml
    requests
    rich
    tenacity
    textual
    typer
  ];

  nativeCheckInputs = [
    gitMinimal
  ]
  ++ (with python3.pkgs; [
    pytest-asyncio
    pytest-xdist
    pytestCheckHook
  ]);

  # The import creates the global configuration directory. The CLI tests start
  # the installed commands.
  preCheck = ''
    export HOME=$(mktemp -d)
    export PATH=$out/bin:$PATH
    # Do not try to download the model prices.
    export LITELLM_LOCAL_MODEL_COST_MAP=True
  '';

  enabledTestPaths = [ "tests" ];

  disabledTestPaths = [
    # Replaces `PYTHONPATH`, which removes the Nix dependencies.
    "tests/run/test_swesmith.py"
    # Import optional dependencies: `contree-sdk`, `portkey-ai` and `swe-rex`.
    "tests/config/test_init.py"
    "tests/environments/extra/test_contree.py"
    "tests/environments/extra/test_swerex_docker.py"
    "tests/environments/extra/test_swerex_modal.py"
    "tests/models/test_context_window.py"
    "tests/models/test_portkey_model.py"
    "tests/models/test_portkey_response_model.py"
  ];

  disabledTests = [
    # Needs `portkey-ai`.
    "test_portkey"
    # Downloads a dataset.
    "test_redo_existing_false_skips_existing"
  ];

  pythonImportsCheck = [ "minisweagent" ];

  # There is no `--version` option. Each start prints the version.
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];
  versionCheckProgramArg = "--help";

  passthru.category = "AI Coding Agents";

  meta = with lib; {
    description = "Minimal AI software engineering agent that uses only bash";
    homepage = "https://mini-swe-agent.com";
    changelog = "https://github.com/SWE-agent/mini-swe-agent/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with maintainers; [ kiara ];
    mainProgram = "mini";
    platforms = platforms.unix;
  };
}
