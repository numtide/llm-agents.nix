{
  lib,
  fetchFromGitHub,
  rustPlatform,
  pkg-config,
  aws-lc,
  symlinkJoin,
  installAgentSkills,
  bash,
  libgit2,
  libssh2,
  oniguruma,
  openssl,
  zlib,
  versionCheckHook,
  flake,
}:
let
  # aws-lc built with prefixed symbols (NixOS/nixpkgs#581545) installs its
  # headers under include/aws-lc and ships no compat openssl.pc.
  awsLcPrefixed = !(lib.elem "openssl" (aws-lc.meta.pkgConfigModules or [ ]));
in
rustPlatform.buildRustPackage (finalAttrs: {
  pname = "tuicr";
  version = "0.31.0";

  src = fetchFromGitHub {
    owner = "agavra";
    repo = "tuicr";
    tag = "v${finalAttrs.version}";
    hash = "sha256-zz5Zk9anj0OcHkb/HDcBR6kn2HtJxanz5iksJiRRke4=";
  };

  cargoHash = "sha256-iX3Tx+/HgkuVNfvs0jLLDw1SI7nNTyKhF8v2uRqocD4=";

  nativeBuildInputs = [
    pkg-config
    installAgentSkills
  ];

  buildInputs = [
    bash
    libgit2
    libssh2
    oniguruma
    openssl
    zlib
  ]
  # Without a compat openssl.pc, aws-lc no longer shadows openssl, so
  # aws-lc-sys can find it through pkg-config.
  ++ lib.optionals awsLcPrefixed [ aws-lc ];

  env = {
    LIBSSH2_SYS_USE_PKG_CONFIG = "1";
    LIBZ_SYS_STATIC = "0";
    OPENSSL_NO_VENDOR = "1";
    RUSTONIG_SYSTEM_LIBONIG = "1";
  }
  // lib.optionalAttrs (!awsLcPrefixed) {
    # aws-lc's compat openssl.pc would shadow openssl for openssl-sys, so it
    # is not in buildInputs; its own aws-lc.pc has no Cflags to detect it by.
    AWS_LC_SYS_SYSTEM_DIR = symlinkJoin {
      name = "aws-lc-prefix";
      paths = [
        (lib.getDev aws-lc)
        (lib.getLib aws-lc)
      ];
    };
  };

  doCheck = false;

  # Keep the helper beside its wrappers; optional multiplexers remain on PATH.
  dontInstallAgentSkills = true;
  postInstall = ''
    installSkill skills/tuicr
    patchShebangs --host "$out/share/skills/tuicr/tuicr"/tuicr-wrapper*.sh
  '';

  doInstallCheck = true;
  nativeInstallCheckInputs = [ versionCheckHook ];

  postInstallCheck = ''
    skillDir="$out/share/skills/tuicr/tuicr"
    test -f "$skillDir/SKILL.md"
    test -f "$skillDir/_tuicr-common.sh"
    test ! -x "$skillDir/_tuicr-common.sh"
    for script in tuicr-wrapper{,-cmux,-zellij,-herdr}.sh; do
      test -x "$skillDir/$script"
      grep -Eq '^#!/nix/store/[^ ]+/bin/bash$' "$skillDir/$script"
      grep -Fq "$script" "$skillDir/SKILL.md"
      grep -Fq '/_tuicr-common.sh"' "$skillDir/$script"
      "$skillDir/$script" --help > /dev/null
    done
  '';

  passthru.category = "Code Review";

  meta = {
    description = "Review AI-generated diffs like a GitHub pull request, right from your terminal";
    homepage = "https://github.com/agavra/tuicr";
    changelog = "https://github.com/agavra/tuicr/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    mainProgram = "tuicr";
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    platforms = lib.platforms.unix;
    maintainers = with flake.lib.maintainers; [ ypares ];
  };
})
