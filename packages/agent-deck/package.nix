{
  lib,
  stdenv,
  flake,
  bash,
  python3,
  buildGo127Module,
  fetchFromGitHub,
  versionCheckHook,
  versionCheckHomeHook,
  git,
  lsof,
  ncurses,
  procps,
  tmux,
}:

buildGo127Module rec {
  pname = "agent-deck";
  version = "1.16.45";

  src = fetchFromGitHub {
    owner = "asheshgoplani";
    repo = "agent-deck";
    tag = "v${version}";
    hash = "sha256-m8+6sAz6WQD9srigh3bl1RJg4RsVq9NFRNCOmW48yWc=";
  };

  vendorHash = "sha256-S1WNs9anzzmGGMnlv8T98cB2CgTwQY+YmRWle/Js4NE=";

  subPackages = [ "cmd/agent-deck" ];

  # launch-subagent.sh tests write stub agent-deck/jq scripts with a
  # /bin/bash shebang, which is absent from the linux sandbox.
  postPatch = ''
    substituteInPlace cmd/agent-deck/fanout_hint_docs_test.go \
      --replace-fail '#!/bin/bash' '#!${lib.getExe bash}'
    # darwin's /bin/sh keeps escaped quotes inside a parameter default, so
    # the fake provider would print invalid JSON
    patchShebangs internal/provider/testdata/fake-provider.sh
  '';

  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];

  doCheck = true;

  checkFlags = [
    "-short" # OBS-01 wiring test launches the full TUI otherwise
    (
      "-skip="
      + lib.concatStringsSep "|" (
        [
          "TestValidatePluginFlags_TelegramForkAccepted" # stale hardcoded plugin catalog
          "TestValidatePluginFlags_EmptyCatalogActionableError" # leaks state from the above
          "TestVerifyPromptConsumedAfterLaunch_UnsentFirstWindow_RetryThenConsumed_OneRetry_NoWarning" # timing-sensitive
          "TestWaitForFreshOutput_UniquePeerStillReads" # timing-sensitive
          "TestHealthRemoteExecJSONParity" # needs ssh client
          "TestRecallSearch_FederatedMergesAndLabels" # sqlite "database is locked" under parallel tests
          "TestIssue2388_CapabilitiesCarryProbe" # resets PATH to /usr/bin:/bin, losing cat
          "TestIssue1576_WorktreeFinishSweepsNotifierState" # async event-bus flush races TempDir cleanup
          "TestIssue2921ClaudeLikeFakeIsGoneWhenItsCleanupReturns" # fails when its fixture skips for lack of python3
        ]
        ++ lib.optionals stdenv.hostPlatform.isDarwin [
          # lsof on live processes is denied by the sandbox
          "TestCleanupExcludesLiveProcessCWDInside"
          "TestCleanupRevalidatesRealityBeforeRemoval"
          "TestCleanupForceCannotOverrideRealityExclusions"
          "TestAskSecretNeverLeaks" # samples /proc, which darwin lacks
          # mcp-proxy polls stdin with no requested events; darwin then never
          # reports POLLHUP, so EOF behind backpressure goes unnoticed
          "TestMCPProxyEOFWithInputBackpressure"
          # sleep is the coreutils multicall binary, so tmux reports "coreutils"
          "TestDashboardHostLifecycle_RealTmux"
          "TestSessionFork_TheForkRecordsItsLaunchedTool" # no pi socket export in the darwin sandbox
        ]
        ++ lib.optionals stdenv.hostPlatform.isLinux [
          # the fake vault runs under the hardcoded PATH /usr/local/bin:/usr/bin:/bin,
          # where the linux sandbox has no tr or cat, so it never stores the value
          "TestAskSecretNeverLeaks"
          "TestAskSecretAcceptanceEndToEnd"
          "TestAskSecretRefusesExistingNameWithoutReplace"
          "TestAskDeliverAcceptsMacAppStdinBytes"
          # AGENT_DECK_HOME must sit under directories owned by the user or
          # root, but the linux sandbox's / is owned by nobody (uid 65534)
          "TestAgentDeckHome_StartupCheck"
          "TestMigratePathsCommand_AgentDeckHomeHasNothingToMigrate"
          "TestMigratePathsCommand_RefusesUnsafeAgentDeckHome"
          "TestUninstallHomeOverride_DryRunNeverListsHomeOrUnrelatedFiles"
          "TestUninstallHomeOverride_KeepDataRemovesNothingInHome"
          "TestUninstallHomeOverride_NamesDefaultDeckLeftInPlace"
          "TestUninstallHomeOverride_RealRunKeepsRecognizedNameUserDirs"
          "TestUninstallHomeOverride_RemovesNothingInHome"
          "TestVoiceHomeCachePath_FollowsAgentDeckHome"
        ]
      )
    )
  ];

  preCheck = ''
    # In preCheck, not postPatch: the installed binary must keep the provider's #!/usr/bin/env.
    patchShebangs cmd/agent-deck/testdata/fake-az-connect examples/providers/azure-vm/provider
    # Not on PATH: with python3 available, tmux-driven tests stop skipping and fail.
    substituteInPlace examples/providers/azure-vm/provider \
      --replace-fail 'python3 -I -c' '${lib.getExe python3} -I -c' \
      --replace-fail 'need python3' 'need ${lib.getExe python3}'

    # Tests refuse paths under the passwd home (/build); keep TMPDIR dot-free
    # (breaks TestSessionContextJSONGolden) and symlink-resolved for darwin.
    tmp=$(cd /tmp && pwd -P)
    export TMPDIR=$(mktemp -d "$tmp/nix-XXXXXX")
    export HOME=$(mktemp -d "$tmp/nix-XXXXXX")
    export PATH="${git}/bin:$PATH"
  '';

  nativeCheckInputs = [
    lsof
    ncurses # clear, used by the fake claude pane in the switch-settle tests
    procps
    tmux
  ];

  doInstallCheck = true;

  ldflags = [
    "-s"
    "-w"
    "-X=main.Version=${version}"
  ];

  passthru.category = "Workflow & Project Management";

  meta = with lib; {
    description = "Your AI agent command center";
    homepage = "https://github.com/asheshgoplani/agent-deck";
    changelog = "https://github.com/asheshgoplani/agent-deck/releases/tag/v${version}";
    license = lib.licenses.mit;
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    maintainers = with flake.lib.maintainers; [ garbas ];
    mainProgram = "agent-deck";
  };
}
