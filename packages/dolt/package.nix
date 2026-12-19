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
  version = "2.8.6";
  src = fetchFromGitHub {
    owner = "dolthub";
    repo = "dolt";
    tag = "v${version}";
    hash = "sha256-Ca5YDa0lF5ZV1PWgvi/jrnq5wfxTGfmmhlKhLDCXtJo=";
  };
  vendorHash = "sha256-kY0MLLo6rgAuoOxWEuLER9uUdhlSlt79eVAVGK2FnOY=";
  passthru = (old.passthru or { }) // {
    hideFromDocs = true;
  };
})
