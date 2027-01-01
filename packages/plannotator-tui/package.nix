{
  lib,
  stdenv,
  fetchFromGitHub,
  rustPlatform,
  pkg-config,
  procps,
  git,
  sqlite,
  versionCheckHook,
}:
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "plannotator-tui";
  version = "0.27.1";

  src = fetchFromGitHub {
    owner = "plannotator";
    repo = "plannotator-tui";
    tag = "v${finalAttrs.version}";
    hash = "sha256-cp/vTUIcffnRft5mkewzY8Eao9fNnXDcAOz1ucjzcHA=";
  };

  cargoHash = "sha256-6DyATBcjDhkLfbcaObza8eF/PlU4v2ipDo8G4NJY3HY=";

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
  #
  # The grok tests name their temp dir after the number of lines they write, so
  # two tests with six lines each share one and can read each other's text.
  postPatch = ''
    substituteInPlace crates/plannotator-tui/tests/terminal.rs \
      --replace-fail ' ü-' ' u-'
    substituteInPlace crates/plannotator-tui-hosts/tests/grok/updates.rs \
      --replace-fail '{}-{}", std::process::id(), lines.len()' '{}-{:?}", std::process::id(), std::thread::current().id()'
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
