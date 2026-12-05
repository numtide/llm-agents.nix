{
  lib,
  makeSetupHook,
}:

makeSetupHook {
  name = "cargo-default-profile-hook";
  passthru.hideFromDocs = true;
  passthru.skipUpdate = true;
  meta = {
    description = "Setup hook that resets cargo's release profile to its default LTO and codegen-units";
    license = lib.licenses.mit;
    platforms = lib.platforms.all;
  };
} ./cargo-default-profile.sh
