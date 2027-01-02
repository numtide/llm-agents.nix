{
  lib,
  flake,
  python3,
  fetchFromGitHub,
  fetchPypi,
  rustPlatform,
}:
let
  # fastmcp-slim 3.4.7 is marked broken against mcp >= 2, so pin mcp 1.x, which
  # nixpkgs ships as `mcp_1`, in the dependencies that propagate it. Not with
  # overrideScope: that evaluates every Python package again. Drop this once
  # fastmcp 4.x lands (NixOS/nixpkgs#563493). Pins that predate `mcp_1` still
  # carry mcp 1.x as `mcp`.
  python3Packages =
    python3.pkgs
    // lib.optionalAttrs (python3.pkgs ? mcp_1) rec {
      mcp = python3.pkgs.mcp_1;
      fastmcp = python3.pkgs.fastmcp.override {
        fastmcp-slim = python3.pkgs.fastmcp-slim.override { inherit mcp; };
      };
      litellm = python3.pkgs.litellm.override { inherit mcp; };
      claude-agent-sdk = python3.pkgs.claude-agent-sdk.override { inherit mcp; };
    };

  # Upstream caps SQLAlchemy below 2.1, which makes psycopg 3 the default
  # driver for postgresql:// URLs; hindsight only ships psycopg2. Of the
  # dependencies only alembic propagates it, so pin it only there: a scope
  # would rebuild scikit-learn, geopandas and more for their tests.
  sqlalchemy =
    if lib.versionAtLeast python3Packages.sqlalchemy.version "2.1" then
      python3Packages.sqlalchemy.overridePythonAttrs (old: rec {
        version = "2.0.54";
        src = old.src.override {
          tag = "rel_${lib.replaceStrings [ "." ] [ "_" ] version}";
          hash = "sha256-sAVr3h7c+S30p4SVTmz/cWCKqMlDG+H33vPHIMMlEns=";
        };
        # As nixpkgs did for 2.0.
        disabledTestPaths = (old.disabledTestPaths or [ ]) ++ [ "test/ext/mypy" ];
      })
    else
      python3Packages.sqlalchemy;
  alembic = python3Packages.alembic.override { inherit sqlalchemy; };

  toktok-rs = python3Packages.buildPythonPackage rec {
    pname = "toktok-rs";
    version = "0.5.0";
    pyproject = true;

    src = fetchPypi {
      pname = "toktok_rs";
      inherit version;
      hash = "sha256-lvevhksTKdZBsMrqTfAPSWRLOBGAdwvDxcIYxDzTZCw=";
    };

    cargoDeps = rustPlatform.fetchCargoVendor {
      inherit pname version src;
      hash = "sha256-wvOk93en7b456k9OIFxu/1XAwh2QT68xtRRYwk2jjwQ=";
    };

    nativeBuildInputs = with rustPlatform; [
      cargoSetupHook
      maturinBuildHook
    ];

    pythonImportsCheck = [ "toktok" ];

    meta = with lib; {
      description = "Fast, exact BPE tokenizer for OpenAI encodings — Rust core, tiktoken-identical ids";
      homepage = "https://github.com/vectorize-io/toktok";
      license = licenses.mit;
      maintainers = with flake.lib.maintainers; [ wanderer ];
    };
  };

  text2date = python3Packages.buildPythonPackage rec {
    pname = "text2date";
    version = "0.1.3";
    pyproject = true;

    # The model weights are only in the sdist, not in the git repository.
    src = fetchPypi {
      inherit pname version;
      hash = "sha256-e9kEq7kimXuJcqJv+eJ7d2uO7z2teBuQ1lJjkrDiWrs=";
    };

    build-system = [ python3Packages.hatchling ];

    dependencies = with python3Packages; [
      numpy
      threadpoolctl
      tzdata
    ];

    pythonImportsCheck = [ "text2date" ];

    meta = with lib; {
      description = "Finds the date ranges in a question with a small numpy model";
      homepage = "https://github.com/hindsightai/text2date";
      license = licenses.mit;
      maintainers = with flake.lib.maintainers; [ wanderer ];
    };
  };

  github-copilot-sdk = python3Packages.buildPythonPackage rec {
    pname = "github-copilot-sdk";
    version = "1.0.13";

    format = "wheel";

    # PyPI has no sdist, and the version is only injected at publish time.
    src = fetchPypi {
      pname = "github_copilot_sdk";
      inherit version format;
      dist = "py3";
      python = "py3";
      hash = "sha256-lB3VtVzzK6Vcc8ZRBSpKUrJZtHDGi/amrD0kDCNUAsk=";
    };

    dependencies = with python3Packages; [
      python-dateutil
      pydantic
      httpx
    ];

    pythonImportsCheck = [ "copilot" ];

    meta = with lib; {
      description = "Python SDK for GitHub Copilot CLI";
      homepage = "https://github.com/github/copilot-sdk";
      license = licenses.mit;
      maintainers = with flake.lib.maintainers; [ wanderer ];
    };
  };
