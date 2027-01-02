{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  bash,
  pi,
  python3,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "oppi";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "huggingface";
    repo = "oppi";
    tag = "v${finalAttrs.version}";
    hash = "sha256-XejVxoaMvkhS0Xe4SvERu9VHBCZACtwqqbsqequym4w=";
  };

  nativeBuildInputs = [ makeWrapper ];

  dontBuild = true;

  # The launcher finds the extension through its own path.
  installPhase = ''
    runHook preInstall

    install -Dm755 bin/oppi $out/share/oppi/bin/oppi
    install -Dm644 extension/oppi.ts $out/share/oppi/extension/oppi.ts
    makeWrapper $out/share/oppi/bin/oppi $out/bin/oppi \
      --set-default OPPI_PI ${lib.getExe pi} \
      --suffix PATH : ${lib.makeBinPath [ bash ]}

    runHook postInstall
  '';

  # `oppi --version` prints the version of Pi. Thus, run one tool call against
  # the scripted model server from upstream to make sure that Pi loads the
  # extension. The `cmd` argument is an alias that only `oppi` accepts.
  doInstallCheck = true;
  nativeInstallCheckInputs = [ python3 ];
  __darwinAllowLocalNetworking = true;
  installCheckPhase = ''
    runHook preInstallCheck

    export HOME=$(mktemp -d)
    export PI_CODING_AGENT_DIR=$HOME/agent
    mkdir -p $PI_CODING_AGENT_DIR
    cat > $PI_CODING_AGENT_DIR/models.json <<'EOF'
    {"providers": {"mock": {
      "baseUrl": "http://127.0.0.1:18765/v1", "apiKey": "mock", "api": "openai-completions",
      "models": [{"id": "mock"}]
    }}}
    EOF
    echo '[{"tool_calls": [{"name": "bash", "arguments": {"cmd": "echo $((40 + 2)); exit 3"}}]}, {"content": "done"}]' \
      > $HOME/script.json
    python3 tests/mock_llm.py 18765 $HOME/script.json $HOME/requests &
    server=$!
    for _ in $(seq 50); do
      (: < /dev/tcp/127.0.0.1/18765) 2> /dev/null && break
      sleep 0.2
    done
    OPPI_OUTPUT_DIR=$HOME/output timeout 60 \
      $out/bin/oppi --print --provider mock --model mock "test" < /dev/null
    kill $server
    grep -F 'You are oppi' $HOME/requests/req-001.json > /dev/null
    grep -F '42\n[exit code 3]' $HOME/requests/req-001.json

    runHook postInstallCheck
  '';

  passthru.category = "AI Coding Agents";

  meta = with lib; {
    description = "Pi coding agent with tools and a system prompt rebuilt from benchmark findings";
    homepage = "https://github.com/huggingface/oppi";
    changelog = "https://github.com/huggingface/oppi/releases/tag/v${finalAttrs.version}";
    license = licenses.asl20;
    sourceProvenance = with sourceTypes; [ fromSource ];
    maintainers = with maintainers; [ kiara ];
    mainProgram = "oppi";
    platforms = pi.meta.platforms;
  };
})
