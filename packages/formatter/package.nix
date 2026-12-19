{
  flake,
  pkgs,
}:
# treefmt with config
let
  formatter = pkgs.treefmt.withConfig ./treefmt.nix;

  check =
    pkgs.runCommand "format-check"
      {
        nativeBuildInputs = [
          formatter
          pkgs.git
        ];
      }
      ''
        export HOME=$NIX_BUILD_TOP/home

        # keep timestamps so that treefmt is able to detect mtime changes
        cp --preserve=mode,timestamps -r ${flake} source
        cd source
        chmod -R u+w .
        git init --quiet
        git add .
        treefmt --no-cache
        if ! git diff --exit-code; then
          echo "-------------------------------"
          echo "aborting due to above changes ^"
          exit 1
        fi
        touch $out
      '';
in
formatter.overrideAttrs (old: {
  passthru = old.passthru // {
    hideFromDocs = true;
    # Its version is that of nixpkgs' treefmt.
    skipUpdate = true;
    tests = {
      check = check;
    };
  };
})
