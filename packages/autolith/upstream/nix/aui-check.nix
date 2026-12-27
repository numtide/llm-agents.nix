# Check the installed GUI without starting an Autolith server.
{
  pkgs,
  autolith,
  bundle,
}:

let
  inherit (pkgs.stdenv.hostPlatform) isLinux;
  inherit (pkgs.stdenv.hostPlatform.extensions) sharedLibrary;
  inherit (bundle.aui)
    executable
    bridge
    resourceProbe
    nativeEnvironment
    screenshotConverter
    ;
  renamed = bundle.override { commandName = "autolith-nix-probe"; };
in
assert renamed.meta.mainProgram == "autolith-nix-probe";
assert renamed.autolithSystem == autolith.autolithSystem;
assert !(builtins.tryEval ((bundle.override { commandName = "aui"; }).drvPath)).success;
pkgs.runCommand "autolith-aui-check"
  {
    nativeBuildInputs = [
      pkgs.coreutils
      pkgs.gnugrep
    ]
    ++ pkgs.lib.optionals isLinux [ pkgs.xvfb-run ];
    # The only runtime reference from this output is to the headless package.
    # Its closure includes the Lisp system, runtime, and both server images.
    disallowedRequisites = [
      executable
      bridge
      bridge.fltk
      screenshotConverter
    ];
  }
  ''
    export HOME="$TMPDIR/home"
    export XDG_CONFIG_HOME="$TMPDIR/config"
    export XDG_DATA_HOME="$TMPDIR/data"
    export XDG_CACHE_HOME="$TMPDIR/cache"
    export XDG_STATE_HOME="$TMPDIR/state"
    unset DISPLAY WAYLAND_DISPLAY COLORLISP_NATIVE_LIBRARY
    mkdir -p "$HOME" "$TMPDIR/profile/bin"
    ln -s "${bundle}/bin/aui" "$TMPDIR/profile/bin/aui"
    test ! -L "${bundle}/bin/aui"
    env PATH=/no-host-commands "$TMPDIR/profile/bin/aui" --help > "$TMPDIR/help"
    env PATH=/no-host-commands "$TMPDIR/profile/bin/aui" --version > "$TMPDIR/version"
    test -s "$TMPDIR/help"
    test -s "$TMPDIR/version"
    test "$(readlink "${renamed}/bin/autolith")" = "$(readlink "${renamed}/bin/autolith-nix-probe")"
    test -x "${renamed}/bin/autolith-nix-probed"
    while IFS= read -r file; do
      test -s "${bundle}/$file"
    done < "${bundle}/share/aui/manifest"
    mkdir -p "$out"
    ln -s "${autolith}" "$out/headless"
    ${pkgs.lib.optionalString isLinux ''
      ${nativeEnvironment}
      AUI_RELEASE_ROOT="${bundle}" LIGHTFAST_LIBRARY="${bundle}/lib/aui/liblightfast${sharedLibrary}" \
        xvfb-run -a "${resourceProbe}"
      xvfb-run -a "$TMPDIR/profile/bin/aui" --demo --size 1200x800 --shot "$TMPDIR/demo.png"
      test -s "$TMPDIR/demo.png"
      install -m644 "$TMPDIR/demo.png" "$out/demo.png"
    ''}
  ''
