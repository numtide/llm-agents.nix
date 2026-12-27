{
  pkgs,
  src,
  # The defingerprinter flake. Evaluation reads it only if
  # defingerprinterSupported is true.
  defingerprinter ? null,
  # If this is false, the package skips the defingerprinter native library
  # and its Rust build. Autolith then runs without the library.
  defingerprinterSupported ? true,
  # Evaluation reads the version and lock files from this path. A Nix path
  # value has no store context, so evaluation reads the files without first
  # adding a store path. A src that a derivation builds needs a path here,
  # because evaluation cannot read derivation outputs.
  metadataSource ? src,
  # Packagers that ship Autolith under another name set these defaults in the
  # launcher. Nonempty AUTOLITH_* environment variables override these defaults.
  directoryName ? null,
  productName ? null,
  commandName ? null,
  siteConfigRoot ? null,
}:

let
  lib = pkgs.lib;
  inherit (pkgs.stdenv.hostPlatform.extensions) sharedLibrary;
  # In this nixpkgs, pkgs.bash is the interactive shell with readline and
  # ncurses. Scripts need only the non-interactive one, which
  # writeShellApplication already uses.
  bash = pkgs.bashNonInteractive;

  # Autolith runs Git only on local repositories to record source provenance.
  # This build drops what that use never reaches:
  # - Translations. Without them, git-sh-i18n always selects its fallthrough
  #   scheme, so its gettext path is dead and its reference can go.
  # - Transport over HTTP. NO_CURL removes curl and its libraries.
  # - The contrib examples and the links to them, which pull in interactive
  #   bash.
  # - Servers, mail, Scalar and the Tk interfaces.
  # The binary cache has no such build, so skip the long Git test suite.
  gitMinimal =
    (pkgs.gitMinimal.override {
      nlsSupport = false;
      doInstallCheck = false;
    }).overrideAttrs
      (old: {
        buildInputs = builtins.filter (input: (input.pname or "") != "curl") old.buildInputs;
        makeFlags = old.makeFlags ++ [ "NO_CURL=1" ];
        nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.removeReferencesTo ];
        # Removing files before the fixup phase keeps the debug output free of
        # links to them.
        postInstall = (old.postInstall or "") + ''
          rm -rf "$out/share/git/contrib" "$out/bin/git-jump" \
            "$out/share/bash-completion/completions/git-prompt.sh" \
            "$out/share/git-gui" "$out/share/gitk"
          for program in scalar git-shell git-http-backend git-cvsserver; do
            rm -f "$out/bin/$program" "$out/libexec/git-core/$program"
          done
          rm -f "$out/libexec/git-core/git-imap-send" \
            "$out/libexec/git-core/git-citool" \
            "$out/libexec/git-core/git-gui--askpass" \
            "$out/libexec/git-core/git-gui--askyesno"
          # The two git executables are identical copies.
          cmp "$out/bin/git" "$out/libexec/git-core/git"
          ln -sf ../libexec/git-core/git "$out/bin/git"
          if find "$out" -xtype l | grep .; then
            echo "The Git output contains dangling links." >&2
            exit 1
          fi
        '';
        postFixup = (old.postFixup or "") + ''
          grep -q '^GIT_INTERNAL_GETTEXT_SH_SCHEME=fallthrough$' \
            "$out/libexec/git-core/git-sh-i18n"
          remove-references-to -t ${pkgs.gettext} "$out/libexec/git-core/git-sh-i18n"
        '';
      });

  # Build SBCL with the default generational collector, as the release runtime
  # does. nixpkgs selects the mark-region collector, whose saved cores are
  # mostly zero-filled pages: an empty core is 109 MiB rather than 33 MiB.
  # The binary cache has no such build, and the SBCL test suite would add
  # about an hour to each CI build, so the build skips it.
  sbcl = pkgs.wrapLisp {
    pkg = pkgs.sbcl.overrideAttrs {
      markRegionGC = false;
      doCheck = false;
    };
    faslExt = "fasl";
    # These flags repeat the ones nixpkgs gives its own SBCL wrapper.
    flags = [
      "--dynamic-space-size"
      "3000"
    ];
  };
  minimumSbclVersion = lib.removeSuffix "\n" (
    builtins.readFile (metadataSource + "/sbcl-minimum.version")
  );
  fffSourceCommit = lib.removeSuffix "\n" (builtins.readFile (metadataSource + "/native/fff/commit"));

  # The Lisp dependency graph comes from qlfile.lock through
  # script/lock-nix-sources.lisp. That script writes nix/sources.nix, which
  # holds the source, the systems and the Lisp dependencies of every release
  # that Autolith loads. Evaluation fails while the two files disagree, so
  # nothing in the graph is edited by hand.
  lispSources = import ./sources.nix;
  lispSourcesCurrent =
    builtins.hashFile "sha256" (metadataSource + "/qlfile.lock") == lispSources.lock;

  # A locked source is a fixed-output derivation, so evaluation downloads
  # nothing, and a substituted package never needs its sources at all.
  releaseSource =
    release:
    if release ? github then
      pkgs.fetchFromGitHub {
        inherit (release.github)
          owner
          repo
          rev
          hash
          ;
      }
    else
      pkgs.fetchzip { inherit (release) url hash; };

  # Build settings that a release needs beyond its source and its Lisp
  # dependencies. Each function receives the generated settings.
  releaseOverrides = {
    "cl+ssl" = _: { nativeLibs = [ pkgs.openssl ]; };
    # The Quicklisp archive of NYAML includes dangling symlinks in its unused
    # test data.
    nyaml = _: {
      postInstall = ''
        rm -rf "$out/test/yaml-test-suite-data"
      '';
    };
    # ColorLisp loads its bundled library if COLORLISP_NATIVE_LIBRARY is unset.
    # It cannot build one, because the grammar sources are absent.
    colorlisp = _: {
      src = colorlispLispSource;
      postInstall = ''
        ln -s "${colorlispNativeLibrary}/lib/libcolorlisp-tree-sitter${sharedLibrary}" \
          "$out/native/libcolorlisp-tree-sitter.so"
      '';
    };
  };

  # The nixpkgs builder compiles from $src and copies the build directory with
  # the FASLs to $out. The FASLs then name their source files under $src, so
  # the closure holds every source twice. These phases copy the sources to
  # $out first and compile them there. The FASLs then name the copies.
  buildLispSystem =
    args:
    let
      systemsPattern = lib.concatMapStringsSep "\\|" (lib.replaceStrings
        [ "." "+" ]
        [ "[.]" "[+]" ]
      ) args.systems;
      # The build runs the Lisp program that the derivation records.
      lisp = "${system.pkg}/bin/${system.program} ${toString system.flags}";
      system = sbcl.buildASDFSystem (
        args
        // {
          buildPhase = ''
            runHook preBuild
            mkdir -p "$out"
            cp -r * "$out"
            export CL_SOURCE_REGISTRY="$CL_SOURCE_REGISTRY:$out//"
            export ASDF_OUTPUT_TRANSLATIONS="${builtins.storeDir}:${builtins.storeDir}"
            ${lisp} < "$buildScript"
            runHook postBuild
          '';
          # The output keeps only the system definitions that the build compiled,
          # as in the nixpkgs install phase.
          installPhase = ''
            runHook preInstall
            find "$out" -name '*.asd' \
              | grep -v '/\(${systemsPattern}\)[.]asd$' \
              | xargs rm -f || true
            runHook postInstall
          '';
        }
      );
    in
    system;

  # Build every release of RELEASES, with each Lisp dependency from the same set.
  lispReleaseSet =
    releases:
    lib.fix (
      self:
      lib.mapAttrs (
        name: release:
        let
          settings = {
            pname = name;
            inherit (release) version systems;
            src = releaseSource release;
            lispLibs = map (dependency: self.${dependency}) release.lispLibs;
          };
        in
        buildLispSystem (settings // (releaseOverrides.${name} or (_: { })) settings)
      ) releases
    );

  # The test releases add FiveAM and change no release of the package, so the
  # derivations that the two sets share are the same.
  lispReleases = lispReleaseSet lispSources.releases;
  testLispReleases = lispReleaseSet (lispSources.releases // lispSources.testReleases);

  # The flake input supplies the native library and the Lisp tests. The
  # generated graph supplies the Lisp binding, so both must name one rev.
  defingerprinterSource =
    let
      locked = lispSources.releases.defingerprinter.github.rev;
    in
    assert lib.assertMsg (
      defingerprinter.rev == locked
    ) "The defingerprinter flake input must use rev ${locked} from qlfile.lock.";
    defingerprinter;

  # The upstream postInstall moves the library to $lib before crane strips the
  # vendored crate paths from $out. Those paths in the library would keep every
  # crate source in the closure. Remove this override once upstream strips the
  # references from every output.
  defingerprinterNative =
    if defingerprinterSupported then
      defingerprinterSource.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
        postInstall = (old.postInstall or "") + ''
          removeReferencesToVendoredSources "$lib" "$cargoVendorDir"
          removeReferencesToVendoredSources "$bin" "$cargoVendorDir"
        '';
      })
    else
      null;

  defingerprinterChecks =
    pkgs.runCommand "autolith-defingerprinter-checks"
      {
        nativeBuildInputs = [ (sbcl.withPackages (_: [ lispReleases.defingerprinter ])) ];
      }
      ''
        export HOME="$TMPDIR/home"
        mkdir -p "$HOME"
        export DEFINGERPRINTER_LIBRARY="${defingerprinterNative.lib}/lib/libdefingerprinter${sharedLibrary}"
        # ASDF loading must not open the native library before explicit consent.
        sbcl --noinform --no-sysinit --no-userinit --non-interactive \
          --eval '(require :asdf)' \
          --eval '(asdf:load-system :defingerprinter)' \
          --eval '(assert (null defingerprinter::*library*))' \
          --eval '(assert (null defingerprinter::*library-path*))' \
          --load "${defingerprinterSource}/tests/cffi.lisp" \
          --eval '(defingerprinter-tests:run-tests)'
        touch "$out"
      '';

  colorlispSource = releaseSource lispSources.releases.colorlisp;

  colorlispNativeLibrary = pkgs.callPackage ./colorlisp-native.nix {
    inherit (lispSources.releases.colorlisp) version;
    src = colorlispSource;
  };

  # The Lisp system needs only its code, highlight queries and licenses. The
  # Lisp build copies its source tree into its output, so this tree leaves out
  # the C sources of the vendored grammars.
  colorlispLispSource = pkgs.runCommand "colorlisp-lisp-source" { } ''
    cp -R ${colorlispSource} "$out"
    chmod -R u+w "$out"
    rm -r "$out/vendor/grammars" "$out/vendor/tree-sitter" "$out/vendor/common"
  '';

  clExecSandboxSource = releaseSource lispSources.releases.cl-exec-sandbox;

  sandboxHelper = pkgs.callPackage ./sandbox-helper.nix {
    src = clExecSandboxSource;
  };

  fffLibrary = pkgs.callPackage ./fff.nix { commit = fffSourceCommit; };

  autolithSystem = buildLispSystem {
    pname = "autolith";
    version = lib.removeSuffix "\n" (builtins.readFile (metadataSource + "/VERSION"));
    inherit src;
    systems = [
      "autolith"
      "autolith/tui"
      "autolith/acp"
      "autolith-structural"
      "autolith-debug"
      "autolith-lsp"
      "autolith-emacs"
    ];
    lispLibs = map (name: lispReleases.${name}) lispSources.packageLibs;
    nativeBuildInputs = [ gitMinimal ];

    postInstall = ''
      # Clients can start the daemon directly from the source tree.
      for launcher in autolith autolithd; do
        substituteInPlace "$out/bin/$launcher" \
          --replace-fail '#!/usr/bin/env bash' '#!${bash}/bin/bash'
      done

      rm -f "$out/.gitignore"
      cp ${src}/.gitignore "$out/.gitignore"
      chmod u+w "$out/.gitignore"
      printf '\n/nix-support/\n' >> "$out/.gitignore"

      # Autolith records source provenance with Git. Flake source archives do
      # not contain .git, so create a deterministic, read-only repository.
      # The empty template omits the sample hooks, which would keep Perl alive.
      git init --quiet --template= --initial-branch=master "$out"
      git -C "$out" config user.name "Autolith Nix build"
      git -C "$out" config user.email "nix-build@localhost"
      git -C "$out" config gc.auto 0
      git -C "$out" config maintenance.auto false
      git -C "$out" add --all
      GIT_AUTHOR_DATE='2000-01-01T00:00:00Z' \
        GIT_COMMITTER_DATE='2000-01-01T00:00:00Z' \
        git -C "$out" commit --quiet --message "Autolith source"

      # A stat-less index does not need refreshing when Git reads it from the
      # immutable Nix store at runtime.
      rm "$out/.git/index"
      git -C "$out" read-tree HEAD

      # Pack synchronously before Nix scans the output. Background maintenance
      # can otherwise remove loose objects during the fixup phase.
      git -C "$out" gc --quiet --prune=now
    '';
  };

  # The package and its tests load these releases. FiveAM and the other test
  # dependencies are development dependencies, so the package never
  # contains them.
  developmentLispLibs = map (name: testLispReleases.${name}) (
    lib.unique (lispSources.packageLibs ++ lispSources.testLibs)
  );

  # The development shell loads Autolith from the checkout and every
  # dependency from the store, with the FASLs that the store already holds.
  developmentRuntime = sbcl.withPackages (_: developmentLispLibs);

  # Only the flake's checks load the test system. The package holds its
  # sources, and the checks compile them on top of the packaged FASLs.
  testRuntime = sbcl.withPackages (_: developmentLispLibs ++ [ autolithSystem ]);

  # Include the trusted native path in SBCL launches as well as the CLI, so
  # workers and checks inherit it without enabling diagnostics consent.
  runtime = (sbcl.withPackages (_: [ autolithSystem ])).overrideAttrs (old: {
    # Preserve empty ASDF output-mapping fields in the existing binary wrapper.
    nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.makeBinaryWrapper ];
    postFixup =
      (old.postFixup or "")
      + lib.optionalString defingerprinterSupported ''
        wrapProgram "$out/bin/sbcl" \
          --set AUTOLITH_DEFINGERPRINTER_LIBRARY "${defingerprinterNative.lib}/lib/libdefingerprinter${sharedLibrary}"
      ''
      + ''
        # Capture the caller's paths before the withPackages wrapper prefixes them.
        mv "$out/bin/sbcl" "$out/bin/.autolith-sbcl"
        cat > "$out/bin/sbcl" <<EOF
        #!${bash}/bin/bash
        source "${autolithSystem}/script/launcher-cli.sh"
        autolith_launcher_capture_asdf_environment
        ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux "autolith_launcher_capture_environment LD_LIBRARY_PATH"}
        # Keep private startup independent of the captured caller configuration.
        unset CL_SOURCE_REGISTRY ASDF_OUTPUT_TRANSLATIONS
        exec "$out/bin/.autolith-sbcl" "\$@"
        EOF
        chmod +x "$out/bin/sbcl"
      '';
  });

  # nixpkgs installs the patched source that it compiled SBCL from below
  # lib/sbcl. Autolith expects a source root with version.lisp-expr, which the
  # installation omits, so this root links the installed source directories
  # instead of unpacking a second, unpatched copy of the archive.
  sbclSource = pkgs.runCommand "autolith-sbcl-${sbcl.version}-source" { } ''
    mkdir -p "$out"
    printf '"%s"\n' ${lib.escapeShellArg sbcl.version} > "$out/version.lisp-expr"
    ln -s ${sbcl}/lib/sbcl/src "$out/src"
    ln -s ${sbcl}/lib/sbcl/contrib "$out/contrib"
    test -f "$out/src/code/list.lisp"
    test -f "$out/contrib/sb-sprof/sb-sprof.asd"
  '';

  # Resolve helpers from the Nix store, not the Lisp system's build directory.
  sandboxEnvironment = ''
    export CL_EXEC_SANDBOX_PROCESS_GROUP_HELPER="${sandboxHelper}/libexec/cl-exec-sandbox-process-group"
  ''
  + lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
    export CL_EXEC_SANDBOX_BWRAP="${pkgs.bubblewrap}/bin/bwrap"
    export CL_EXEC_SANDBOX_HELPER="${sandboxHelper}/libexec/cl-exec-sandbox-helper"
  '';

  # The pristine recovery image depends only on this package, and Autolith
  # never writes to it, so Nix builds it once as a read-only output beside the
  # source. A saved SBCL core is not bit-for-bit reproducible, and its manifest
  # records the build time, so this output must not be rebuilt for comparison.
  recoveryImage =
    pkgs.runCommand "autolith-recovery-image-${autolithSystem.version}"
      {
        nativeBuildInputs = [ gitMinimal ];
      }
      ''
        export HOME="$TMPDIR/home"
        export XDG_CONFIG_HOME="$TMPDIR/config"
        export XDG_DATA_HOME="$TMPDIR/data"
        export XDG_STATE_HOME="$TMPDIR/state"
        export AUTOLITH_SBCL="${runtime}/bin/sbcl"
        export AUTOLITH_SBCL_SOURCE_ROOT="${sbclSource}"
        export AUTOLITH_NIX_SOURCE_ROOT="${autolithSystem}/"
        export AUTOLITH_DEPENDENCY_SOURCE=asdf
        export AUTOLITH_INSTALLATION_KIND=nix
        export GIT_CONFIG_COUNT=1
        export GIT_CONFIG_KEY_0=safe.directory
        export GIT_CONFIG_VALUE_0="${autolithSystem}"
        export GIT_OPTIONAL_LOCKS=0

        mkdir -p "$HOME" "$out"
        "$AUTOLITH_SBCL" --script "${autolithSystem}/script/build-recovery.lisp" \
          "$out/autolith-recovery.core"
        test -f "$out/autolith-recovery.core"
        test -f "$out/manifest.sexp"
      '';

  # The active image is built from the packaged source like the recovery image.
  # Durable self-modifications are replay scripts in private Git history that
  # load after it, so the running agent never writes this core.
  # Both images load the FASLs that the package compiled beside this source.
  # Those FASLs come from the same source and SBCL, so the images compile nothing.
  activeImage =
    pkgs.runCommand "autolith-active-image-${autolithSystem.version}"
      {
        nativeBuildInputs = [ gitMinimal ];
      }
      ''
        export HOME="$TMPDIR/home"
        export XDG_CONFIG_HOME="$TMPDIR/config"
        export XDG_DATA_HOME="$TMPDIR/data"
        export XDG_STATE_HOME="$TMPDIR/state"
        export AUTOLITH_SBCL="${runtime}/bin/sbcl"
        export AUTOLITH_SBCL_SOURCE_ROOT="${sbclSource}"
        export AUTOLITH_NIX_SOURCE_ROOT="${autolithSystem}/"
        export AUTOLITH_DEPENDENCY_SOURCE=asdf
        export AUTOLITH_INSTALLATION_KIND=nix
        export COLORLISP_NATIVE_LIBRARY="${colorlispNativeLibrary}/lib/libcolorlisp-tree-sitter${sharedLibrary}"
        export AUTOLITH_FFF_LIBRARY="${fffLibrary}/lib/libfff_c${sharedLibrary}"
        ${sandboxEnvironment}
        export GIT_CONFIG_COUNT=1
        export GIT_CONFIG_KEY_0=safe.directory
        export GIT_CONFIG_VALUE_0="${autolithSystem}"
        export GIT_OPTIONAL_LOCKS=0

        mkdir -p "$HOME" "$out"
        "$AUTOLITH_SBCL" --script "${autolithSystem}/script/build-active.lisp" \
          "$out/autolith-active.core" --runtime-policy os-version-independent
        test -f "$out/autolith-active.core"
        test -f "$out/manifest.sexp"
      '';

  # Packaged defaults apply if the corresponding variables are unset or empty.
  portableName = name: builtins.match "[A-Za-z0-9][A-Za-z0-9._-]*" name != null;
  launcherName = if commandName == null then "autolith" else commandName;
  packagedDefault =
    variable: value:
    lib.optionalString (value != null) ''
      if [ -z "''${${variable}:-}" ]; then
        export ${variable}=${lib.escapeShellArg (toString value)}
      fi
    '';
  packagedDefaults = lib.concatStrings [
    (packagedDefault "AUTOLITH_DIRECTORY_NAME" directoryName)
    (packagedDefault "AUTOLITH_PRODUCT_NAME" productName)
    (packagedDefault "AUTOLITH_COMMAND_NAME" commandName)
    (packagedDefault "AUTOLITH_SITE_CONFIG_ROOT" siteConfigRoot)
  ];