in
python3Packages.buildPythonApplication rec {
  pname = "hindsight-api-slim";
  version = "1.4.1";

  src = fetchFromGitHub {
    owner = "vectorize-io";
    repo = "hindsight";
    tag = "v${version}";
    hash = "sha256-lvCMoLXQ+lt+wmP3lZHZU1+kALLc4O2fcVBGXR5KyFw=";
  };

  sourceRoot = "${src.name}/hindsight-api-slim";
  pyproject = true;

  build-system = [ python3Packages.hatchling ];

  dependencies =
    with python3Packages;
    [
      asyncpg
      python-dotenv
      openai
      pydantic
      rich
      fastapi
      uvicorn
      wsproto
      sqlalchemy
      alembic
      pgvector
      greenlet
      psycopg2
      toktok-rs
      httpx
      pyjwt
      fastmcp
      python-dateutil
      opentelemetry-api
      opentelemetry-sdk
      opentelemetry-instrumentation-fastapi
      opentelemetry-exporter-prometheus
      opentelemetry-exporter-otlp-proto-http
      opentelemetry-semantic-conventions
      dateparser
      regex
      google-genai
      google-auth
      azure-identity
      anthropic
      typer
      cohere
      litellm
      markitdown
      obstore
      uvloop
      pyasn1
      urllib3
      protobuf
      pillow
      cryptography
      filelock
      authlib
      orjson
      python-multipart
      aiohttp
      pygments
      boto3
      json-repair
      claude-agent-sdk
      github-copilot-sdk
      croniter
      numpy
      text2date
    ]
    ++ fastapi.optional-dependencies.standard
    ++ lib.concatMap (extra: markitdown.optional-dependencies.${extra}) [
      "pdf"
      "docx"
      "pptx"
      "xlsx"
      "xls"
    ];

  # The default embeddings and reranker providers run locally and need these.
  # Left out of the default build to keep torch out of the closure; without
  # them set HINDSIGHT_API_{EMBEDDINGS,RERANKER}_PROVIDER to a remote provider.
  # flashrank, an alternative reranker, is not in nixpkgs.
  optional-dependencies.local-ml = with python3Packages; [
    sentence-transformers
    transformers
    tokenizers
    torch
    einops
    safetensors
  ];

  # nixpkgs lags slightly behind these floors.
  pythonRelaxDeps = [
    "asyncpg"
    "boto3"
    "greenlet"
    "json-repair"
    # Capped on macOS only because newer releases ship no wheels there.
    "litellm"
    "opentelemetry-api"
    "opentelemetry-exporter-otlp-proto-http"
    "opentelemetry-exporter-prometheus"
    "opentelemetry-instrumentation-fastapi"
    "opentelemetry-sdk"
    "opentelemetry-semantic-conventions"
    "regex"
  ];

  postPatch = ''
    substituteInPlace pyproject.toml \
      --replace-fail 'psycopg2-binary' 'psycopg2'
  '';

  # The tests need a PostgreSQL container.
  doCheck = false;

  pythonImportsCheck = [ "hindsight_api.main" ];

  passthru.category = "AI Assistants";

  meta = with lib; {
    description = "Agent memory server that learns from past interactions";
    homepage = "https://github.com/vectorize-io/hindsight";
    changelog = "https://github.com/vectorize-io/hindsight/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ wanderer ];
    mainProgram = "hindsight-api";
  };
}
