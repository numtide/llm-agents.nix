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
    runtimeEnv = {
      CI_SCRIPTS = ciScripts;
      UPDATE_ITEMS = updateItems;
      # Each update evaluates the flake, so this bounds the memory of a run.
      UPDATE_JOBS = "8";
    };
    text = builtins.readFile ./nixbot-update.sh;
  };

  # Companions are bumped by the update of their primary package.
  companions = lib.concatMap (
    dir:
    let
      file = ../packages + "/${dir}/update-companions";
    in
    lib.optionals (builtins.pathExists file) (
      lib.filter (line: line != "" && !lib.hasPrefix "#" line) (
        map lib.trim (lib.splitString "\n" (builtins.readFile file))
      )
    )
  ) (builtins.attrNames (builtins.readDir ../packages));

  updatedPackages = lib.filterAttrs (
    name: pkg: pkg ? version && !(pkg.passthru.skipUpdate or false) && !lib.elem name companions
  ) packages;

  flakeInputs = lib.remove "root" (builtins.attrNames (lib.importJSON ../flake.lock).nodes);

  updateItems = pkgs.writeText "update-items" (
    lib.concatMapStrings (name: "package ${name}\n") (builtins.attrNames updatedPackages)
    + lib.concatMapStrings (name: "flake-input ${name}\n") flakeInputs
  );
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
    # One effect for all updates: nixbot would start one effect per package all at once.
    outputs.effects.all = mkEffect {
      name = "update-all";
      # Client ID and private key of the App that opens the pull requests.
      secretsMap.app = "update-app";
      # bubblewrap cannot nest the updater sandbox as a capability-less root.
      virtualUid = 1000;
      effectScript = "${lib.getExe nixbotUpdate} all ${toString primaryRepo.owner}/${primaryRepo.name}";
    };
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
