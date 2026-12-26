# Full-access execution on Linux and macOS still needs process-group
# supervision. Linux also builds the sandbox helper for seccomp and network
# namespaces. macOS sandboxing uses the system Seatbelt backend instead.
{
  lib,
  stdenv,
  bashNonInteractive,
  src,
}:

stdenv.mkDerivation {
  pname = "cl-exec-sandbox-helper";
  version = "0.1.0";
  inherit src;
  nativeBuildInputs = [ bashNonInteractive ];
  strictDeps = true;
  dontConfigure = true;
  buildPhase = ''
    runHook preBuild
    bash scripts/build-helper
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 build/cl-exec-sandbox-process-group \
      "$out/libexec/cl-exec-sandbox-process-group"
    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      install -Dm755 build/cl-exec-sandbox-helper \
        "$out/libexec/cl-exec-sandbox-helper"
    ''}
    runHook postInstall
  '';
}
