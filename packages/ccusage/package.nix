{
  mkUpdater,
  lib,
  fetchFromGitHub,
  fetchurl,
  rust_1_100,
  pkg-config,
  stdenv,
  aws-lc,
  zstd,
  versionCheckHook,
  versionCheckHomeHook,
}:

let
  # build.rs embeds a LiteLLM pricing snapshot. Without a local file it
  # downloads model_prices_and_context_window.json at build time, which the
  # sandbox forbids, so pass a pinned copy via CCUSAGE_PRICING_JSON_PATH.
  # build.rs resolves that URL from nodes.litellm.locked in the tagged tree's
  # flake.lock, so the pin must match it exactly or we embed different prices
  # than upstream ships. update.py re-reads it from the tag on every bump.
  litellmRev = "8474787998fce29acd336d870283ad9fc8911aef";
  litellm-pricing = fetchurl {
    url = "https://raw.githubusercontent.com/BerriAI/litellm/${litellmRev}/model_prices_and_context_window.json";
    hash = "sha256-TQ3vfjzDTaZuNe75TPOFgq28uh06QwceUofH4jKw32s=";
  };

  # Upstream pins Rust 1.100 and uses str::trim_suffix, which is unstable in
  # the 1.99 that nixpkgs builds with by default.
  inherit (rust_1_100.packages.stable) rustPlatform;
in
rustPlatform.buildRustPackage rec {
  pname = "ccusage";
  version = "20.1.3";

  src = fetchFromGitHub {
    owner = "ccusage";
    repo = "ccusage";
    tag = "v${version}";
    hash = "sha256-pa/8XWlrH9avauDNmafJ74Zd50P38ML1kX9gophVvN0=";
  };

  sourceRoot = "${src.name}/rust";

  cargoHash = "sha256-BDud5hFAyU2ifcksBy/EfD34OaN24Egnl8t10vN3UEo=";

  cargoBuildFlags = [
    "-p"
    "ccusage"
    "--bin"
    "ccusage"
  ];

  # Workspace tests need fixture crates and insta snapshots that the tagged
  # tarball builds cannot satisfy; upstream's own derivation skips them too.
  doCheck = false;

  nativeBuildInputs = [ pkg-config ];

  buildInputs = [
    aws-lc
    zstd
  ];

  env = {
    # nixpkgs' Darwin cc-wrapper injects -liconv even though ccusage references no
    # iconv symbols, leaving an unused store dependency (upstream ccusage#1251).
    # dead_strip_dylibs drops load commands whose symbols are never referenced.
    RUSTFLAGS = lib.optionalString stdenv.hostPlatform.isDarwin "-C link-arg=-Wl,-dead_strip_dylibs";

    CCUSAGE_PRICING_JSON_PATH = litellm-pricing;

    # build.rs falls back to the tagged tree's own version, but the tag is
    # authoritative for what we claim to ship.
    CCUSAGE_VERSION = version;

    AWS_LC_SYS_USE_SYSTEM = "1";
    ZSTD_SYS_USE_PKG_CONFIG = "1";
  };

  doInstallCheck = true;

  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "Usage Analytics";

  passthru.updater = mkUpdater { kind = "script"; };

  meta = with lib; {
    description = "Analyze coding agent CLI token usage and costs from local data";
    homepage = "https://ccusage.com/";
    changelog = "https://github.com/ccusage/ccusage/releases/tag/v${version}";
    license = licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with maintainers; [ ryoppippi ];
    mainProgram = "ccusage";
    platforms = platforms.unix;
  };
}
