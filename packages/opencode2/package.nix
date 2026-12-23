{
  lib,
  mkUpdater,
  stdenv,
  makeWrapper,
  formatelf,
  ripgrep,
  wayland,
  libxcb,
  platformSource,
  versionCheckHook,
  versionCheckHomeHook,
  flake,
}:

let
  # OpenCode 2 ships as platform-specific Bun executables on npm
  # (@opencode/cli-<platform>).
  source = platformSource {
    hashesFile = ./hashes.json;
    platforms = {
      x86_64-linux = "linux-x64";
      aarch64-linux = "linux-arm64";
      aarch64-darwin = "darwin-arm64";
    };
    urlTemplate = "https://registry.npmjs.org/@opencode/cli-{platform}/-/cli-{platform}-{version}.tgz";
  };
in
stdenv.mkDerivation {
  pname = "opencode2";
  inherit (source) version src;

  sourceRoot = "package";

  nativeBuildInputs = [ makeWrapper ] ++ lib.optionals stdenv.hostPlatform.isLinux [ formatelf ];

  # The native addons embedded in the Bun executable cannot be patched: the
  # file watcher needs libstdc++ and OpenTUI dlopen()s libwayland-client and
  # libxcb for the clipboard. Unlike DT_RUNPATH, the executable's DT_RPATH also
  # applies to lookups made by the libraries it loads.
  postFixup = lib.optionalString stdenv.hostPlatform.isLinux ''
    formatelf --force-rpath --set-rpath ${
      lib.makeLibraryPath [
        stdenv.cc.cc.lib
        wayland
        libxcb
      ]
    } $out/bin/.opencode2-wrapped
  '';

  dontBuild = true;
  # Bun-compiled executable; stripping corrupts the embedded payload.
  dontStrip = true;

  # Install only the executable; the tarball also contains ~49 MiB of source
  # maps that are not needed at runtime.
  installPhase = ''
    runHook preInstall

    # Upstream's binary is `opencode`; install as opencode2 so it can coexist
    # with the v1 `opencode` package.
    install -Dm755 bin/opencode $out/bin/opencode2
    wrapProgram $out/bin/opencode2 \
      --set OPENCODE_DISABLE_AUTOUPDATE true \
      --prefix PATH : ${lib.makeBinPath [ ripgrep ]}

    runHook postInstall
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];
  versionCheckProgramArg = "--version";
  postInstallCheck = ''
    grep -q OPENCODE_DISABLE_AUTOUPDATE $out/bin/opencode2
  '';

  passthru.category = "AI Coding Agents";
  passthru.updater = mkUpdater (
    source.updater
    // {
      versionSource = {
        type = "npm";
        package = "@opencode/cli";
        # No tag: the npm source defaults to `latest`, the stable 2.x line.
      };
    }
  );

  meta = {
    description = "OpenCode 2 CLI";
    longDescription = ''
      OpenCode 2 is OpenCode's next-generation CLI. The single
      executable includes the terminal interface and server, and can run with
      a private server, reuse a background service, or connect to a remote
      server.
    '';
    homepage = "https://opencode.ai";
    changelog = "https://github.com/anomalyco/opencode/commits/v2";
    downloadPage = "https://www.npmjs.com/package/@opencode/cli?activeTab=versions";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    maintainers = with flake.lib.maintainers; [ iainlane ];
    mainProgram = "opencode2";
    platforms = source.platforms;
  };
}
