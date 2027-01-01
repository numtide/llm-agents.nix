{
  lib,
  flake,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  nodejs_26,
  pnpm_11,
  pnpmConfigHook,
  fetchPnpmDeps,
  git,
  chromium,
}:

# Node 26 runs Ultimate's TypeScript directly, so the package is the source
# plus its pnpm node_modules. The clone is read-only here: Ultimate cannot
# update or rewrite its own core, but extensions in ~/.ultimate/ and
# <project>/.ultimate/ still work.
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "ultimate";
  version = "2026.12.2";

  src = fetchFromGitHub {
    owner = "HazAT";
    repo = "ultimate";
    tag = "v${finalAttrs.version}";
    hash = "sha256-uYHiTSy8M/gk/ItkJqhrmLWaqtpQTfhwsVVf3ukTHPk=";
  };

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 4;
    hash = "sha256-5L0xLulLBmA+dNLIQkNfRl0oSuLNvyf8iczvDwgUMFA=";
  };

  nativeBuildInputs = [
    nodejs_26
    pnpm_11
    pnpmConfigHook
    makeWrapper
  ];

  dontBuild = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/share/ultimate" "$out/bin"
    cp -r . "$out/share/ultimate/"
    rm -rf "$out/share/ultimate/.github" "$out/share/ultimate/test"
    makeWrapper ${lib.getExe nodejs_26} "$out/bin/ultimate" \
      --add-flags "$out/share/ultimate/bin/ultimate.ts" \
      --prefix PATH : ${
        lib.makeBinPath [
          nodejs_26
          git
        ]
      } \
      ${lib.optionalString stdenvNoCC.hostPlatform.isLinux "--set-default ULTIMATE_CHROMIUM ${lib.getExe chromium}"}
    runHook postInstall
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    $out/bin/ultimate --help | grep -q "Usage: ultimate"
    runHook postInstallCheck
  '';

  passthru.category = "AI Coding Agents";

  meta = {
    description = "Local coding agent with a web UI that builds itself while it runs, on Pi Durable";
    homepage = "https://github.com/HazAT/ultimate";
    changelog = "https://github.com/HazAT/ultimate/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ akshatagarwl ];
    mainProgram = "ultimate";
    platforms = lib.platforms.unix;
  };
})
