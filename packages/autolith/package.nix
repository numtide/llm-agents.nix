{
  mkUpdater,
  lib,
  pkgs,
  flake,
}:

let
  versionData = lib.importJSON ./hashes.json;
  inherit (versionData) version;

  # Upstream's nix/package.nix reads its dependency locks from the source, so
  # the source has to exist at evaluation time; a derivation would need IFD.
  src = builtins.fetchTree {
    type = "github";
    owner = "lambda-symbolics";
    repo = "autolith";
    inherit (versionData) rev narHash;
  };

  craneSrc = builtins.fetchTree {
    type = "github";
    owner = "ipetkov";
    repo = "crane";
    inherit (versionData.crane) rev narHash;
  };
  crane.mkLib = pkgs: import craneSrc { inherit pkgs; };

  upstream = import "${src}/nix/package.nix" {
    inherit src crane;
    pkgs = pkgs // {
      inherit sbcl;
      # cargoSetupHook forbids the vendored libgit2 that fff-c relies on
      rustPlatform = pkgs.rustPlatform // {
        buildRustPackage =
          args:
          pkgs.rustPlatform.buildRustPackage (
            args // { buildInputs = args.buildInputs or [ ] ++ [ pkgs.libgit2 ]; }
          );
      };
    };
  };

  # Empty entries are meaningful in ASDF's search paths, but makeBinaryWrapper
  # rejects them for --prefix.
  sbcl = pkgs.sbcl // {
    withPackages =
      f:
      (pkgs.sbcl.withPackages f).overrideAttrs (old: {
        installPhase =
          lib.replaceStrings
            [ "--prefix CL_SOURCE_REGISTRY :" "--prefix ASDF_OUTPUT_TRANSLATIONS :" ]
            [ "--set CL_SOURCE_REGISTRY" "--set ASDF_OUTPUT_TRANSLATIONS" ]
            old.installPhase;
      });
  };
in
upstream.overrideAttrs (old: {
  name = "autolith-${version}";
  inherit version;

  passthru = old.passthru // {
    category = "AI Assistants";
    updater = mkUpdater { kind = "script"; };
  };

  meta = old.meta // {
    description = "Live, self-modifying Common Lisp AI agent";
    homepage = "https://github.com/lambda-symbolics/autolith";
    changelog = "https://github.com/lambda-symbolics/autolith/releases/tag/v${version}";
    license = lib.licenses.isc;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ luciusmagn ];
  };
})
