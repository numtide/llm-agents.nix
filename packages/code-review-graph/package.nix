{
  lib,
  python3,
  fetchFromGitHub,
}:

let
  # fastmcp-slim 3.4.7 is marked broken against mcp >= 2, so pin mcp 1.x, which
  # nixpkgs ships as `mcp_1`. Not with python3.override: that evaluates every
  # Python package again. Drop this once fastmcp 4.x lands
  # (NixOS/nixpkgs#563493). Pins that predate `mcp_1` still carry mcp 1.x as
  # `mcp`.
  python3Packages =
    python3.pkgs
    // lib.optionalAttrs (python3.pkgs ? mcp_1) rec {
      mcp = python3.pkgs.mcp_1;
      fastmcp = python3.pkgs.fastmcp.override {
        fastmcp-slim = python3.pkgs.fastmcp-slim.override { inherit mcp; };
      };
    };

  # fastmcp test suite hangs on x86_64-linux with current nixpkgs pin
  # (some async tests block past the 3h builder timeout). Skip checks
  # since we only need it as a runtime dependency.
  fastmcp = python3Packages.fastmcp.overridePythonAttrs { doCheck = false; };
in
python3Packages.buildPythonApplication rec {
  pname = "code-review-graph";
  version = "2.4.0.1";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "tirth8205";
    repo = "code-review-graph";
    tag = "v${version}";
    hash = "sha256-j4ZEQyydtcT9XTA1xvim3yT/2hXTcL5HQBoRCmh9tUM=";
  };

  build-system = with python3Packages; [
    hatchling
  ];

  # Upstream pins tree-sitter-language-pack <1 and watchdog <6, but nixpkgs
  # has advanced to 1.x and 6.x. The runtime deps check is overly strict.
  pypaBuildFlags = [ "--skip-dependency-check" ];

  dependencies = with python3Packages; [
    mcp
    fastmcp
    anyio
    pyyaml
    tree-sitter
    tree-sitter-language-pack
    networkx
    watchdog
  ];

  # The parser probe spawns `sys.executable`, which lacks the wrapper's
  # sys.path; use an interpreter that ships the language pack (#7216).
  postPatch = ''
    substituteInPlace code_review_graph/parser.py \
      --replace-fail '[sys.executable, *safe_path, "-c", _PARSER_PROBE_CODE, grammar]' \
        '["${
          python3.withPackages (ps: [ ps.tree-sitter-language-pack ])
        }/bin/python", *safe_path, "-c", _PARSER_PROBE_CODE, grammar]'
  '';

  # Relax version constraints — nixpkgs versions are newer but compatible.
  # mcp, fastmcp: upstream wants mcp >= 1.30.0 and fastmcp >= 3.4.10 for
  # unspecified bug fixes; nixpkgs ships 1.29.0 and 3.4.7.
  pythonRelaxDeps = [
    "mcp"
    "fastmcp"
    "tree-sitter"
    "tree-sitter-language-pack"
    "watchdog"
  ];

  pythonImportsCheck = [ "code_review_graph" ];

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME=$TMPDIR
    mkdir repo
    echo 'def f(): pass' > repo/a.py
    # The build environment's PYTHONPATH would hide a probe that cannot import.
    env -u PYTHONPATH $out/bin/code-review-graph build --repo repo 2>&1 | tee build.log
    if grep -F 'Skipping unavailable tree-sitter parser' build.log; then
      exit 1
    fi
    runHook postInstallCheck
  '';

  passthru.category = "Code Review";

  meta = with lib; {
    description = "Local knowledge graph for AI coding agents — builds persistent map of your codebase for token-efficient code reviews";
    homepage = "https://github.com/tirth8205/code-review-graph";
    changelog = "https://github.com/tirth8205/code-review-graph/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with maintainers; [ aldoborrero ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
    mainProgram = "code-review-graph";
  };
}
