# The flake reads the meta of every package to list the names, so a package
# that needs a flake input for that makes every user download the input.
{
  pkgs,
  flake,
  inputs,
  system,
}:

let
  inherit (pkgs) lib;

  refused = lib.mapAttrs (
    name: _: throw "a package needs the flake input ${name} for its meta; see packages/bun2nix"
  ) inputs;

  outputs = (import ../flake.nix).outputs (
    refused
    // {
      self = flake;
      inherit (inputs) nixpkgs;
    }
  );
in
builtins.seq (builtins.attrNames outputs.packages.${system}) (
  pkgs.runCommand "lazy-inputs-check" { } "touch $out"
)
