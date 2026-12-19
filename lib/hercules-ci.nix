# nixbot effects. mkEffect is inlined to avoid a nixbot flake input.
{
  pkgs,
  site,
  packages,
  devShell,
}:
let
  inherit (pkgs) lib;

  mkEffect =
    {
      name,
      effectScript,
      inputs ? [ ],
      # Pushable clone at $NIXBOT_EFFECT_CHECKOUT, see nixbot docs/EFFECTS.md.
      checkout ? false,
      secretsMap ? { },
      virtualUid ? null,
    }:
    pkgs.stdenvNoCC.mkDerivation (
      {
        inherit name effectScript;
        isEffect = true;
        __nixbot_effect_checkout = checkout;
        __hci_effect_fsroot_copy = pkgs.runCommand "effect-root" { } ''
          mkdir -p $out/bin $out/usr/bin
          ln -s ${lib.getExe pkgs.bash} $out/bin/sh
          ln -s ${pkgs.coreutils}/bin/env $out/usr/bin/env
        '';
        secretsMap = builtins.toJSON secretsMap;
        nativeBuildInputs = [ pkgs.cacert ] ++ inputs;
        phases = [
          "initPhase"
          "effectPhase"
        ];
        initPhase = ''
          exec </dev/null
          export HOME=/build/home
          mkdir -p "$HOME"
        '';
        effectPhase = ''eval "$effectScript"'';
      }
      // lib.optionalAttrs (virtualUid != null) { __hci_effect_virtual_uid = virtualUid; }
    );

  # Keep eval/build of the effect closure green on non-main branches.
  runIf =
    condition: effect:
    if condition then
      { run = effect; }
    else
      {
        dependencies = effect.inputDerivation // {
          isEffect = false;
          buildDependenciesOnly = true;
        };
      };

  ciScripts = pkgs.runCommand "update-ci-scripts" { } ''
    cp -r ${../.github/ci} $out
    chmod -R +w $out
    cp -r ${../scripts/updater} $out/updater
  '';

  nixbotUpdate = pkgs.writeShellApplication {
    name = "nixbot-update";
    runtimeInputs = map (p: p.bin or p.out or p) devShell.nativeBuildInputs ++ [
      pkgs.git
      pkgs.jq
      pkgs.nix
      pkgs.openssl
      pkgs.python3
    ];
    runtimeEnv.CI_SCRIPTS = ciScripts;
    text = builtins.readFile ./nixbot-update.sh;
  };

  # Updates that outgrow the 15-minute limit of GitHub's ubuntu-slim runners.
  nixbotUpdated = lib.filterAttrs (_: pkg: pkg.passthru.updateOnNixbot or false) packages;
in
{ primaryRepo, ... }:
{
  onSchedule.update = {
    when = {
      hour = [
        0
        4
        18
        21
      ];
      minute = 0;
    };
    outputs.effects = lib.mapAttrs (
      name: _:
      mkEffect {
        name = "update-${name}";
        # Client ID and private key of the App that update.yml opens its pull requests as.
        secretsMap.app = "update-app";
        # bubblewrap cannot nest the updater sandbox as a capability-less root.
        virtualUid = 1000;
        effectScript = "${lib.getExe nixbotUpdate} ${name} ${toString primaryRepo.owner}/${primaryRepo.name}";
      }
    ) nixbotUpdated;
  };

  onPush.default.outputs.effects.gh-pages = runIf ((primaryRepo.branch or null) == "main") (mkEffect {
    name = "gh-pages";
    checkout = true;
    inputs = [ pkgs.git ];
    effectScript = ''
      cd "$NIXBOT_EFFECT_CHECKOUT"
      git config user.email "nixbot@numtide.com"
      git config user.name "nixbot"
      # History of generated files is not worth keeping.
      git checkout -q --orphan gh-pages
      git rm -rfq .
      cp -r --no-preserve=mode,ownership ${site}/share/llm-agents-site/. .
      git add -A
      git commit -q -m "Deploy site for ${primaryRepo.rev}"
      git push -f origin gh-pages
    '';
  });
}
