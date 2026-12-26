{
  lib,
  stdenv,
  rustPlatform,
  fetchurl,
  runCommand,
  src,
  cargoHash,
}:

let
  # src/model.rs verifies these files against the same digests.
  modelRevision = "b1993e4e68b082835b80ffc65acc03325ea2e501";
  model = runCommand "defingerprinter-rampart-model" { } (
    lib.concatStrings (
      lib.mapAttrsToList
        (name: sha256: ''
          install -Dm644 ${
            fetchurl {
              url = "https://huggingface.co/NationalDesignStudio/rampart/resolve/${modelRevision}/${name}";
              name = baseNameOf name;
              inherit sha256;
            }
          } "$out/${name}"
        '')
        {
          "config.json" = "003b84bbcd489f5e782fe5cad8f3249c3653ec880089abb1ccc398a0d895e3e6";
          "tokenizer.json" = "98ade711428b42a1b5343c403a73344535e92de8e19359cdb567ef34da210259";
          "tokenizer_config.json" = "0088a6f8bcdd4014184fb068b83ebb12896a9db2bb269a71f73de83fef24bceb";
          "onnx/model_q4.onnx" = "9f27d24949b0581701071ea5ef522d77ccd3f50c525cc91eac4d265b0fc2afe5";
        }
    )
  );
in
rustPlatform.buildRustPackage {
  pname = "defingerprinter";
  version = "0-unstable-${lib.substring 0 7 src.rev}";
  inherit src cargoHash;

  outputs = [
    "out"
    "lib"
  ];

  env.DEFINGERPRINTER_MODEL_DIR = model;

  # Autolith's package.nix appends a call to this crane helper. cargoSetupHook
  # copies the crates into the build directory, so there is nothing to strip.
  preInstall = ''
    removeReferencesToVendoredSources() { :; }
  '';

  postInstall =
    lib.optionalString stdenv.hostPlatform.isDarwin ''
      install_name_tool -id "$lib/lib/libdefingerprinter.dylib" "$out/lib/libdefingerprinter.dylib"
    ''
    + ''
      moveToOutput lib "$lib"
    '';

  meta = {
    description = "Offline Rampart redaction library with a versioned C ABI";
    homepage = "https://github.com/chakanysystems/defingerprinter";
    license = with lib.licenses; [
      mit
      cc-by-40
    ];
    sourceProvenance = with lib.sourceTypes; [ fromSource ];
    mainProgram = "defingerprinter";
  };
}
