{
  lib,
  stdenv,
  fetchFromGitHub,
  zig_0_17,
  git,
  openssh,
  typescript,
}:
let
  zig = zig_0_17;
in
stdenv.mkDerivation (finalAttrs: {
  pname = "chock";
  version = "0.1.0-unstable-20261220-99814ea";

  src = fetchFromGitHub {
    owner = "LilithSemi";
    repo = "chock";
    tag = finalAttrs.version;
    hash = "sha256-dnfDZ3PMz4t30O5Fxr5DL6Q0lpwns2ic8b5Fu50JEGw=";
  };

  zigDeps = zig.fetchDeps {
    inherit (finalAttrs) src pname version;
    hash = "sha256-WxiVxuR6cZSrtLOJymv0VAzkuXTGdd80Vwyl1TEhii0=";
  };

  nativeBuildInputs = [
    zig
    git
    typescript
  ];

  # the build dir is too long for a unix socket path in the darwin sandbox;
  # curl 8.23 makes git re-ask for the URL's username, which askpass ignores
  postPatch = ''
    substituteInPlace lib/chock-broker/handover.zig \
      --replace-fail 'const endpoint = try Endpoint.open(io, paths, null);' \
        'if (paths.socket.len > socket.max_socket_path) return error.SkipZigTest;
         const endpoint = try Endpoint.open(io, paths, null);'
    substituteInPlace test/broker/git_push.zig \
      --replace-fail 'const git_path = @import("chock_path").git_path;' 'const git_path = "";'
  '';

  postConfigure = ''
    ln -s ${finalAttrs.zigDeps} "$ZIG_GLOBAL_CACHE_DIR/p"
  '';

  # nixbot kills a build that stays silent for 1200s, which the slow steps
  # exceed on the aarch64 builders.
  preBuild = ''
    while sleep 300 >/dev/null 2>&1; do echo "still building" >&2; done &
    heartbeat=$!
  '';
  preInstall = ''
    kill $heartbeat
  '';

  zigBuildFlags = [
    "-Dversion=${finalAttrs.version}"
  ];

  zigCheckFlags = finalAttrs.zigBuildFlags;

  # git verifies ssh-signed commits with ssh-keygen
  nativeCheckInputs = [ openssh ];

  doCheck = true;

  # Needed for unit tests
  __darwinAllowLocalNetworking = finalAttrs.doCheck;

  passthru.category = "AI Coding Agents";

  meta = {
    description = "Sandbox-first AI coding harness";
    homepage = "https://chock.ws";
    changelog = "https://github.com/LilithSemi/chock/releases/tag/${finalAttrs.version}";
    license = lib.licenses.asl20;
    sourceProvenance = [ lib.sourceTypes.fromSource ];
    maintainers = with lib.maintainers; [ RossComputerGuy ];
    mainProgram = "chock";
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
