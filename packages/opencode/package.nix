{
  lib,
  stdenv,
  fetchurl,
  makeBinaryWrapper,
  unzip,
  wrapBuddy,
  libxcb,
  wayland,
  alsa-lib,
  libpulseaudio,
  fzf,
  ripgrep,
  sysctl,
  versionCheckHook,
  versionCheckHomeHook,
  writeShellScriptBin,
  mkUpdater,
}:

let
  pname = "opencode";
  versionData = builtins.fromJSON (builtins.readFile ./hashes.json);
  inherit (versionData) version hashes;

  # Map nix system to release asset name
  platformMap = {
    x86_64-linux = {
      asset = "opencode-linux-x64.tar.gz";
      isZip = false;
    };
    aarch64-linux = {
      asset = "opencode-linux-arm64.tar.gz";
      isZip = false;
    };
    aarch64-darwin = {
      asset = "opencode-darwin-arm64.zip";
      isZip = true;
    };
  };

  platform = stdenv.hostPlatform.system;
  platformInfo = platformMap.${platform} or (throw "Unsupported system: ${platform}");

  src = fetchurl {
    url = "https://github.com/anomalyco/opencode/releases/download/v${version}/${platformInfo.asset}";
    hash = hashes.${platform};
  };
in
stdenv.mkDerivation {
  inherit pname version src;

  nativeBuildInputs = [
    makeBinaryWrapper
  ]
  ++ lib.optionals platformInfo.isZip [
    unzip
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    wrapBuddy
  ];

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [
    # clipboardy → system-architecture calls `sysctl -inq sysctl.proc_translated`
    # at import time to detect Rosetta 2. In the Nix sandbox /usr/sbin/sysctl
    # is absent, causing ENOENT and crashing the version check. Provide a
    # minimal stub that reports "not translated" (exit 0, empty output) so the
    # module resolves the native architecture without pulling in system_cmds.
    (writeShellScriptBin "sysctl" "echo 0")
  ];
  # versionCheckHook runs with --ignore-environment by default, stripping PATH.
  # We need PATH preserved so the sysctl stub (and node itself) can be found
  # by child processes spawned during `opencode --version`.
  versionCheckKeepEnvironment = "PATH";

  buildInputs = lib.optionals stdenv.hostPlatform.isLinux [
    stdenv.cc.cc.lib
  ];

  # @parcel/watcher's native .node addon is dlopen'd from bun's virtual
  # filesystem at runtime.  wrapBuddy cannot patch it, but if libstdc++
  # is already loaded in the process the linker resolves it from there.
  # Inject libstdc++.so.6 as a DT_NEEDED entry via wrapBuddy so it's
  # loaded before the addon (see #5170).
  wrapBuddyExtraNeeded = lib.optionals stdenv.hostPlatform.isLinux [
    "libstdc++.so.6"
  ];

  dontConfigure = true;
  dontBuild = true;
  # otherwise strip will remove the compressed typescript code
  dontStrip = true;

  unpackPhase = ''
    runHook preUnpack
  ''
  + lib.optionalString platformInfo.isZip ''
    unzip $src
  ''
  + lib.optionalString (!platformInfo.isZip) ''
    tar -xzf $src
  ''
  + ''
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    install -Dm755 opencode $out/libexec/opencode/opencode

    wrapArgs=(
      --set OPENCODE_DISABLE_AUTOUPDATE true
      --suffix PATH : ${
        lib.makeBinPath [
          fzf
          ripgrep
        ]
      }
    )
    ${lib.optionalString stdenv.hostPlatform.isDarwin ''
      wrapArgs+=(--prefix PATH : ${lib.makeBinPath [ sysctl ]})
    ''}
    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      wrapArgs+=(--prefix LD_LIBRARY_PATH : ${
        lib.makeLibraryPath [
          stdenv.cc.cc
          wayland
          # OpenTUI's audio engine enables only the ALSA and PulseAudio
          # miniaudio backends on Linux, and both are loaded at runtime with
          # dlopen. Without them the engine fails to initialise and every
          # attention sound is silently dropped.
          alsa-lib
          libpulseaudio
          # OpenTUI dlopens libxcb for its X11 clipboard fallback when the
          # Wayland compositor does not expose a data-control protocol
          # (e.g. GNOME/Mutter).
          libxcb
        ]
      })
    ''}

    # Keep the real binary named opencode,
    # unlike wrapProgram's .opencode-wrapped, so process monitors show it.
    makeWrapper $out/libexec/opencode/opencode $out/bin/opencode "''${wrapArgs[@]}"

    runHook postInstall
  '';

  passthru.category = "AI Coding Agents";
  passthru.updater = mkUpdater {
    kind = "platform";
    versionSource = {
      type = "github";
      owner = "anomalyco";
      repo = "opencode";
    };
    urlTemplate = "https://github.com/anomalyco/opencode/releases/download/v{version}/{platform}";
    platforms = {
      x86_64-linux = "opencode-linux-x64.tar.gz";
      aarch64-linux = "opencode-linux-arm64.tar.gz";
      aarch64-darwin = "opencode-darwin-arm64.zip";
    };
  };

  meta = {
    description = "AI coding agent built for the terminal";
    longDescription = ''
      OpenCode is a terminal-based agent that can build anything.
      It provides an interactive AI coding experience directly in your terminal.
    '';
    homepage = "https://github.com/anomalyco/opencode";
    changelog = "https://github.com/anomalyco/opencode/releases/tag/v${version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
    mainProgram = "opencode";
  };
}
