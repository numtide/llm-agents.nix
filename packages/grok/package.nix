{
  lib,
  flake,
  mkUpdater,
  stdenv,
  platformSource,
  makeWrapper,
  versionCheckHook,
  versionCheckHomeHook,
  codesignCheckHook,
  mkCodesignCheck,
}:

let
  pname = "grok";
  source = platformSource {
    hashesFile = ./hashes.json;
    platforms = {
      x86_64-linux = "linux-x86_64";
      aarch64-linux = "linux-aarch64";
      aarch64-darwin = "macos-aarch64";
    };
    urlTemplate = "https://storage.googleapis.com/grok-build-public-artifacts/cli/unified/agent-host-{version}-{platform}";
  };
  inherit (source) version;
  teamId = "5Y6N3AJ54S";
in
stdenv.mkDerivation {
  inherit pname version;

  inherit (source) src;

  dontUnpack = true;

  nativeBuildInputs = [ makeWrapper ];

  dontStrip = true;

  installPhase = ''
    runHook preInstall

    install -Dm755 $src $out/libexec/grok/grok

    # Disable self-updates without injecting --no-auto-update into argv. Callers
    # such as Kandev already pass that documented flag themselves.
    makeWrapper $out/libexec/grok/grok $out/libexec/grok/grok-launcher \
      --argv0 grok \
      --set GROK_DISABLE_AUTOUPDATER 1

    makeWrapper $out/libexec/grok/grok $out/libexec/grok/agent-launcher \
      --argv0 agent \
      --set GROK_DISABLE_AUTOUPDATER 1

    # The unified build replaces the Cursor CLI and answers to its name too.
    makeWrapper $out/libexec/grok/grok $out/libexec/grok/cursor-agent-launcher \
      --argv0 cursor-agent \
      --set GROK_DISABLE_AUTOUPDATER 1

    # bin → launcher on all platforms. A former Linux-only bubblewrap shim
    # faked /bin/{bash,zsh} for older Grok builds that hardcoded those paths
    # (#4912 / #4913). Current Grok resolves the shell via $SHELL / PATH, and
    # the outer userns broke host tools (OpenSSH ownership checks, etc.).
    # versionCheck already used the unwrapped launcher (#7158).
    install -d $out/bin
    ln -s $out/libexec/grok/grok-launcher $out/bin/grok
    ln -s $out/libexec/grok/agent-launcher $out/bin/agent
    ln -s $out/libexec/grok/cursor-agent-launcher $out/bin/cursor-agent

    runHook postInstall
  '';

  doInstallCheck = true;
  versionCheckProgram = "${placeholder "out"}/libexec/grok/grok-launcher";
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ]
  ++ lib.optionals stdenv.hostPlatform.isDarwin [ codesignCheckHook ];
  codesignTeamId = teamId;
  postInstallCheck = ''
    grep -q GROK_DISABLE_AUTOUPDATER $out/libexec/grok/grok-launcher
    grep -q GROK_DISABLE_AUTOUPDATER $out/libexec/grok/agent-launcher
    grep -q GROK_DISABLE_AUTOUPDATER $out/libexec/grok/cursor-agent-launcher
    $out/bin/grok --no-auto-update --version
    $out/bin/agent --no-auto-update --version
    $out/bin/cursor-agent --no-auto-update --version
  '';

  passthru.category = "AI Coding Agents";
  passthru.tests.codesign = mkCodesignCheck {
    name = pname;
    inherit teamId;
    srcs = source.darwinSrcs;
  };
  passthru.updater = mkUpdater (
    source.updater
    // {
      versionSource = {
        type = "text";
        url = "https://storage.googleapis.com/grok-build-public-artifacts/cli/unified/latest";
      };
    }
  );

  meta = with lib; {
    description = "Grok Build, xAI's agentic coding tool";
    homepage = "https://grok.com/product/build";
    changelog = "https://grok.com/product/build/changelog";
    license = flake.lib.licenses.unfree;
    sourceProvenance = with lib.sourceTypes; [ binaryNativeCode ];
    maintainers = with maintainers; [ ryoppippi ];
    mainProgram = "grok";
    platforms = source.platforms;
  };
}
