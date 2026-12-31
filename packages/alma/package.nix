{
  lib,
  flake,
  platformSource,
  mkUpdater,
  stdenvNoCC,
  libarchive,
  formatelf,
  makeWrapper,
  wrapGAppsHook3,
  copyDesktopItems,
  makeDesktopItem,
  versionCheckHook,
  versionCheckHomeHook,
  gcc-unwrapped,
  alsa-lib,
  atk,
  cairo,
  ffmpeg_8-headless,
  fontconfig,
  gdk-pixbuf,
  glib,
  gobject-introspection,
  gtk3,
  gtk-layer-shell,
  harfbuzz,
  libX11,
  libXext,
  libXfixes,
  libXScrnSaver,
  pango,
  pipewire,
  webkitgtk_4_1,
  libsoup_3,
  libsecret,
  libayatana-appindicator,
  libpulseaudio,
  libepoxy,
  libglvnd,
  adwaita-icon-theme,
  gsettings-desktop-schemas,
  xdg-utils,
  python3,
  gst_all_1,
  imagemagick,
}:

let
  source = platformSource {
    hashesFile = ./hashes.json;
    platforms = {
      x86_64-linux = "linux-x64";
      aarch64-linux = "linux-arm64";
    };
    urlTemplate = "https://github.com/yetone/alma-releases/releases/download/v{version}/alma-{version}-{platform}.zip";
  };

  # Screen streaming on a GNOME/KDE Wayland desktop runs an embedded python3
  # helper (server-go/internal/linuxscreen/screen-portal.py): it needs GObject
  # + GStreamer typelibs and the pipewiresrc / jpegenc / videoscale elements.
  # Without them the phone app says "Install python3-gi and the GStreamer
  # introspection data (gir1.2-gstreamer-1.0) to stream this screen".
  screenPython = python3.withPackages (ps: [
    ps.pygobject3
    ps.gst-python
  ]);

  desktopItem = makeDesktopItem {
    name = "alma";
    desktopName = "Alma";
    genericName = "AI Agent Harness";
    comment = "AI agent harness and the GUI client for herdr";
    exec = "alma %U";
    icon = "alma";
    categories = [
      "Utility"
      "Development"
    ];
    startupNotify = true;
    mimeTypes = [
      "x-scheme-handler/alma"
      "inode/directory"
      "text/plain"
    ];
  };
