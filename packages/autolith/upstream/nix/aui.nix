# Build the AUI executable from the same Autolith system and locked Lisp releases
# as the headless package. Assemble the launchers only in the final output.
{
  pkgs,
  autolith,
  directoryName,
  productName,
  commandName,
  siteConfigRoot,
}:

let
  inherit (pkgs) lib stdenv;
  inherit (stdenv.hostPlatform.extensions) sharedLibrary;
  auiRevision = lib.removeSuffix "\n" (builtins.readFile ../release/aui-commit);
  lightfastRevision = lib.removeSuffix "\n" (builtins.readFile ../release/lightfast-commit);
  version = autolith.autolithSystem.version;
  launcherName = autolith.meta.mainProgram;

  # Include the rev in the store name so a changed rev must match its hash.
  fetchSource =
    repo: rev: hash:
    pkgs.fetchFromGitHub {
      owner = "lambda-symbolics";
      inherit repo rev hash;
      name = "${repo}-${rev}-source";
    };
  auiSource = fetchSource "aui" auiRevision "sha256-BJdkhH86yEJTKnmdtGw/1Vd5EtrBY425JrLF+r0VmVU=";
  lightfastSource =
    fetchSource "lightfast" lightfastRevision
      "sha256-JeVzmwI9N4TGDymUVUwv8tQKk97fLyHvRdRLybPeZpE=";
  bridge = pkgs.callPackage ./aui-bridge.nix {
    src = lightfastSource;
    version = "unstable-${builtins.substring 0 7 lightfastRevision}";
  };

  lisp = autolith.sbcl.withPackages (
    _:
    [ autolith.autolithSystem ]
    ++ (with autolith.lispReleases; [
      clinedi
      colorlisp
      colordiff
      parenchek
      lisp-layout
      sito
      bordeaux-threads
      serapeum
      cffi
    ])
  );
  # The SBCL runtime already has store linkage. Rewriting the executable can
  # remove or invalidate the appended Lisp core.
  saveExecutable =
    name: arguments:
    pkgs.runCommand name
      {
        dontStrip = true;
        dontPatchELF = true;
      }
      ''
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        export AUI_STAGE_PROBE="$out"
        export CL_SOURCE_REGISTRY="${auiSource}/:${lightfastSource}/"
        export ASDF_OUTPUT_TRANSLATIONS="${auiSource}:$TMPDIR/fasls/aui/:${lightfastSource}:$TMPDIR/fasls/lightfast/:${builtins.storeDir}:${builtins.storeDir}"
        "${lisp}/bin/sbcl" --noinform --no-sysinit --no-userinit --non-interactive \
          --load "${lisp.asdfFasl}/asdf.${lisp.faslExt}" \
          --eval '(asdf:load-system :aui)' ${arguments}
        test -x "$out"
      '';
  executable = saveExecutable "aui-${version}" "--eval '(aui::save-image (uiop:getenv \"out\"))'";
  resourceProbe = saveExecutable "aui-${version}-resource-probe" ''
    --load "${auiSource}/script/check-stage.lisp"
  '';

  # Use the same defaults in the GUI and in calls to the headless launcher.
  defaultEnvironment = lib.concatStrings (
    lib.mapAttrsToList
      (
        variable: value:
        lib.optionalString (value != null) ''
          if [ -z "''${${variable}:-}" ]; then
            export ${variable}=${lib.escapeShellArg (toString value)}
          fi
        ''
      )
      {
        AUTOLITH_DIRECTORY_NAME = directoryName;
        AUTOLITH_PRODUCT_NAME = productName;
        AUTOLITH_COMMAND_NAME = commandName;
        AUTOLITH_SITE_CONFIG_ROOT = siteConfigRoot;
      }
  );
  # The saved core reopens the OpenSSL libraries that CL+SSL loaded by name.
  nativeEnvironment =
    let
      variable = if stdenv.hostPlatform.isDarwin then "DYLD_LIBRARY_PATH" else "LD_LIBRARY_PATH";
    in
    ''
      export ${variable}="${lib.makeLibraryPath [ pkgs.openssl ]}''${${variable}:+:''${${variable}}}"
    '';
  # The pinned imagemagick_light disables PNG support.
  screenshotConverter =
    if stdenv.hostPlatform.isDarwin then
      pkgs.writeShellScriptBin "sips" ''
        exec /usr/bin/sips "$@"
      ''
    else
      pkgs.imagemagick;
  launcherSetup = ''
    set -euo pipefail
    export PATH="${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.gitMinimal
        screenshotConverter
      ]
    }''${PATH:+:$PATH}"
    export AUTOLITH_NIX_SOURCE_ROOT="${autolith.autolithSystem}/"
    export AUTOLITH_INSTALLATION_KIND=nix
    ${lib.optionalString stdenv.hostPlatform.isLinux ''
      # Capture the caller's path before AUI adds OpenSSL and launches Autolith.
      source "${autolith.autolithSystem}/script/launcher-cli.sh"
      autolith_launcher_capture_environment LD_LIBRARY_PATH
    ''}
    ${nativeEnvironment}
    ${defaultEnvironment}
  '';
