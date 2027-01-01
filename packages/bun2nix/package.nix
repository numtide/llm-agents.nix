{
  lib,
  flake,
  pkgs,
}:
# bun2nix CLI from the flake input, exposed so CI pushes it to the binary
# cache and update jobs don't have to build it from source (crates.io
# rejects nix's crate downloads with 403).
#
# lazyDerivation with its own meta: the flake reads the meta of every package
# to list the names, which would download the input for all users.
let
  bun2nix = flake.inputs."bun2nix".packages.${pkgs.stdenv.hostPlatform.system}.bun2nix;
in
lib.lazyDerivation {
  derivation = bun2nix;
  meta = {
    description = "Converts bun lockfiles to Nix expressions";
    homepage = "https://github.com/nix-community/bun2nix";
    license = lib.licenses.mit;
    mainProgram = "bun2nix";
    platforms = lib.platforms.unix;
  };
  passthru = {
    inherit (bun2nix)
      pname
      version
      override
      overrideAttrs
      hook
      fetchBunDeps
      mkDerivation
      patchedDependenciesToOverrides
      writeBunApplication
      writeBunScriptBin
      ;
    passthru = (bun2nix.passthru or { }) // {
      hideFromDocs = true;
      # updated with the bun2nix flake input
      skipUpdate = true;
    };
  };
}
