{
  lib,
  stdenv,
  antt,
  cargo,
  installAgentSkills,
  linkFarm,
  lld,
  pkgsCross,
  rustPlatform,
}:

let
  # The bootstrap calls the linker by the name that it has in a `rustup` toolchain.
  rust-lld = linkFarm "rust-lld" {
    "bin/rust-lld" = "${lld}/bin/lld";
  };

  common = {
    # `antt` is in the same repository, and the two have to match.
    inherit (antt) version src cargoDeps;

    sourceRoot = "${antt.src.name}/rattle";
    cargoRoot = "../antt";

    postUnpack = ''
      chmod -R u+w "${antt.src.name}"
    '';

    postPatch = ''
      patchShebangs .

      # Upstream's nightly toolchain links musl statically by default.
      substituteInPlace bootstrap/for-musl.sh \
        --replace-fail '-Clinker=rust-lld' '-Clinker=rust-lld -Ctarget-feature=+crt-static'

      # This step clears the environment.
      substituteInPlace bootstrap/steps.sh \
        --replace-fail 'RUSTC_WRAPPER="$RUSTC_WRAPPER" \' 'RUSTC_WRAPPER="$RUSTC_WRAPPER" RUSTC_BOOTSTRAP=1 \'
    '';

    nativeBuildInputs = [
      cargo
      installAgentSkills
      pkgsCross.musl64.buildPackages.rustc
      rust-lld
      rustPlatform.cargoSetupHook
    ];
    dontInstallAgentSkills = true;

    # Upstream pins a nightly toolchain.
    env.RUSTC_BOOTSTRAP = 1;

    # It takes hours on many cores.
    requiredSystemFeatures = [ "big-parallel" ];

    # nixbot kills a build that stays silent for 1200s, which stage 1 exceeds.
    preBuild = ''
      while sleep 300 >/dev/null 2>&1; do echo "still building" >&2; done &
      heartbeat=$!

      export HOME=$TMPDIR
      # `nproc` reads this, and the bootstrap starts that many jobs.
      export OMP_NUM_THREADS=$NIX_BUILD_CORES
    '';
    postBuild = ''
      kill $heartbeat
    '';
  };

  # The bootstrap is a chain of derivations, so that each one stays below the time limit of CI.
  # Each output has the files under `build/` that later stages read.
  mkStage =
    {
      stage,
      previous ? null,
      keep,
    }:
    stdenv.mkDerivation (
      common
      // {
        pname = "rattle-stage${stage}";

        buildPhase = ''
          runHook preBuild
          ${lib.optionalString (
            previous != null
          ) "cp -r --no-preserve=ownership ${previous} build; chmod -R u+w build"}
          bash ${./build-stage.sh} ${stage}
          runHook postBuild
        '';

        installPhase = ''
          runHook preInstall
          mkdir $out
          (cd build && cp -r --parents ${toString keep} $out)
          runHook postInstall
        '';

        dontFixup = true;
      }
    );

  stage1 = mkStage {
    stage = "1";
    keep = [
      "compiler"
      "stage1/bootstrap"
    ];
  };

  stage2 = mkStage {
    stage = "2";
    previous = stage1;
    keep = [
      "compiler"
      "stage2/rattle"
      "cargo/x86_64-unknown-linux-musl/release/image"
    ];
  };
in
stdenv.mkDerivation (
  common
  // {
    pname = "rattle";

    buildPhase = ''
      runHook preBuild
      cp -r --no-preserve=ownership ${stage2} build
      chmod -R u+w build
      bash ${./build-stage.sh} 3 4
      bash ${./build-library.sh} build/stage4/rattle build/library
      runHook postBuild
    '';

    installPhase = ''
      runHook preInstall

      install -D -t $out/bin build/stage4/rattle
      mkdir -p $out/lib $out/share/rattle
      cp -r build/library $out/lib/rattle
      cp -rL library $out/share/rattle/
      installSkill ../skills/rattle

      runHook postInstall
    '';

    # The compiler is a static image that it linked itself.
    dontStrip = true;
    dontPatchELF = true;

    doInstallCheck = true;
    installCheckPhase = ''
      runHook preInstallCheck

      interfaces=()
      for crate in core os access heap global alloc std; do
        interfaces+=("$crate=$out/lib/rattle/$crate.rti")
      done
      $out/bin/rattle build --unproved --crate-name bank --output bank \
        --library-crates core,os,access,heap,global,alloc,std \
        "''${interfaces[@]}" bank=tests/first_programs/bank/src/main.rt,core,std
      ./bank

      runHook postInstallCheck
    '';

    passthru = {
      inherit stage1 stage2;
      category = "Utilities";
      # An update of `antt` updates this package too.
      skipUpdate = true;
    };

    meta = {
      description = "Rust-like language whose compiler proves contracts and memory safety";
      homepage = "https://github.com/anthropics/rattle";
      changelog = "https://github.com/anthropics/rattle/commits/main";
      license = lib.licenses.asl20;
      sourceProvenance = with lib.sourceTypes; [ fromSource ];
      maintainers = with lib.maintainers; [ kiara ];
      mainProgram = "rattle";
      # The compiler and the programs that it builds need AVX2.
      platforms = [ "x86_64-linux" ];
    };
  }
)
