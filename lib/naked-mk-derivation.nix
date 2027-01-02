# stdenv.mkDerivation for the thousands of bun-pkg-* derivations of bun2nix:
# they differ only in a few plain strings, so evaluate the stdenv part once.
# Same derivations as stdenv.mkDerivation.
#
# Args are closed on purpose, like in naked-fetchurl.nix: what bun2nix passes
# needs no more processing than here, anything else fails loudly.
{ lib, stdenv }:
let
  common = (stdenv.mkDerivation { name = "bun-pkg"; }).drvAttrs;
in
{
  name,
  nativeBuildInputs,
  phases,
  extractPhase,
  patchPhase,
  cacheEntryPhase,
  preferLocalBuild,
  allowSubstitutes,
}:
derivation (
  common
  // {
    name = lib.strings.sanitizeDerivationName name;
    nativeBuildInputs = map lib.getDev nativeBuildInputs;
    inherit
      phases
      extractPhase
      patchPhase
      cacheEntryPhase
      preferLocalBuild
      allowSubstitutes
      ;
  }
)
