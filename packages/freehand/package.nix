{
  flake,
  fetchFromGitHub,
  lib,
  python3,
  versionCheckHook,
}:

let
  python = python3.pkgs;
  # Freehand requires Anthropic's 1.x API; nixpkgs currently ships 2.x.
  anthropic1 = python.buildPythonPackage {
    pname = "anthropic";
    version = "1.13.0";
    pyproject = true;

    src = fetchFromGitHub {
      owner = "anthropics";
      repo = "anthropic-sdk-python";
      tag = "v1.13.0";
      hash = "sha256-slAzRfL6v31R59mCo3ta4Gixws0aIyykE0LJgQ96vws=";
    };

    build-system = with python; [
      hatch-fancy-pypi-readme
      hatchling
    ];
    # Upstream pins hatchling==1.26.3; nixpkgs' newer version is compatible.
    pypaBuildFlags = [ "--skip-dependency-check" ];
    dependencies = with python; [
      anyio
      docstring-parser
      httpx2
      jiter
      pydantic
      sniffio
      typing-extensions
    ];

    doCheck = false;
    pythonImportsCheck = [ "anthropic" ];
  };
in
python3.pkgs.buildPythonApplication (finalAttrs: {
  pname = "freehand";
  version = "0.1.5";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "microsoft";
    repo = "FreeHand";
    tag = "v${finalAttrs.version}";
    hash = "sha256-dmyw5A4gMvWS39Z15o/U+H92z6XePCk11onMnrd+0hg=";
  };

  build-system = [ python3.pkgs.setuptools ];
  dependencies = with python3.pkgs; [
    anthropic1
    prompt-toolkit
    rich
  ];

  pythonImportsCheck = [ "freehand.cli" ];

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];
  versionCheckProgramArg = [ "--version" ];

  passthru.category = "AI Coding Agents";

  meta = with lib; {
    description = "Agent harness that gives the model a shell and control over its own context";
    homepage = "https://github.com/microsoft/FreeHand";
    changelog = "https://github.com/microsoft/FreeHand/releases/tag/v${finalAttrs.version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ jh0nz ];
    mainProgram = "freehand";
    platforms = platforms.linux ++ platforms.darwin;
  };
})
