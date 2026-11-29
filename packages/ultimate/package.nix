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
  version = "0-unstable-2026-11-29";

  src = fetchFromGitHub {
    owner = "HazAT";
    repo = "ultimate";
    rev = "8ad3d05003b58b0e0fd3d9b0898f99304aea7b38";
    hash = "sha256-z6MKALzmbPu1SXC+NdzkfIfPIt4EM56hWmeKil3nIOE=";
  };

  pnpmDeps = fetchPnpmDeps {
    inherit (finalAttrs) pname version src;
    pnpm = pnpm_11;
    fetcherVersion = 4;
    hash = "sha256-mkB2DoWM7jWK0iD6A2eMyMy79vFE8nzTze9NE9CYR7A=";
  };

  nativeBuildInputs = [
    nodejs_26
    pnpm_11
    pnpmConfigHook
    makeWrapper
  ];

  # Vite's default loader bundles vite.config.ts into a timestamp file next to
  # it, which the read-only store refuses. Upstream: HazAT/ultimate#449
  postPatch = ''
    substituteInPlace server/main.ts \
      --replace-fail "configFile: resolvePath(ultimateRoot, 'vite.config.ts')," \
        "configFile: resolvePath(ultimateRoot, 'vite.config.ts'), configLoader: 'native',"
    substituteInPlace server/web-build.ts \
      --replace-fail "configFile: resolve(request.ultimateRoot, 'vite.config.ts')," \
        "configFile: resolve(request.ultimateRoot, 'vite.config.ts'), configLoader: 'native',"
  '';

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
    changelog = "https://github.com/HazAT/ultimate/commits/main";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ akshatagarwl ];
    mainProgram = "ultimate";
    platforms = lib.platforms.unix;
  };
})
