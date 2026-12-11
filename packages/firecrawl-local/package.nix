{
  lib,
  stdenv,
  rustPlatform,
  fetchCrate,
  pkg-config,
  aws-lc,
  zstd,
  chromium,
  nodejs,
  xdg-utils,
  makeBinaryWrapper,
  versionCheckHook,
  versionCheckHomeHook,
  withChromium ? stdenv.hostPlatform.isLinux,
}:

rustPlatform.buildRustPackage (finalAttrs: {
  pname = "firecrawl-local";
  version = "0.1.1";

  src = fetchCrate {
    inherit (finalAttrs) pname version;
    hash = "sha256-XJFUTjVZjZ0FT3YD9ZZNtTqkLLlFwB3+H4ANkHZxVXQ=";
  };

  cargoHash = "sha256-aX5ratj+E3t2lG0iHTzjjlGl/FgA+4vFuHWabLPYXdI=";

  nativeBuildInputs = [
    pkg-config
    makeBinaryWrapper
  ];

  buildInputs = [
    aws-lc
    zstd
  ];

  env.ZSTD_SYS_USE_PKG_CONFIG = "1";

  doCheck = false;

  postInstall = ''
    wrapProgram $out/bin/firecrawl-local ${
      lib.escapeShellArgs (
        [
          "--suffix"
          "PATH"
          ":"
          (lib.makeBinPath ([ nodejs ] ++ lib.optional stdenv.hostPlatform.isLinux xdg-utils))
        ]
        ++ lib.optionals withChromium [
          "--set-default"
          "FIRECRAWL_CHROME_PATH"
          (lib.getExe chromium)
        ]
      )
    }
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "Utilities";

  meta = {
    description = "Scrape, crawl and map websites locally from one binary, with a Firecrawl v2 API and MCP server";
    homepage = "https://github.com/firecrawl/firecrawl/tree/main/apps/local";
    changelog = "https://www.firecrawl.dev/changelog/firecrawl-local";
    license = lib.licenses.agpl3Only;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with lib.maintainers; [ ryoppippi ];
    mainProgram = "firecrawl-local";
    platforms = lib.platforms.unix;
  };
})
