{
  lib,
  flake,
  stdenv,
  fetchurl,
  mkUpdater,
  dpkg,
  formatelf,
  autoAddDriverRunpath,
  makeWrapper,
  versionCheckHook,
  versionCheckHomeHook,
  openssl,
  libxkbcommon,
  vulkan-loader,
  alsa-lib,
  alsa-plugins,
  symlinkJoin,
  wayland,
  fontconfig,
  libxcb,
  libx11,
  libxcursor,
  libxi,
  pipewire,
  libva,
  curl,
  wl-clipboard,
  wtype,
  ffmpeg-headless,
}:

let
  inherit (builtins.fromJSON (builtins.readFile ./hashes.json)) version hashes;
  platforms = {
    x86_64-linux = "x64";
    aarch64-linux = "arm64";
  };
  system = stdenv.hostPlatform.system;
  alsaPlugins = symlinkJoin {
    name = "hex-alsa-plugins";
    paths = [
      "${pipewire}/lib/alsa-lib"
      "${alsa-plugins}/lib/alsa-lib"
    ];
  };
  runtimeLibs = [
    vulkan-loader
    alsa-lib
    wayland
    libxkbcommon
    fontconfig
    libxcb
    libx11
    libxcursor
    libxi
    pipewire
    libva
  ];
  runtimeTools = [
    curl
    wl-clipboard
    wtype
    ffmpeg-headless
  ];
in
stdenv.mkDerivation {
  pname = "hex";
  inherit version;

  src = fetchurl {
    url = "https://github.com/anomalyco/hex/releases/download/v${version}/hex-${version}-linux-${platforms.${system}}.deb";
    hash = hashes.${system};
  };

  nativeBuildInputs = [
    dpkg
    formatelf
    autoAddDriverRunpath
    makeWrapper
  ];
  buildInputs = [
    openssl
    libxkbcommon
    vulkan-loader
    alsa-lib
    stdenv.cc.cc.lib
  ];

  dontUnpack = true;
  installPhase = ''
    runHook preInstall
    dpkg-deb -x "$src" .
    cp -r usr "$out"
    substituteInPlace "$out/share/applications/anomaly.hex.desktop" "$out/lib/systemd/user/hex.service" \
      --replace-fail /usr/bin/hex "$out/bin/hex"
    runHook postInstall
  '';

  postFixup = ''
    wrapProgram "$out/bin/hex" \
      --prefix PATH : ${lib.makeBinPath runtimeTools} \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
      --set ALSA_PLUGIN_DIR ${alsaPlugins}
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "Voice & Transcription";
  passthru.updater = mkUpdater {
    kind = "platform";
    versionSource = {
      type = "github";
      owner = "anomalyco";
      repo = "hex";
    };
    urlTemplate = "https://github.com/anomalyco/hex/releases/download/v{version}/hex-{version}-linux-{platform}.deb";
    inherit platforms;
  };

  meta = {
    description = "Local-first voice dictation for Linux";
    homepage = "https://anoma.ly/hex/";
    changelog = "https://github.com/anomalyco/hex/releases/tag/v${version}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    maintainers = with flake.lib.maintainers; [ dwrege ];
    mainProgram = "hex";
    platforms = builtins.attrNames platforms;
  };
}
