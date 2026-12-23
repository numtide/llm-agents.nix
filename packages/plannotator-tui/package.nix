{
  lib,
  stdenv,
  fetchFromGitHub,
  rustPlatform,
  pkg-config,
  procps,
  coreutils,
  git,
  sqlite,
  versionCheckHook,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "plannotator-tui";
  version = "0.24.0";

  src = fetchFromGitHub {
    owner = "plannotator";
    repo = "plannotator-tui";
    tag = "v${finalAttrs.version}";
    hash = "sha256-Ys6WJpspPb754aiaafxEHFOrRQ7e1gKcyXhktWwELPU=";
  };

  cargoHash = "sha256-W8QDmNy0x18rgHEbfQkTzdURy2DulItaHWJ+vf5Znss=";

  nativeBuildInputs = [ pkg-config ];

  buildInputs = [ sqlite ];

  # finds stopped git children with ps
  nativeCheckInputs = [
    git
    procps
  ];

  env.LIBSQLITE3_SYS_USE_PKG_CONFIG = "1";

  # diffs-rs needs libgit2-sys' vendored source and refuses LIBGIT2_NO_VENDOR
  dontCargoUseSystemLibs = true;

  # The darwin cc-wrapper re-quotes non-ASCII arguments as $'\303\274', which
  # breaks linking the fake herdr in a temp dir named with "ü".
  postPatch = ''
    substituteInPlace crates/plannotator-tui/tests/terminal.rs \
      --replace-fail ' ü-' ' u-'
    # the fixed test PATH has neither git nor cat in the sandbox
    substituteInPlace crates/plannotator-tui/tests/rex_hc_review.rs \
      --replace-fail '{}:/usr/bin:/bin' '{}:${
        lib.makeBinPath [
          coreutils
          git
        ]
      }'
  '';

  preCheck = ''
    export HOME=$(mktemp -d)
  '';

  # macOS reads a process's environment with the setuid /bin/ps, which the
  # sandbox does not allow.
  checkFlags = lib.optionals stdenv.hostPlatform.isDarwin [
    "--skip=agent_homes::tests::the_homes_a_child_was_started_with_are_read"
    "--skip=rex_last_tells_the_pane_the_homes_the_agent_was_started_with"
  ];

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  passthru.category = "Code Review";

  meta = {
    description = "Annotate Markdown in the terminal and send feedback to coding agents";
    homepage = "https://github.com/plannotator/plannotator-tui";
    changelog = "https://github.com/plannotator/plannotator-tui/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = [ lib.maintainers.ramblurr ];
    mainProgram = "plannotator-tui";
    platforms = lib.platforms.unix;
  };
})
