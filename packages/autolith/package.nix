{
  mkUpdater,
  lib,
  pkgs,
  flake,
  fetchFromGitHub,
}:

let
  versionData = lib.importJSON ./hashes.json;
  inherit (versionData) version;

  src = fetchFromGitHub {
    owner = "lambda-symbolics";
    repo = "autolith";
    tag = "v${version}";
    inherit (versionData) hash;
  };

  # Upstream builds this from its flake input with crane, which would have to
  # exist at evaluation time. The Lisp binding and the native library must
  # come from the same revision, so reuse the binding's pin.
  defingerprinterSrc = fetchFromGitHub {
    inherit ((import ./upstream/nix/sources.nix).releases.defingerprinter.github)
      owner
      repo
      rev
      hash
      ;
  };
  defingerprinter = {
    inherit (defingerprinterSrc) rev outPath;
    packages.${pkgs.stdenv.hostPlatform.system}.default = pkgs.callPackage ./defingerprinter.nix {
      src = defingerprinterSrc;
      cargoHash = versionData.defingerprinterCargoHash;
    };
  };

  # update.py copies upstream's nix/ and the files it reads at evaluation
  # time into ./upstream, so that importing them needs no IFD.
  upstream = import ./upstream/nix/package.nix {
    inherit pkgs src defingerprinter;
    metadataSource = ./upstream;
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
