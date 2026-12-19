{
  lib,
  stdenv,
  python3,
  fetchurl,
  formatelf,
}:

let
  version = "0.1.49";

  wheelPlatforms = {
    x86_64-linux = "manylinux_2_28_x86_64";
    aarch64-linux = "manylinux_2_28_aarch64";
    aarch64-darwin = "macosx_11_0_arm64";
  };

  hashes = {
    x86_64-linux = "sha256-X2j0YX1pcrWIpuBoTkEJG7XRV9UXDvhTXePm6IhGXqI=";
    aarch64-linux = "sha256-9fbMorzCGF3u7q1FqKevEd/6k/hF9R0gTcpduj14Ar4=";
    aarch64-darwin = "sha256-Mfhp8L+t//ZSXJohu4pXKTIRlZJUdbr+J+RH+fSckxY=";
  };
in
python3.pkgs.buildPythonPackage rec {
  pname = "mistralai-vibe-harness";
  inherit version;
  format = "wheel";

  src = fetchurl {
    url = "https://files.pythonhosted.org/packages/cp312/m/mistralai_vibe_harness/mistralai_vibe_harness-${version}-cp312-abi3-${
      wheelPlatforms.${stdenv.hostPlatform.system}
    }.whl";
    hash = hashes.${stdenv.hostPlatform.system};
  };

  nativeBuildInputs = lib.optionals stdenv.hostPlatform.isLinux [ formatelf ];
  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ stdenv.cc.cc.lib ];

  dependencies = with python3.pkgs; [
    httpx
    httpx2
    jsonpatch
    mcp
    mistralai
    pydantic
    pyyaml
    structlog
    tenacity
  ];

  pythonImportsCheck = [ "mistralai.vibe.harness" ];

  meta = with lib; {
    description = "Mistral Vibe Harness runtime & bindings";
    homepage = "https://github.com/mistralai/mistral-vibe";
    license = licenses.asl20;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };
}
