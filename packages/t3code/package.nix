{
  lib,
  callPackage,
  stdenvNoCC,
  makeBinaryWrapper,
  rcodesign,
  # Overrides for the T3 Connect identifiers, e.g. for a self-hosted relay.
  connectEnv ? { },
  t3code-unwrapped ? callPackage ./unwrapped.nix { inherit connectEnv; },
  codex,
  claude-code,
  grok,
  opencode,
  providerPackages ? [
    codex
    claude-code
    grok
    opencode
  ],
}:

let
  providerBinPath = lib.makeBinPath providerPackages;
  pathPrefixFlag = lib.optionalString (
    providerBinPath != ""
  ) "--prefix PATH : ${lib.escapeShellArg providerBinPath}";
  # The desktop app passes its environment to the server it starts.
  telemetryFlag = "--set-default T3CODE_TELEMETRY_ENABLED false";
  # Without this the desktop app falls back to process.execPath (bare electron)
  # for `Exec=` in the t3code:// URL handler entry it writes on Linux.
  launcherPathFlag = lib.optionalString stdenvNoCC.hostPlatform.isLinux ''--set-default T3CODE_DESKTOP_LAUNCHER_PATH "$desktop/bin/t3code-desktop"'';
  macApp = "$desktop/Applications/${t3code-unwrapped.appName}.app";
  launcher =
    if stdenvNoCC.hostPlatform.isDarwin then
      "${macApp}/Contents/MacOS/${t3code-unwrapped.appName}"
    else
      "${t3code-unwrapped.desktop}/bin/t3code-desktop";
in
stdenvNoCC.mkDerivation {
  pname = "t3code";
  inherit (t3code-unwrapped) version;

  outputs = [
    "out"
    "desktop"
  ];

  dontUnpack = true;
  strictDeps = true;

  nativeBuildInputs = [
    makeBinaryWrapper
  ]
  ++ lib.optional stdenvNoCC.hostPlatform.isDarwin rcodesign;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" "$desktop/bin"

    makeWrapper ${t3code-unwrapped}/bin/t3 "$out/bin/t3" \
      ${pathPrefixFlag} \
      ${telemetryFlag}
    cp -rs --no-preserve=mode ${t3code-unwrapped}/share "$out/share"

    ${lib.optionalString stdenvNoCC.hostPlatform.isDarwin ''
      cp -R --no-preserve=ownership ${t3code-unwrapped.app}/Applications "$desktop/"
      chmod -R u+w "$desktop/Applications"
      substituteInPlace "${macApp}/Contents/Info.plist" \
        --replace-fail @providerPath@: ${
          lib.escapeShellArg (lib.optionalString (providerBinPath != "") "${providerBinPath}:")
        }
      rcodesign sign "${macApp}"
    ''}
    makeWrapper "${launcher}" \
      "$desktop/bin/t3code-desktop" \
      ${pathPrefixFlag} \
      ${telemetryFlag} \
      ${launcherPathFlag} \
      --inherit-argv0
    cp -rs --no-preserve=mode ${t3code-unwrapped.desktop}/share "$desktop/share"

    runHook postInstall
  '';

  passthru = {
    category = "AI Coding Agents";
    inherit providerPackages;
    # Keep the existing t3code updater targeting the unwrapped build inputs.
    inherit (t3code-unwrapped)
      hyprlandSnapShot
      kdeSnapShot
      pnpmDeps
      resourceMonitor
      src
      ;
    unwrapped = t3code-unwrapped;
  };

  meta = t3code-unwrapped.meta // {
    description = "Control surface for coding agents";
  };
}
