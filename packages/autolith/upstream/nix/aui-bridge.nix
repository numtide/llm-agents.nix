# Build the native bridge independently of the AUI executable.
{
  lib,
  stdenv,
  gnumake,
  pkg-config,
  fltk_1_4,
  fontconfig,
  pango,
  src,
  version,
}:

let
  inherit (stdenv.hostPlatform) isLinux;
  inherit (stdenv.hostPlatform.extensions) sharedLibrary;
  # Lightfast uses FLTK widgets and image loading, not OpenGL.
  fltk = fltk_1_4.override {
    withGL = false;
    withDocs = false;
    withExamples = false;
  };
in
stdenv.mkDerivation {
  pname = "lightfast-bridge";
  inherit src version;
  strictDeps = true;
  dontConfigure = true;
  nativeBuildInputs = [
    gnumake
    pkg-config
  ];
  buildInputs = [
    fltk
  ]
  ++ lib.optionals isLinux [
    fontconfig
    pango
  ];
  makeFlags = [
    "CXX=${stdenv.cc.targetPrefix}c++"
    "FLTK_CONFIG=${fltk}/bin/fltk-config"
  ];
  buildFlags = [ "native" ];
  installPhase = ''
    runHook preInstall
    install -Dm755 build/liblightfast${sharedLibrary} "$out/lib/liblightfast${sharedLibrary}"
    install -Dm644 LICENSE.lisp "$out/share/licenses/lightfast/LICENSE.lisp"
    runHook postInstall
  '';
  passthru = { inherit fltk; };
}
