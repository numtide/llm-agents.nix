{
  lib,
  python3,
  fetchFromGitHub,
  versionCheckHook,
}:

python3.pkgs.buildPythonApplication rec {
  pname = "gguf-radar";
  version = "0.2.0";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "Root0ne";
    repo = "gguf-radar";
    tag = "v${version}";
    hash = "sha256-VUHcEHvVxNORI8JTOl2DGnTb93aeUMDMht+hLYl5Jwk=";
  };

  build-system = with python3.pkgs; [
    setuptools
  ];

  dependencies = with python3.pkgs; [
    jinja2
    numpy
  ];

  pythonImportsCheck = [ "gguf_radar" ];

  nativeCheckInputs = [
    python3.pkgs.pytestCheckHook
    versionCheckHook
  ];

  passthru.category = "Utilities";

  meta = with lib; {
    description = "Scanner for hidden malware and poisoned chat templates in LLM model files";
    homepage = "https://github.com/Root0ne/gguf-radar";
    changelog = "https://github.com/Root0ne/gguf-radar/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with maintainers; [ kiara ];
    mainProgram = "gguf-radar";
    platforms = platforms.all;
  };
}
