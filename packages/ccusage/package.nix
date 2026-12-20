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
  litellmRev = "92e8285a7e92fdfb300419b406d6c397b00ceebd";
  litellm-pricing = fetchurl {
    url = "https://raw.githubusercontent.com/BerriAI/litellm/${litellmRev}/model_prices_and_context_window.json";
    hash = "sha256-XFcnS4s4jmxelKIv0bYItSNjxfrr+RWmp8BfCc4FfVY=";
  };

  # Upstream pins Rust 1.100 and uses str::trim_suffix, which is unstable in
  # the 1.99 that nixpkgs builds with by default.
  inherit (rust_1_100.packages.stable) rustPlatform;
in
rustPlatform.buildRustPackage rec {
  pname = "ccusage";
  version = "20.1.4";

  src = fetchFromGitHub {
    owner = "ccusage";
    repo = "ccusage";
    tag = "v${version}";
    hash = "sha256-ym74+S5/H1+yH7422Btoath1QqzKEWrcjgy/k3vb9XE=";
  };

  sourceRoot = "${src.name}/rust";

  cargoHash = "sha256-V+cwAMkh0QBNXI9xMZ8xljW7mpxFdtw6ksEg2Fb7BtY=";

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
