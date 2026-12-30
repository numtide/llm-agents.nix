{
  lib,
  flake,
  stdenvNoCC,
  fetchurl,
  code-cursor,
  appimageTools,
  undmg,
  makeWrapper,
  jq,
  codesignCheckHook,
  mkCodesignCheck,
  mkUpdater,
}:

let
  pname = "grok-build-desktop";
  release = lib.importJSON ./hashes.json;
  inherit (release) version;
  system = stdenvNoCC.hostPlatform.system;
  sources = lib.mapAttrs (_: fetchurl) release.sources;
  teamId = "VDXQ22DGB9";

  passthru = {
    category = "AI Coding Agents";
    updater = mkUpdater { kind = "script"; };
    tests.codesign = mkCodesignCheck {
      name = pname;
      inherit teamId;
      srcs = [ sources.aarch64-darwin ];
    };
  };

  meta = {
    description = "Grok Build desktop editor, formerly Cursor (grok-build, cursor)";
    homepage = "https://cursor.com/";
    downloadPage = "https://cursor.com/download";
    changelog = "https://cursor.com/changelog";
    license = flake.lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    maintainers = [ flake.lib.maintainers.NoSugarCoffee ];
    mainProgram = "grok-build";
    platforms = builtins.attrNames release.sources;
  };

  # Reuse the editor's existing Electron dependencies, desktop files and URL handler.
  linux = code-cursor.overrideAttrs (old: {
    inherit
      pname
      version
      meta
      passthru
      ;
    src = appimageTools.extract {
      inherit pname version;
      src = sources.${system};
    };
    sourceRoot = "${pname}-${version}-extracted/usr/share/cursor";

    # Since 3.30 the editor resolves ripgrep from a platform-specific package.
    postPatch =
      builtins.replaceStrings
        [ "@vscode/ripgrep/bin/rg" ]
        [ "@cursor/ripgrep-linux-${if system == "x86_64-linux" then "x64" else "arm64"}/bin/rg" ]
        old.postPatch;
    # Preserve the cursor: URI scheme and desktop IDs used by existing installations.
    preFixup = (old.preFixup or "") + ''
      sed -i 's/^Name=Cursor/Name=Grok Build/' "$out"/share/applications/cursor*.desktop
    '';
    postInstall = (old.postInstall or "") + ''
      ln -s cursor "$out/bin/grok-build"
    '';
  });

  darwin = stdenvNoCC.mkDerivation {
    inherit pname version passthru;
    meta = meta // {
      mainDarwinApp = "Grok Build.app";
    };
    src = sources.aarch64-darwin;

    nativeBuildInputs = [
      undmg
      makeWrapper
    ];
    sourceRoot = ".";
    # Keep the signed Electron bundle intact, including the embedded CLI.
    dontFixup = true;
    dontStrip = true;

    installPhase = ''
      runHook preInstall

      mkdir -p "$out/Applications" "$out/bin"
      cp -R "Grok Build.app" "$out/Applications/"
      makeWrapper "$out/Applications/Grok Build.app/Contents/Resources/app/bin/grok-build" "$out/bin/grok-build"
      ln -s grok-build "$out/bin/cursor"

      runHook postInstall
    '';

    doInstallCheck = true;
    nativeInstallCheckInputs = [
      codesignCheckHook
      jq
    ];
    # Launching Electron before Nix finalizes the output can leave a macOS
    # access-control attribute on the app. Read the signed metadata instead.
    installCheckPhase = ''
      runHook preInstallCheck
      app="$out/Applications/Grok Build.app/Contents/Resources/app"
      test -x "$app/bin/grok-build"
      jq -e --arg expected "$version" '.version == $expected' "$app/product.json"
      runHook postInstallCheck
    '';
    codesignTeamId = teamId;
  };
in
if stdenvNoCC.hostPlatform.isDarwin then darwin else linux
