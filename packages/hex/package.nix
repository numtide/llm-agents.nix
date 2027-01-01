# Source build mirroring nixpkgs' anomaly-hex, with the runtime env of
# upstream's own flake (anomalyco/hex nix/package.nix): the X11 window and
# XWayland overlay dlopen their libs, so they belong in LD_LIBRARY_PATH.
{
  lib,
  flake,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  cmake,
  python3,
  shaderc,
  vulkan-headers,
  vulkan-loader,
  spirv-headers,
  openblas,
  alsa-lib,
  alsa-plugins,
  pipewire,
  libva,
  ffmpeg-headless,
  openssl,
  libxkbcommon,
  wayland,
  fontconfig,
  freetype,
  curl,
  wl-clipboard,
  wtype,
  makeWrapper,
  autoAddDriverRunpath,
  symlinkJoin,
  libx11,
  libxcb,
  libxcursor,
  libxrandr,
  libxi,
  util-linux,
  versionCheckHook,
  versionCheckHomeHook,
}:

let
  # Every dlopen'd library the X11 window and PipeWire/VA-API annotate paths
  # need; DT_NEEDED entries are handled by buildInputs instead.
  runtimeLibs = [
    vulkan-loader
    openblas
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
  runtimePackages = [
    curl
    wl-clipboard
    wtype
    ffmpeg-headless
  ];
  alsaPlugins = symlinkJoin {
    name = "hex-alsa-plugins";
    paths = [
      "${pipewire}/lib/alsa-lib"
      "${alsa-plugins}/lib/alsa-lib"
    ];
  };
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "hex";
  version = "3.9.1";

  src = fetchFromGitHub {
    owner = "anomalyco";
    repo = "hex";
    tag = "v${finalAttrs.version}";
    hash = "sha256-/ft91arVLUUlNCcN6pXO+CSjQE9Va6NkVre3MqVfjww=";
  };

  cargoHash = "sha256-G86V+27QEFF0TYk8Lh0DcH95N8fd8hueXxyzYeWppRI=";

  # Crates of the rune workspace read files of each other at build time
  # through its layout: rune-text the fonts in `../rune/assets`, rune-paint
  # the shaders in `../rune-render`. The vendor tree adds the version to each
  # name. cargoSetupHook copies that tree into the build directory, so link
  # each rune crate there under its plain name. Upstream's own flake links
  # the same two crates (nix/package.nix).
  preBuild = ''
    for crate in "$NIX_BUILD_TOP/hex-${finalAttrs.version}-vendor"/source-git-0/rune*-[0-9]*; do
      ln -s "$(basename "$crate")" "''${crate%-*}"
    done
  '';

  nativeBuildInputs = [
    pkg-config
    cmake
    python3
    shaderc
    makeWrapper
    autoAddDriverRunpath
  ];

  buildInputs = [
    vulkan-headers
    vulkan-loader
    spirv-headers
    openblas
    alsa-lib
    openssl
    libxkbcommon
    wayland
    fontconfig
    freetype
    libx11
    libxcb
    libxcursor
    libxrandr
    libxi
  ];

  # The OpenCode tests use curl; the adoption test runs the Linux installer,
  # which needs flock.
  nativeCheckInputs = [
    curl
    util-linux
  ];

  dontUseCmakeConfigure = true;

  env = {
    OPENSSL_NO_VENDOR = "1";
    BLA_VENDOR = "OpenBLAS";
  };

  # Desktop and installed-model tests are #[ignore]d upstream; the rest need
  # a writable HOME for settings.
  preCheck = ''
    export HOME="$TMPDIR/hex-test-home"
    mkdir -p "$HOME"
  '';

  # Every finished_meeting fixture carries the same manifest id
  # (1760000000000-1) and notes_in_progress keys a process-global registry
  # on it, so tests asserting the id is idle fail whenever another test
  # claims it concurrently. Upstream's own Nix build runs the suite
  # single-threaded for the same reason.
  checkFlags = [ "--test-threads=1" ];

  postInstall = ''
    install -Dm644 packaging/anomaly.hex.desktop $out/share/applications/anomaly.hex.desktop
    substituteInPlace $out/share/applications/anomaly.hex.desktop \
      --replace-fail '@HEX_BIN@' "$out/bin/hex"
    mkdir -p $out/share/icons
    cp -R packaging/linux/icons/hicolor $out/share/icons/hicolor
  '';

  postFixup = ''
    wrapProgram $out/bin/hex \
      --prefix PATH : ${lib.makeBinPath runtimePackages} \
      --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath runtimeLibs} \
      --set ALSA_PLUGIN_DIR ${alsaPlugins}
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  passthru.category = "Voice & Transcription";

  meta = {
    description = "Local-first voice dictation";
    homepage = "https://anoma.ly/hex/";
    changelog = "https://github.com/anomalyco/hex/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
    mainProgram = "hex";
    maintainers = with flake.lib.maintainers; [ felschr ];
  };
})