in
assert lib.assertMsg lispSourcesCurrent
  "nix/sources.nix does not match qlfile.lock; run sbcl --script script/lock-nix-sources.lisp.";
assert
  with pkgs.stdenv.hostPlatform; (isLinux && (isx86_64 || isAarch64)) || (isDarwin && isAarch64);
assert lib.versionAtLeast sbcl.version minimumSbclVersion;
assert lib.assertMsg (
  defingerprinterSupported -> defingerprinter != null
) "defingerprinterSupported requires the defingerprinter flake.";
assert lib.assertMsg (directoryName == null || portableName directoryName)
  "directoryName ${toString directoryName} must match the ASCII pattern ^[A-Za-z0-9][A-Za-z0-9._-]*$.";
assert lib.assertMsg (
  commandName == null || portableName commandName
) "commandName ${toString commandName} must match the ASCII pattern ^[A-Za-z0-9][A-Za-z0-9._-]*$.";
(pkgs.writeShellApplication {
  name = launcherName;
  runtimeInputs = [
    bash
    pkgs.coreutils
    # The full Git package would add Python, Perl and the manual.
    gitMinimal
    pkgs.gnugrep
    runtime
  ]
  ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
    pkgs.bubblewrap
    pkgs.procps
  ];
  text = ''
    ${packagedDefaults}
    # shellcheck source=/dev/null
    source "${autolithSystem}/script/launcher-cli.sh"
    autolith_launcher_capture_asdf_environment
    autolith_launcher_parse nix "$@"
    xdg_base_directory()
    {
      case ''${1:-} in
        /*) printf '%s\n' "$1" ;;
        *) printf '%s\n' "$2" ;;
      esac
    }

    if [ -z "''${HOME:-}" ]; then
      printf '%s: HOME is not set.\n' "${launcherName}" >&2
      exit 1
    fi
    data_home=$(xdg_base_directory "''${XDG_DATA_HOME:-}" "$HOME/.local/share")
    cache_home=$(xdg_base_directory "''${XDG_CACHE_HOME:-}" "$HOME/.cache")
    directory_name=$(autolith_directory_name) || exit 1
    # ASDF reads this variable before project initialization can validate it.
    export XDG_CACHE_HOME="$cache_home"
    export AUTOLITH_SBCL="${runtime}/bin/sbcl"
    export AUTOLITH_SBCL_SOURCE_ROOT="${sbclSource}"
    export COLORLISP_NATIVE_LIBRARY="${colorlispNativeLibrary}/lib/libcolorlisp-tree-sitter${sharedLibrary}"
    export AUTOLITH_FFF_LIBRARY="${fffLibrary}/lib/libfff_c${sharedLibrary}"
    ${sandboxEnvironment}

    # The packaged source repository is root-owned in /nix/store. Permit Git
    # provenance reads without weakening safe.directory globally. The entries
    # follow any configuration that the caller passes in the environment.
    git_config_count=''${GIT_CONFIG_COUNT:-0}
    case $git_config_count in
      "" | *[!0-9]*)
        printf '%s: GIT_CONFIG_COUNT is not a number.\n' "${launcherName}" >&2
        exit 1
        ;;
    esac
    export "GIT_CONFIG_KEY_$git_config_count=safe.directory"
    export "GIT_CONFIG_VALUE_$git_config_count=${autolithSystem}"
    export "GIT_CONFIG_KEY_$((git_config_count + 1))=safe.directory"
    export "GIT_CONFIG_VALUE_$((git_config_count + 1))=${autolithSystem}/.git"
    export GIT_CONFIG_COUNT=$((git_config_count + 2))
    export GIT_OPTIONAL_LOCKS=0

    # Keep regenerable ASDF output under cache, separately for each package.
    # Every store file has the same timestamp, so ASDF cannot tell the FASLs
    # of one package version from those of another.
    asdf_cache="$cache_home/$directory_name/nix/asdf-cache/${baseNameOf (toString autolithSystem)}"
    (umask 077; mkdir -p "$data_home/$directory_name" "$cache_home/$directory_name" \
      "$asdf_cache")
    export AUTOLITH_ASDF_CACHE="$asdf_cache"
    export AUTOLITH_NIX_SOURCE_ROOT="${autolithSystem}/"
    export AUTOLITH_DEPENDENCY_SOURCE=asdf
    export AUTOLITH_INSTALLATION_KIND=nix

    export AUTOLITH_ACTIVE_CORE="${activeImage}/autolith-active.core"
    export AUTOLITH_RECOVERY_CORE="${recoveryImage}/autolith-recovery.core"

    if [[ ''${0##*/} == ${launcherName}d ]]; then
      exec ${bash}/bin/bash "${autolithSystem}/bin/autolithd" "$@"
    fi
    exec ${bash}/bin/bash "${autolithSystem}/bin/autolith" "$@"
  '';

  meta = {
    description = "A live, self-modifying Common Lisp agent";
    homepage = "https://github.com/lambda-symbolics/autolith";
    license = lib.licenses.mit;
    mainProgram = launcherName;
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ];
  };

  passthru = {
    inherit defingerprinterNative defingerprinterSupported;
    tests = lib.optionalAttrs defingerprinterSupported {
      defingerprinter = defingerprinterChecks;
    };
    inherit
      autolithSystem
      colorlispNativeLibrary
      fffLibrary
      lispReleases
      activeImage
      developmentRuntime
      recoveryImage
      runtime
      sandboxHelper
      sbcl
      sbclSource
      testRuntime
      ;
  };
}).overrideAttrs
  (previous: {
    buildCommand = previous.buildCommand + ''
      cp "$out/bin/${launcherName}" "$out/bin/${launcherName}d"
    '';
  })
