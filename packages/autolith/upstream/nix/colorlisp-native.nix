# The tree-sitter library that ColorLisp loads to highlight source code.
{
  stdenv,
  sbcl,
  src,
  version,
}:

let
  inherit (stdenv.hostPlatform.extensions) sharedLibrary;
  sharedLibraryFlag = if stdenv.hostPlatform.isDarwin then "-dynamiclib" else "-shared";
in
stdenv.mkDerivation {
  pname = "colorlisp-tree-sitter";
  inherit version src;
  # Any SBCL can run the build script, so the cached nixpkgs one is used.
  nativeBuildInputs = [ sbcl ];
  strictDeps = true;
  dontConfigure = true;
  buildPhase = ''
    runHook preBuild
    sbcl --noinform --disable-debugger --script script/build-native.lisp \
      shared "$PWD/libcolorlisp-tree-sitter${sharedLibrary}" \
      "$CC" "$AR" "${sharedLibraryFlag}"
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    install -Dm755 libcolorlisp-tree-sitter${sharedLibrary} \
      "$out/lib/libcolorlisp-tree-sitter${sharedLibrary}"
    runHook postInstall
  '';
}
