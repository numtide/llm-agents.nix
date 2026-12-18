{
  lib,
  python3,
  fetchPypi,
}:

python3.pkgs.buildPythonPackage rec {
  pname = "mistralai-otel-observability";
  version = "0.5.2";
  pyproject = true;

  src = fetchPypi {
    pname = "mistralai_otel_observability";
    inherit version;
    hash = "sha256-jzwiNh4xWUVS/RR1O7jc+DYXs5+rHcPzkSuPUIDh1tk=";
  };

  build-system = with python3.pkgs; [
    hatchling
    uv-dynamic-versioning
  ];

  dependencies = with python3.pkgs; [
    opentelemetry-api
    opentelemetry-sdk
    opentelemetry-exporter-otlp-proto-http
  ];

  # 0.5.2 requires opentelemetry-api >=1.45.1; nixpkgs ships 1.43.0.
  pythonRelaxDeps = [ "opentelemetry-api" ];

  pythonImportsCheck = [ "mistralai.observability.otel" ];

  meta = with lib; {
    description = "OTLP-first Mistral AI observability SDK";
    homepage = "https://github.com/mistralai/client-python";
    changelog = "https://github.com/mistralai/client-python/releases";
    license = licenses.asl20;
    sourceProvenance = with sourceTypes; [ fromSource ];
    platforms = platforms.all;
  };
}
