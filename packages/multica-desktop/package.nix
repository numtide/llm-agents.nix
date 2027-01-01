{
  lib,
  flake,
  stdenv,
  fetchPnpmDeps,
  makeWrapper,
  copyDesktopItems,
  makeDesktopItem,
  nodejs,
  pnpm_10,
  pnpmConfigHook,
  electron_44,
  formatelf,
  multica,
}:

let
  electron = electron_44;
in
stdenv.mkDerivation (finalAttrs: {
  pname = "multica-desktop";
  inherit (multica) version src;

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_10;
    hash = "sha256-l6b43pLo+sfp1a+oLsgTixW1KiCUh9TnhXwqeQ9jP6I=";
    fetcherVersion = 3;
  };

  nativeBuildInputs = [
    nodejs
    pnpm_10
    pnpmConfigHook
    makeWrapper
    copyDesktopItems
    formatelf
  ];

  # For the prebuilt speech engine.
  buildInputs = [ stdenv.cc.cc.lib ];

  env.ELECTRON_SKIP_BINARY_DOWNLOAD = "1";

  # Bundle main-process deps so no node_modules is needed at runtime.
  # Change the finished config: upstream often edits the plugin list.
  postPatch = ''
    substituteInPlace apps/desktop/electron.vite.config.ts \
      --replace-fail "export default defineConfig(" "const config: any = defineConfig("
    cat >> apps/desktop/electron.vite.config.ts <<'EOF'
    config.main.plugins = config.main.plugins.filter(
      (plugin: any) => plugin.name !== "vite:externalize-deps",
    );
    config.main.build = { ...config.main.build, externalizeDeps: false };
    export default config;
    EOF
  '';

  buildPhase = ''
    runHook preBuild
    pnpm --filter @multica/desktop run bundle-voice-engine --required
    pnpm --filter @multica/desktop exec electron-vite build
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    app=$out/share/multica-desktop
    mkdir -p $app/resources/bin
    cp -r apps/desktop/out $app/
    cp -r apps/desktop/resources/. $app/resources/
    ln -s ${lib.getExe multica} $app/resources/bin/multica
    # app.getAppPath() is out/main when started on the bundle directly.
    ln -s ../../resources $app/out/main/resources

    install -Dm644 apps/desktop/build/icon.png \
      $out/share/icons/hicolor/512x512/apps/multica.png

    makeWrapper ${lib.getExe electron} $out/bin/multica-desktop \
      --add-flags $app/out/main/index.js \
      --inherit-argv0

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    ELECTRON_RUN_AS_NODE=1 ${lib.getExe electron} -e 'require(process.argv[1])' \
      $out/share/multica-desktop/resources/voice-engine/sherpa-onnx.node
    runHook postInstallCheck
  '';

  desktopItems = [
    (makeDesktopItem {
      name = "multica-desktop";
      desktopName = "Multica";
      exec = "multica-desktop %U";
      icon = "multica";
      categories = [ "Utility" ];
      startupWMClass = "Multica";
      mimeTypes = [ "x-scheme-handler/multica" ];
    })
  ];

  passthru.category = "AI Assistants";

  meta = {
    description = "Desktop client for the Multica platform";
    homepage = "https://github.com/multica-ai/multica";
    changelog = "https://github.com/multica-ai/multica/releases/tag/v${finalAttrs.version}";
    license = flake.lib.licenses.unfree;
    sourceProvenance = with lib.sourceTypes; [
      fromSource
      binaryNativeCode # speech engine
    ];
    maintainers = with flake.lib.maintainers; [ smdex ];
    platforms = lib.platforms.linux;
    mainProgram = "multica-desktop";
  };
})
