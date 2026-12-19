{
  lib,
  buildNpmPackage,
  cacert,
  fetchurl,
  flake,
  mkUpdater,
  nodejs_22,
  officecli,
  runCommand,
  versionCheckHook,
  versionCheckHomeHook,
}:

let
  versionData = lib.importJSON ./hashes.json;
  version = versionData.version;
  # The npm tarball ships no lockfile, so vendor one alongside the source.
  srcWithLock = runCommand "bob-shell-src-with-lock" { } ''
    mkdir -p $out
    tar -xzf ${
      fetchurl {
        url = "https://registry.npmjs.org/@ibm/bob/-/bob-${version}.tgz";
        hash = versionData.sourceHash;
      }
    } -C $out --strip-components=1
    cp ${./package-lock.json} $out/package-lock.json
  '';
in
buildNpmPackage {
  npmDepsFetcherVersion = 2;
  pname = "bob-shell";
  inherit version;
  nodejs = nodejs_22;

  src = srcWithLock;

  npmDepsHash = versionData.npmDepsHash;

  # The install scripts fetch from the network. @vscode/ripgrep resolves rgPath
  # into its prebuilt platform package and @lydell/node-pty ships prebuilt
  # platform packages; @officecli/officecli's binary is supplied in postInstall.
  npmInstallFlags = [ "--ignore-scripts" ];
  npmRebuildFlags = [ "--ignore-scripts" ];
  NPM_CONFIG_IGNORE_SCRIPTS = "true";

  # dist/ is a prebuilt bundle.
  dontNpmBuild = true;

  # Disable self-updates by default: Nix manages updates, not the tool itself.
  # A store path looks like a global npm install to Bob, so its updater would
  # run `npm install -g @ibm/bob`, which cannot replace this package.
  postPatch = ''
    substituteInPlace dist/bob.js \
      --replace-fail 'bobShell:{autoUpdate:!0,' 'bobShell:{autoUpdate:!1,'
  '';

  # The office_read/office_edit tools look for the binary @officecli/officecli
  # downloads in postinstall, and otherwise fall back to `curl | bash` from
  # d.officecli.ai. Point that lookup at the from-source build instead.
  postInstall = ''
    vendor=$out/lib/node_modules/@ibm/bob/node_modules/@officecli/officecli/vendor
    mkdir -p $vendor
    ln -s ${lib.getExe officecli} $vendor/officecli
  '';

  # Node's system CA store reads OpenSSL's compiled-in certificate directory,
  # which does not exist in nixpkgs' openssl, and warns on every start. A
  # user-set SSL_CERT_DIR wins, and SSL_CERT_FILE is still read alongside it.
  makeWrapperArgs = [
    "--set-default"
    "SSL_CERT_DIR"
    "${cacert}/etc/ssl/certs"
  ];

  doInstallCheck = true;
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];
  versionCheckProgramArg = "--version";

  passthru.category = "AI Coding Agents";
  passthru.updater = mkUpdater {
    kind = "npm";
    purl = "pkg:npm/%40ibm/bob";
  };

  meta = {
    description = "IBM Bob's AI coding agent for the terminal";
    homepage = "https://bob.ibm.com/";
    downloadPage = "https://www.npmjs.com/package/@ibm/bob?activeTab=versions";
    # Upstream publishes no public repository or per-version release notes.
    changelog = "https://bob.ibm.com/docs/shell/changelog";
    # IBM International License Agreement for Non-Warranted Programs, shipped
    # in dist/ibm-licence/license.txt.
    license = flake.lib.licenses.unfree;
    sourceProvenance = with lib.sourceTypes; [
      binaryBytecode
      binaryNativeCode
    ];
    maintainers = with lib.maintainers; [ psyclyx ];
    mainProgram = "bob";
    # Limited by officecli.
    platforms = lib.platforms.unix;
  };
}
