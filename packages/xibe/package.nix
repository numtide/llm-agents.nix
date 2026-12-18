{
  lib,
  flake,
  stdenv,
  fetchFromGitHub,
  cmake,
  ninja,
  pkg-config,
  openssl,
  nghttp2,
  nlohmann_json,
  simdjson,
  versionCheckHook,
  versionCheckHomeHook,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "xibe";
  version = "0.9.81";

  src = fetchFromGitHub {
    owner = "xibe-ai";
    repo = "xibe";
    tag = "v${finalAttrs.version}";
    hash = "sha256-hVl6Jqc2ZjWkxI237M2dEg0Tcla4s++PUNh8oWlXrRM=";
    fetchSubmodules = true;
  };

  nativeBuildInputs = [
    cmake
    ninja
    pkg-config
  ];

  buildInputs = [
    openssl
    nghttp2
    nlohmann_json
    simdjson
  ];

  cmakeFlags = [
    # Resolve FetchContent deps (nlohmann_json, simdjson) from buildInputs.
    (lib.cmakeFeature "FETCHCONTENT_TRY_FIND_PACKAGE_MODE" "ALWAYS")
    (lib.cmakeBool "XIBE_USE_MIMALLOC" false)
    # maya defaults to -march=native.
    (lib.cmakeBool "MAYA_NATIVE_TUNING" false)
  ];

  # No install() rules upstream.
  installPhase = ''
    runHook preInstall
    install -Dm755 xibe $out/bin/xibe
    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "AI Coding Agents";

  meta = {
    description = "Terminal AI pair programmer written in C++";
    homepage = "https://xibe.ai";
    changelog = "https://github.com/xibe-ai/xibe/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ smdex ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
    mainProgram = "xibe";
  };
})