in
stdenvNoCC.mkDerivation {
  pname = "alma";
  inherit (source) version src;

  nativeBuildInputs = [
    libarchive
    formatelf
    makeWrapper
    wrapGAppsHook3
    copyDesktopItems
    imagemagick
  ];

  buildInputs = [
    adwaita-icon-theme
    gcc-unwrapped.lib
    gdk-pixbuf
    glib
    gobject-introspection
    gsettings-desktop-schemas
    gst_all_1.gst-plugins-base
    gst_all_1.gst-plugins-good
    gst_all_1.gstreamer
    gtk3
    pipewire
  ];

  # dlopen()ed by the Go UI (mygo/webkit) at runtime; not in DT_NEEDED, so list
  # them here to get them onto the RUNPATH of every payload ELF.
  runtimeDependencies = [
    alsa-lib
    atk
    cairo
    # mygo dlopens libavcodec.so.58..62 (H.264 for herdr remote video);
    # ffmpeg 8 is the version whose soname is in that list.
    (lib.getLib ffmpeg_8-headless)
    (lib.getLib fontconfig)
    gdk-pixbuf
    (lib.getLib glib)
    gtk3
    gtk-layer-shell
    harfbuzz
    libayatana-appindicator
    libepoxy
    libglvnd
    libpulseaudio
    libsecret
    libsoup_3
    libX11
    libXext
    libXfixes
    libXScrnSaver
    (lib.getLib pango)
    webkitgtk_4_1
  ];

  desktopItems = [ desktopItem ];

  unpackPhase = ''
    runHook preUnpack
    bsdtar -xf $src --strip-components=1
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/lib/alma
    cp -a alma alma-server THIRD_PARTY_NOTICES.md $out/lib/alma/

    # The zip ships the icons flat next to alma/ inside the top-level Alma/
    # directory; after --strip-components=1 they are already at the top of the
    # build dir. Put them where the hicolor lookup (desktopItem icon = "alma")
    # expects to find them.
    #
    # The upstream png is ~20% transparent padding (the artwork fills only 420
    # of 512 px), which makes the icon look undersized in launchers and panels.
    # Trim away that padding, then split the drawing from its rounded white
    # plate: the plate fills the canvas, the drawing is scaled to 90% and
    # re-centred on it, so the glyph keeps some breathing room and the rounded
    # corners are not clipped.
    magick alma-512x512.png -trim +repage icon-master.png
    magick icon-master.png -alpha extract -threshold 90% icon-solid.png
    magick icon-master.png -alpha off -colorspace gray -threshold 80% -negate icon-dark.png
    magick icon-solid.png icon-dark.png -compose Multiply -composite icon-art-mask.png
    magick icon-master.png -alpha off icon-art-mask.png \
      -compose CopyOpacity -composite -trim +repage icon-art.png
    magick icon-master.png \( +clone -fill white -colorize 100 \) icon-art-mask.png \
      -compose Over -composite icon-plate.png

    # Emit the whole hicolor size ladder so small sizes are not downscaled
    # from a single 512.
    for size in 16 22 24 32 48 64 96 128 256 512; do
      art=$(( size * 90 / 100 ))
      magick icon-plate.png -resize ''${size}x''${size} \
        -background none -gravity center -extent ''${size}x''${size} \
        plate-$size.png
      magick icon-art.png -resize ''${art}x''${art} \
        -background none -gravity center -extent ''${size}x''${size} \
        art-$size.png
      magick plate-$size.png art-$size.png -compose Over -composite icon-$size.png
      install -Dm644 icon-$size.png \
        $out/share/icons/hicolor/''${size}x''${size}/apps/alma.png
    done

    # The zip stores alma-server/runtime/node as a real symlink; some unzip
    # tools write it as a plain file, which fails silently until runtime.
    test -L $out/lib/alma/alma-server/runtime/node

    # Nix owns updates: the zip's top-level app-update.yml feed is deliberately
    # not installed, so the built-in updater has nothing to poll (and the store
    # is read-only anyway).

    # Prebuilt for musl; unused on glibc and it has no libc to resolve at
    # patch time.
    find $out/lib/alma -name '*.musl.node' -delete

    runHook postInstall
  '';

  dontWrapGApps = true;

  postFixup = ''
    makeWrapper "$out/lib/alma/alma" "$out/bin/alma" \
      "''${gappsWrapperArgs[@]}" \
      --prefix PATH : "${lib.makeBinPath [ screenPython ]}" \
      --suffix PATH : "${
        lib.makeBinPath [
          glib
          xdg-utils
        ]
      }"
  '';

  doInstallCheck = true;
  # The GUI binary takes no --version; the bundled Go server knows the build version.
  versionCheckProgram = "${placeholder "out"}/lib/alma/alma-server/go/alma-server";
  versionCheckProgramArg = "--build-version";
  nativeInstallCheckInputs = [
    versionCheckHook
    versionCheckHomeHook
  ];
  postInstallCheck = ''
    ${lib.getExe screenPython} -I -c '
      import gi
      gi.require_version("Gst", "1.0")
      from gi.repository import Gst
      Gst.init(None)
      for name in ("pipewiresrc", "jpegenc", "videoscale", "videoconvert"):
          assert Gst.ElementFactory.find(name), name
    '
  '';

  passthru = {
    category = "AI Assistants";

    updater = mkUpdater (
      source.updater
      // {
        # The repo also ships Android releases (tag android-v...), which are
        # not what a desktop package should follow.
        versionSource = {
          type = "github";
          owner = "yetone";
          repo = "alma-releases";
          tagPattern = "^v[0-9]+\\.[0-9]+\\.[0-9]+$";
        };
      }
    );
  };

  meta = with lib; {
    description = "AI agent harness and the GUI client for herdr";
    homepage = "https://alma.now";
    changelog = "https://github.com/yetone/alma-releases/releases/tag/v${source.version}";
    license = licenses.mit;
    sourceProvenance = with sourceTypes; [ binaryNativeCode ];
    maintainers = with flake.lib.maintainers; [ Biaogo ];
    mainProgram = "alma";
    platforms = source.platforms;
  };
}
