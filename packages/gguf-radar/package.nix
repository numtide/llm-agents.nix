{
  lib,
  python3,
  fetchFromGitHub,
  versionCheckHook,
}:

python3.pkgs.buildPythonApplication rec {
  pname = "gguf-radar";
  version = "0.2.8";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "Root0ne";
    repo = "gguf-radar";
    tag = "v${version}";
    hash = "sha256-Do2qZQ5O5TXqB2pHB9S/UIrs6w1g+TLmpVjo+m3Rfm4=";
  };

  # Some tests limit the elapsed time so tightly that slower builders fail:
  # one scan with a limit of 2 s took up to 2.6 s in CI on aarch64-darwin.
  postPatch = ''
    substituteInPlace tests/test_syscall_stubs.py \
      --replace-fail 'time.perf_counter() - started < 2.0' 'time.perf_counter() - started < 10.0'
    substituteInPlace tests/test_template_dataflow.py tests/test_gguf_radar.py \
      --replace-fail 'time.perf_counter() - start < 5.0' 'time.perf_counter() - start < 25.0'
    substituteInPlace tests/test_template_dataflow.py \
      --replace-fail '_seconds(template) < 5.0' '_seconds(template) < 25.0' \
      --replace-fail "_seconds(\"^a'''\" * 250000) < 5.0" "_seconds(\"^a'''\" * 250000) < 25.0"
  '';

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