in
assert lib.assertMsg (
  launcherName != "aui"
) "The commandName aui is reserved by the Autolith GUI package.";
pkgs.runCommand "autolith-${version}"
  {
    meta = autolith.meta // {
      license = [
        autolith.meta.license
        {
          shortName = "COLL-Attribution";
          fullName = "Configurable Open Lisp License (Attribution)";
          free = true;
        }
      ];
    };
    passthru = autolith.passthru // {
      aui = {
        inherit
          executable
          bridge
          resourceProbe
          nativeEnvironment
          screenshotConverter
          ;
      };
    };
  }
  ''
    mkdir -p "$out/bin" "$out/libexec/aui" "$out/lib/aui" "$out/share/aui/assets"
    ln -s "${autolith}/bin/${launcherName}" "$out/bin/${launcherName}"
    ln -s "${autolith}/bin/${launcherName}d" "$out/bin/${launcherName}d"
    ${lib.optionalString (launcherName != "autolith") ''
      ln -s "${autolith}/bin/${launcherName}" "$out/bin/autolith"
    ''}
    ln -s "${autolith.autolithSystem}" "$out/libexec/autolith"
    ln -s "${executable}" "$out/libexec/aui/aui"
    ln -s "${bridge}/lib/liblightfast${sharedLibrary}" "$out/lib/aui/"
    ln -s "${autolith.colorlispNativeLibrary}/lib/libcolorlisp-tree-sitter${sharedLibrary}" "$out/lib/aui/"
    install -m755 "${auiSource}/script/aui-release" "$out/bin/aui"
    substituteInPlace "$out/bin/aui" \
      --replace-fail '#!/usr/bin/env bash' '#!${pkgs.bashNonInteractive}/bin/bash' \
      --replace-fail 'set -euo pipefail' ${lib.escapeShellArg launcherSetup}

    cp -r "${auiSource}/assets/fonts" "$out/share/aui/assets/"
    cp "${auiSource}/assets/"{mascot,mascot-dark,icon}.png "$out/share/aui/assets/"
    cp "${auiSource}/LICENSE.lisp" "$out/share/aui/"
    mkdir -p "$out/share/licenses"
    ln -s "${bridge}/share/licenses/lightfast" "$out/share/licenses/lightfast"

    # Record the Git identity of the packaged source snapshot.
    autolith_revision=$("${pkgs.gitMinimal}/bin/git" -c safe.directory="${autolith.autolithSystem}" \
      -C "${autolith.autolithSystem}" rev-parse HEAD)
    cat > "$out/share/aui/BUILD" <<EOF
    format=1
    aui=${auiRevision}
    autolith=$autolith_revision
    lightfast=${lightfastRevision}
    sbcl=SBCL ${autolith.sbcl.version}
    system=$(uname -s)
    architecture=$(uname -m)
    native_target=${stdenv.hostPlatform.config}
    compiler=${stdenv.cc.name}
    build_os=Nix (${stdenv.hostPlatform.system})
    build_libc=${if stdenv.hostPlatform.isDarwin then "libSystem" else stdenv.cc.libc.name}
    EOF
    (
      cd "$out"
      printf '%s\n' bin/aui libexec/aui/aui "lib/aui/liblightfast${sharedLibrary}" \
        share/aui/BUILD share/aui/LICENSE.lisp share/aui/manifest
      find share/aui/assets -type f -print
    ) | LC_ALL=C sort -u > "$out/share/aui/manifest"
  ''
