{ pkgs, lib, ... }:
let
  mypy-check = pkgs.writeShellApplication {
    name = "mypy-check";
    runtimeInputs = [
      pkgs.mypy
      pkgs.findutils
      pkgs.python3Packages.pyelftools
    ];
    text = builtins.readFile ./../../scripts/check.sh;
  };

  # Like writeShellApplication, but for Nushell: nu shebang, runtimeInputs on
  # PATH, build-time nu-check parse validation.
  writeNushellApplication =
    {
      name,
      text,
      runtimeInputs ? [ ],
    }:
    pkgs.writeTextFile {
      inherit name;
      executable = true;
      destination = "/bin/${name}";
      text = ''
        #!${lib.getExe pkgs.nushell}
      ''
      + lib.optionalString (runtimeInputs != [ ]) ''
        $env.PATH = ("${lib.makeBinPath runtimeInputs}" | split row (char esep) | append $env.PATH)
      ''
      + "\n"
      + text;
      checkPhase = ''
        ${lib.getExe pkgs.nushell} --no-config-file --commands "nu-check --debug $target | ignore"
      '';
    };

  # Must not be named "nu-check": that would shadow the nushell builtin the
  # script itself calls.
  nu-parse-check = writeNushellApplication {
    name = "nu-parse-check";
    text = builtins.readFile ./../../scripts/treefmt-nu-check.nu;
  };
in
{
  runtimeInputs = [
    pkgs.ast-grep
    pkgs.deadnix
    pkgs.mdformat
    pkgs.nixfmt
    pkgs.ruff
    pkgs.shellcheck
    pkgs.shfmt
    pkgs.taplo
    pkgs.yamlfmt
  ];

  settings.tree-root-file = "flake.lock";

  # Vendored code stays identical to upstream.
  settings.excludes = [ "packages/*/upstream/*" ];

  settings.formatter = {
    deadnix = {
      command = "deadnix";
      options = [ "--edit" ];
      includes = [ "*.nix" ];
      pipeline = "nix";
      priority = 1;
    };
    nixfmt = {
      command = "nixfmt";
      includes = [ "*.nix" ];
      pipeline = "nix";
      priority = 2;
    };

    mdformat = {
      command = "mdformat";
      includes = [ "*.md" ];
    };

    shellcheck = {
      command = "shellcheck";
      includes = [
        "*.sh"
        "*.envrc"
      ];
      pipeline = "shell";
      priority = 1;
    };
    shfmt = {
      command = "shfmt";
      options = [
        "-w"
        "-i"
        "2"
      ];
      includes = [
        "*.sh"
        "*.envrc"
      ];
      pipeline = "shell";
      priority = 2;
    };

    taplo = {
      command = "taplo";
      options = [ "format" ];
      includes = [ "*.toml" ];
    };
    yamlfmt = {
      command = "yamlfmt";
      includes = [
        "*.yaml"
        "*.yml"
      ];
    };

    # Python formatting and linting
    ruff-check = {
      command = "ruff";
      options = [
        "check"
        "--fix"
      ];
      includes = [ "*.py" ];
      pipeline = "python";
      priority = 1;
    };
    ruff-format = {
      command = "ruff";
      options = [ "format" ];
      includes = [ "*.py" ];
      pipeline = "python";
      priority = 2;
    };

    # ast-grep lint rules (../../rules via sgconfig.yml at project root) for
    # anti-patterns Nix evaluation won't reject; check-only, no rewrites.
    ast-grep-check = {
      command = "ast-grep";
      options = [
        "scan"
        "--error"
      ];
      includes = [
        "*.nix"
        "*.py"
      ];
    };

    # Custom mypy check that handles our update.py scripts correctly
    mypy-check = {
      command = "${mypy-check}/bin/mypy-check";
      includes = [ "*.py" ];
      pipeline = "python";
      priority = 3;
    };

    # Nushell has no mature formatter yet, so parse-check only
    nu-check = {
      command = "${nu-parse-check}/bin/nu-parse-check";
      includes = [ "*.nu" ];
    };
  };
}
