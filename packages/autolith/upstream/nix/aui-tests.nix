# Run the headless AUI suite once on Linux with the packaged source revisions.
{ pkgs, autolith, auiSource, lightfastSource }:
pkgs.runCommand "aui-tests" {
  nativeBuildInputs = [ pkgs.bash pkgs.gitMinimal ];
  AUTOLITH_SBCL = "${autolith.developmentRuntime}/bin/sbcl";
  AUTOLITH_PROJECT_SETUP = pkgs.writeText "aui-test-setup.lisp" "(require :asdf)\n";
  AUI_AUTOLITH_ROOT = autolith.autolithSystem;
  AUI_LIGHTFAST_ROOT = lightfastSource;
  LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath [ pkgs.openssl ];
} ''
  export HOME="$TMPDIR/home"
  export XDG_CONFIG_HOME="$TMPDIR/config"
  export XDG_DATA_HOME="$TMPDIR/data"
  export XDG_CACHE_HOME="$TMPDIR/cache"
  export XDG_STATE_HOME="$TMPDIR/state"
  mkdir -p "$HOME"
  cp -R "${auiSource}" aui
  chmod -R u+w aui
  cd aui
  patchShebangs bin script
  # The launcher fixture also creates executable scripts from here-documents.
  substituteInPlace tests/launcher.sh \
    --replace-fail '#!/usr/bin/env bash' '#!${pkgs.bash}/bin/bash'
  export CL_SOURCE_REGISTRY="$PWD/:${lightfastSource}/:${autolith.autolithSystem}/"
  export ASDF_OUTPUT_TRANSLATIONS="$PWD/:$TMPDIR/fasls/aui/:${lightfastSource}:$TMPDIR/fasls/lightfast/:${builtins.storeDir}:${builtins.storeDir}"
  bash script/check --suite aui
  touch "$out"
''
