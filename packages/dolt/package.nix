# nixpkgs ships dolt 1.x, but gascity's managed bd/Dolt runtime requires
# Dolt >= 2.1.0. Bump the nixpkgs package; dolt 2.1.2 requires go >= 1.26.2,
# newer than nixpkgs' default Go, so build with go-bin.
{
  # pkgs.dolt is used explicitly: a `dolt` argument would resolve to this
  # package itself.
  pkgs,
  buildGoModule,
  fetchFromGitHub,
  go-bin,
}:
let
  base = pkgs.dolt.override {
    buildGoModule = buildGoModule.override { go = go-bin; };
  };
in
base.overrideAttrs (old: rec {
  version = "2.8.5";
  src = fetchFromGitHub {
    owner = "dolthub";
    repo = "dolt";
    tag = "v${version}";
    hash = "sha256-2b7n7OJjdX2WMxIz5aWhsgIty8BwWq2BCT91sYN3qP8=";
  };
  vendorHash = "sha256-8RQvFUEzewfCqWjriH1A3cAF3Hegkr7J+W2LgB7rtWc=";
  passthru = (old.passthru or { }) // {
    hideFromDocs = true;
  };
})
