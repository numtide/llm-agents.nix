{
  mkUpdater,
  lib,
  stdenv,
  callPackage,
  runCommand,
  makeWrapper,
  hermes-agent-unwrapped ? callPackage ./unwrapped.nix { },
  extras ? null,
  extraPythonPackages ? _: [ ],
}:

let
  defaultExtras = [
    "anthropic"
    "mistral"
    "bedrock"
    "mcp"
    "acp"
    "exa"
    "firecrawl"
    "parallel-web"
    "ddgs"
    "fal"
    "edge-tts"
    "tts-premium"
    "voice"
    "messaging"
    "matrix"
    "modal"
  ];

  # Adapters swallow ImportError (#4175); acp_adapter needs the pre-0.11 ACP schema (#7650).
  importChecks = {
    acp = [ "acp_adapter.gateway_server" ];
    messaging = [
      "slack_bolt"
      "discord"
      "telegram.ext"
    ];
  }
  // lib.optionalAttrs stdenv.hostPlatform.isLinux {
    matrix = [
      "mautrix.crypto"
      "asyncpg"
      "aiosqlite"
    ];
  };

  entryPoints = {
    hermes = "hermes_cli.main";
    hermes-agent = "agent.legacy_cli";
    hermes-acp = "acp_adapter.entry";
  };

  mkHermes = lib.makeOverridable (
    {
      hermes-agent-unwrapped,
      extras,
      extraPythonPackages,
    }:
    let
      unwrapped = hermes-agent-unwrapped;
      inherit (unwrapped) version optional-dependencies python;
      sitePackages = "${unwrapped}/${python.sitePackages}";
      useUnwrapped =
        attr: _:
        throw "hermes-agent only wraps Hermes; override hermes-agent-unwrapped = hermes-agent.unwrapped.${attr} ... instead";
      unknown = lib.subtractLists (lib.attrNames optional-dependencies) extras;
      env = python.withPackages (
        ps:
        unwrapped.dependencies
        ++ lib.concatMap (name: optional-dependencies.${name}) extras
        ++ extraPythonPackages ps
      );
      imports = lib.concatMap (name: importChecks.${name} or [ ]) extras;
      installStamp = unwrapped.mkInstallStamp [
        "${env}/${python.sitePackages}"
        sitePackages
      ];
      # Like .hermes-wrapped, but argv[0] names this wrapper so relaunches keep the environment.
      entryScript = name: module: ''
        cat > $out/libexec/hermes-agent/${name} <<EOF
        #!${env}/bin/python3
        import site
        import sys
        site.addsitedir("${sitePackages}")
        sys.argv[0] = "$out/bin/${name}"
        from ${module} import main
        sys.exit(main())
        EOF
        chmod +x $out/libexec/hermes-agent/${name}
        makeWrapper $out/libexec/hermes-agent/${name} $out/bin/${name} \
          --set HERMES_INSTALL_ROOT "$out/libexec/hermes-agent/install-root" \
          ${lib.escapeShellArgs (
            unwrapped.wrapperArgs {
              out = unwrapped;
              inherit env;
            }
          )}
      '';
    in
    assert lib.assertMsg (unknown == [ ])
      "hermes-agent: unknown extras: ${toString unknown}; available: ${toString (lib.attrNames optional-dependencies)}";
    runCommand "hermes-agent-${version}"
      {
        nativeBuildInputs = [ makeWrapper ];
        passthru = unwrapped.passthru // {
          inherit
            version
            extras
            defaultExtras
            unwrapped
            installStamp
            ;
          inherit (unwrapped) src;
          pythonEnv = env;
          updater = mkUpdater { kind = "script"; };
          withPythonPackages =
            f:
            mkHermes {
              inherit hermes-agent-unwrapped extras;
              extraPythonPackages = ps: extraPythonPackages ps ++ f ps;
            };
          overrideAttrs = useUnwrapped "overrideAttrs";
          overridePythonAttrs = useUnwrapped "overridePythonAttrs";
        };
        inherit (unwrapped) meta;
      }
      ''
        mkdir -p $out/bin $out/libexec/hermes-agent/install-root
        for item in ${sitePackages}/*; do
          name=$(basename "$item")
          if [ "$name" != "install-stamp.json" ]; then
            ln -s "$item" "$out/libexec/hermes-agent/install-root/$name"
          fi
        done
        ln -s ${installStamp} "$out/libexec/hermes-agent/install-root/install-stamp.json"
        ${lib.concatStrings (lib.mapAttrsToList entryScript entryPoints)}
        ln -s ${unwrapped}/share $out/share

        ${python.interpreter} - ${lib.escapeShellArgs (lib.attrNames optional-dependencies)} <<'EOF'
        import sys
        import tomllib
        with open("${unwrapped.src}/pyproject.toml", "rb") as f:
            upstream = tomllib.load(f)["project"]["optional-dependencies"]
        stale = [name for name in sys.argv[1:] if name not in upstream]
        if stale:
            sys.exit(f"extras no longer upstream: {stale}")
        EOF
        ${lib.optionalString (imports != [ ]) ''
          PYTHONPATH=${sitePackages} ${env}/bin/python3 -c ${lib.escapeShellArg "import ${lib.concatStringsSep ", " imports}"}
        ''}
        HOME=$TMPDIR $out/bin/hermes --version | grep -F ${version}
        grep -q HERMES_INSTALL_ROOT $out/bin/hermes
        HOME=$TMPDIR \
          HERMES_INSTALL_ROOT="$out/libexec/hermes-agent/install-root" \
          PYTHONPATH=${sitePackages} \
          ${env}/bin/python3 - "${env}/${python.sitePackages}" "${sitePackages}" ${lib.boolToString (builtins.elem "anthropic" extras)} <<'EOF'
        import pathlib
        import subprocess
        import sys
        import tempfile
        from hermes_cli._launchers import runtime_command
        from pm.nix_admission import NixPackage, nix_package
        from pm.paths import install_root

        env_site, unwrapped_site, has_anthropic = sys.argv[1:]
        expected = NixPackage((env_site, unwrapped_site))
        actual = nix_package()
        assert actual == expected, f"unexpected nix_package(): {actual!r} != {expected!r}"
        with tempfile.TemporaryDirectory() as tmp:
            root = pathlib.Path(tmp)
            ok = root / "ok"
            ok.mkdir()
            (ok / "plugin.yaml").write_text("name: ok\npython_dependencies:\n  - httpx\n", encoding="utf-8")
            bad = root / "bad"
            bad.mkdir()
            (bad / "plugin.yaml").write_text("name: bad\npython_dependencies:\n  - nonexistent-pkg-for-nix-check\n", encoding="utf-8")
            assert actual.missing((), [ok]) == []
            assert actual.missing((), [bad]) == ["nonexistent-pkg-for-nix-check (plugin 'bad')"]
            if has_anthropic == "true":
                anth = root / "anth"
                anth.mkdir()
                (anth / "plugin.yaml").write_text("name: anth\npython_dependencies:\n  - anthropic\n", encoding="utf-8")
                assert actual.missing((), [anth]) == []
        subprocess.run(runtime_command(install_root(), code="import hermes_bootstrap"), check=True)
        EOF
      ''
  );
in
mkHermes {
  inherit hermes-agent-unwrapped extraPythonPackages;
  extras = if extras == null then defaultExtras else extras;
}
