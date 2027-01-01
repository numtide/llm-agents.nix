{
  lib,
  flake,
  stdenvNoCC,
  fetchurl,
  asar,
  dpkg,
  formatelf,
  makeWrapper,

  alsa-lib,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  gcc-unwrapped,
  glib,
  gsettings-desktop-schemas,
  gtk3,
  libgbm,
  libglvnd,
  libnotify,
  libpulseaudio,
  libsecret,
  libX11,
  libxcb,
  libXcomposite,
  libXcursor,
  libXdamage,
  libXext,
  libXfixes,
  libXrandr,
  libxkbcommon,
  nspr,
  nss,
  pango,
  pipewire,
  systemdLibs,
  vulkan-loader,
  wayland,
  xdg-utils,
}:

stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "learnharness";
  version = "0.9.3";

  src = fetchurl {
    url = "https://github.com/amosblomqvist/learnharness/releases/download/v${finalAttrs.version}/LearnHarness-${finalAttrs.version}-amd64.deb";
    hash = "sha256-4UjMvro2rKmvrr6zx10ZrYuD9imu1ZZR1icUlouPh8Q=";
  };

  nativeBuildInputs = [
    asar
    dpkg
    formatelf
    makeWrapper
  ];

  buildInputs = [
    alsa-lib
    at-spi2-core
    cairo
    cups
    dbus
    expat
    gcc-unwrapped.lib
    glib
    gsettings-desktop-schemas
    gtk3
    libgbm
    libX11
    libxcb
    libXcomposite
    libXdamage
    libXext
    libXfixes
    libXrandr
    libxkbcommon
    nspr
    nss
    pango
    systemdLibs
  ];

  # Electron loads these libraries with dlopen.
  runtimeDependencies = [
    libglvnd
    libnotify
    libpulseaudio
    libsecret
    libXcursor
    pipewire
    wayland
  ];

  postPatch = ''
    # Nix manages updates, not electron-updater's privileged Debian installer.
    asar extract opt/LearnHarness/resources/app.asar app
    substituteInPlace app/electron/main.cjs \
      --replace-fail 'setupAutoUpdater();' 'reportUpdateStatus("disabled");'
    asar pack app opt/LearnHarness/resources/app.asar
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib $out/share
    cp -a opt/LearnHarness $out/lib/learnharness
    cp -a usr/share/{applications,icons} $out/share/
    substituteInPlace $out/share/applications/learnharness.desktop \
      --replace-fail /opt/LearnHarness/learnharness learnharness

    rm $out/lib/learnharness/chrome-sandbox
    ln -sf ${lib.getLib vulkan-loader}/lib/libvulkan.so.1 $out/lib/learnharness/libvulkan.so.1
    makeWrapper $out/lib/learnharness/learnharness $out/bin/learnharness \
      --suffix PATH : "${lib.makeBinPath [ xdg-utils ]}" \
      --prefix XDG_DATA_DIRS : "$GSETTINGS_SCHEMAS_PATH"

    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    cd $out/lib/learnharness/resources/server/standalone
    ELECTRON_RUN_AS_NODE=1 $out/bin/learnharness -e '
      const assert = require("node:assert/strict");
      assert.equal(require("./package.json").version, "${finalAttrs.version}");
      for (const name of ["@napi-rs/canvas", "@resvg/resvg-js", "sharp", "sherpa-onnx-node"]) {
        require(name);
      }
    '

    runHook postInstallCheck
  '';

  passthru.category = "AI Assistants";

  meta = {
    description = "AI tutor with adaptive lessons, practice, and a persistent knowledge graph";
    homepage = "https://learnharness.ai";
    changelog = "https://github.com/amosblomqvist/learnharness/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    maintainers = with flake.lib.maintainers; [ atimofeev ];
    mainProgram = "learnharness";
    platforms = [ "x86_64-linux" ];
  };
})
