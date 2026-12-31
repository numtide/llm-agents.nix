# Build the portable archive from the same locked inputs as the Nix package.
{ pkgs, bundle, source }:
let
  inherit (pkgs) lib;
  inherit (bundle) aui sbcl;
  # The release runtime must not depend on the Nix copy of zstd. Build the
  # unpatched source with the same options as script/build-release-runtime.
  runtime = pkgs.runCommandCC "autolith-portable-sbcl-${sbcl.version}" {
    nativeBuildInputs = [ pkgs.gnumake pkgs.bzip2 pkgs.which ];
    dontFixup = true;
  } ''
    tar -xjf ${sbcl.src}
    cd sbcl-${sbcl.version}
    export HOME="$TMPDIR"
    sh make.sh --with-sb-thread --arch=arm64 --prefix="$out" \
      --xc-host="${sbcl}/bin/sbcl --no-userinit --no-sysinit"
    sh install.sh --prefix="$out"
  '';
  runtimeSource = pkgs.runCommand "autolith-portable-sbcl-source" { } ''
    mkdir -p "$out"
    tar -xjf ${sbcl.src} --strip-components=1 -C "$out"
    test -s "$out/version.lisp-expr"
  '';
  # Select the same systems as the Nix package, before patching or compilation.
  releases = (import ./sources.nix).releases;
  dependencies = pkgs.runCommand "autolith-portable-dependencies" { } ''
    mkdir -p "$out/systems"
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: release: ''
      dir="$out/systems/${name}"
      cp -R ${release.src} "$dir"
      chmod -R u+w "$dir"
      find "$dir" -name '*.asd' ${lib.concatMapStringsSep " "
        (system: "! -name " + lib.escapeShellArg "${system}.asd") releases.${name}.systems} -delete
    '') bundle.lispReleases)}
    find "$out" \( -type l -o -name '*.fasl' \) -delete
    cat > "$out/setup.lisp" <<'LISP'
    (require :asdf)
    (let ((root (merge-pathnames "systems/" (uiop:pathname-directory-pathname *load-truename*))))
      (asdf:initialize-source-registry
       `(:source-registry (:tree ,root) :ignore-inherited-configuration)))
    LISP
  '';
  notices = pkgs.runCommand "autolith-darwin-notices" { } ''
    ${lib.concatStringsSep "\n" (lib.mapAttrsToList (name: package: ''
      (
        mkdir ${name}
        cd ${name}
        unpackFile ${package.src}
        mkdir -p "$out/${name}"
        find . -maxdepth 2 -type f \( -iname 'license*' -o -iname 'copying*' \
          -o -iname 'copyright*' -o -name 'README.ijg' -o -name 'zlib.h' \) \
          -exec cp {} "$out/${name}/" \;
        test -n "$(ls -A "$out/${name}")"
      )
    '') {
      inherit (pkgs) openssl libgit2 libpng libjpeg zlib libssh2 pcre2 gettext;
      inherit (aui.bridge) fltk;
      fff = bundle.fffLibrary;
    })}
  '';
in
pkgs.runCommand "autolith-${bundle.autolithSystem.version}-arm64-darwin" {
  nativeBuildInputs = with pkgs; [ gitMinimal gnutar gzip coreutils findutils darwin.cctools rcodesign ];
  allowedReferences = [];
  dontFixup = true;
  inherit source runtime runtimeSource dependencies notices;
  inherit (bundle) fffLibrary colorlispNativeLibrary sandboxHelper;
  inherit (aui) auiSource lightfastSource bridge;
  inherit bundle;
  openssl = lib.getLib pkgs.openssl;
} (builtins.readFile ./darwin-release.sh)
