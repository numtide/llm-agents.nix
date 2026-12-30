{
  lib,
  python3,
  fetchPypi,
}:

python3.pkgs.buildPythonPackage rec {
  pname = "agent-client-protocol";
  version = "1.1.0";
  pyproject = true;

  src = fetchPypi {
    pname = "agent_client_protocol";
    inherit version;
    hash = "sha256-HvaTKg2Vrta+1PyWgM5489VSeAt/5HBHIqF3oepEUEA=";
  };

  build-system = with python3.pkgs; [ pdm-backend ];

  dependencies = with python3.pkgs; [
    pydantic
    pydantic-core
  ];

  pythonImportsCheck = [ "acp" ];

  meta = with lib; {
    description = "Agent Client Protocol - A protocol for AI agent communication";
    homepage = "https://github.com/agentclientprotocol/agent-client-protocol";
    changelog = "https://github.com/agentclientprotocol/agent-client-protocol/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ fromSource ];
    platforms = platforms.all;
  };
}
