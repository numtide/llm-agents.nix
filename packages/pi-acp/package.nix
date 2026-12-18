{
  lib,
  buildNpmPackage,
  fetchFromGitHub,
  flake,
  makeWrapper,
  pi,
}:

buildNpmPackage rec {
  npmDepsFetcherVersion = 2;
  pname = "pi-acp";
  version = "0.0.36";

  src = fetchFromGitHub {
    owner = "svkozak";
    repo = "pi-acp";
    tag = "v${version}";
    hash = "sha256-a/96CITPWY0EablzibxhbD3H4QYusWFBbo1nSz0YZKs=";
  };

  npmDepsHash = "sha256-wxtMbJwOnQ0O6tqP5Mm3+WfCichFQf/FxPEtBtktKgg=";

  nativeBuildInputs = [ makeWrapper ];

  # The adapter spawns `pi` from PATH.
  postInstall = ''
    wrapProgram $out/bin/pi-acp --prefix PATH : ${lib.makeBinPath [ pi ]}
  '';

  passthru.category = "ACP Ecosystem";

  meta = {
    description = "ACP adapter for the pi coding agent";
    homepage = "https://github.com/svkozak/pi-acp";
    changelog = "https://github.com/svkozak/pi-acp/releases/tag/v${version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ vidhanio ];
    mainProgram = "pi-acp";
    platforms = lib.platforms.all;
  };
}
