{
  lib,
  fetchFromGitHub,
  rustPlatform,
  pkg-config,
  oniguruma,
  onnxruntime,
  sqlite,
  zstd,
  installAgentSkills,
  versionCheckHook,
  versionCheckHomeHook,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "claude-history";
  version = "0.1.83";

  src = fetchFromGitHub {
    owner = "raine";
    repo = "claude-history";
    tag = "v${finalAttrs.version}";
    hash = "sha256-BQ4GikE33kwlvK9V8BZFUmUZQXtORaqXbmzfrnCJDl4=";
  };

  cargoHash = "sha256-9Naaggp9MS9EqMXlgwrWPb9s7Tum37D45s6tCM6nGyg=";

  nativeBuildInputs = [
    installAgentSkills
    pkg-config
  ];

  buildInputs = [
    oniguruma
    onnxruntime
    sqlite
    zstd
  ];

  env = {
    ORT_LIB_PATH = "${lib.getLib onnxruntime}/lib";
    ORT_PREFER_DYNAMIC_LINK = "1";
  };

  # Some tests require filesystem access outside the sandbox
  doCheck = false;

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "Claude Code Ecosystem";

  meta = {
    description = "Fuzzy-search Claude Code conversation history from the terminal";
    homepage = "https://github.com/raine/claude-history";
    changelog = "https://github.com/raine/claude-history/blob/v${finalAttrs.version}/CHANGELOG.md";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with lib.maintainers; [ sei40kr ];
    mainProgram = "claude-history";
    platforms = lib.platforms.unix;
  };
})
