{
  lib,
  stdenv,
  fetchFromGitHub,
  rustPlatform,
  cmake,
  pkg-config,
  perl,
  python3,
  aws-lc,
  openssl,
  dbus,
  zstd,
  versionCheckHook,
  versionCheckHomeHook,
  unpinCargoMsrvHook,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "maki";
  version = "0.8.0";

  src = fetchFromGitHub {
    owner = "tontinton";
    repo = "maki";
    tag = "v${finalAttrs.version}";
    hash = "sha256-pW+3MN25u4POYoRs+xn5ntluqVm4rMExpHZtnQ74qu8=";
  };

  cargoHash = "sha256-GOBb9GM3qN0TdIKrj4cMLL2v9Te+uL0gm1Osmbmq8c4=";

  # unpinCargoMsrvHook: upstream pins rust-version = "1.99", newer than the
  # rustc in nixpkgs.
  nativeBuildInputs = [
    unpinCargoMsrvHook
    cmake
    pkg-config
    perl
    python3
  ];

  buildInputs = [
    aws-lc
    openssl
    zstd
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [ dbus ];

  # cmake only installs wasmtime's C headers for tree-sitter.
  dontUseCmakeConfigure = true;

  env = {
    # isahc's native-tls-static would otherwise build OpenSSL from source.
    OPENSSL_NO_VENDOR = "1";
    AWS_LC_SYS_USE_SYSTEM = "1";
    # Upstream's fat LTO alone outlasts the CI build timeout.
    CARGO_PROFILE_RELEASE_LTO = "thin";
  };

  cargoBuildFlags = [
    "--package"
    "maki"
  ];

  doCheck = false;

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "AI Coding Agents";

  meta = {
    description = "Efficient AI coding agent extendable by neovim-like Lua plugins";
    homepage = "https://maki.sh";
    changelog = "https://github.com/tontinton/maki/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    maintainers = with lib.maintainers; [ colemickens ];
    mainProgram = "maki";
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    platforms = lib.platforms.unix;
  };
})
