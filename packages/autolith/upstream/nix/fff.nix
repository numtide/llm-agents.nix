# The C library of fff, which Autolith uses for file search.
{
  stdenv,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  zlib,
  libgit2,
  commit,
}:

let
  inherit (stdenv.hostPlatform.extensions) sharedLibrary;
in
rustPlatform.buildRustPackage {
  pname = "fff-c";
  version = "unstable-${builtins.substring 0 7 commit}";
  src = fetchFromGitHub {
    owner = "dmtrKovalenko";
    repo = "fff";
    rev = commit;
    hash = "sha256-CKWthCiJzsonqqwrEacooZx6p1PbfXzWKprrartPfcQ=";
  };
  cargoHash = "sha256-v9Bqp7kXtMPwTaoyiaMZA47AUjAN3EkCeSa94JWauyA=";
  cargoBuildFlags = [
    "-p"
    "fff-c"
  ];
  cargoTestFlags = [
    "-p"
    "fff-c"
  ];
  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    zlib
    libgit2
  ];
  installPhase = ''
    runHook preInstall
    install -Dm755 \
      "$(find target -type f -name 'libfff_c${sharedLibrary}' -print -quit)" \
      "$out/lib/libfff_c${sharedLibrary}"
    runHook postInstall
  '';
}
