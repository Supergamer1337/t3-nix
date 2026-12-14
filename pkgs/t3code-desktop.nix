# The T3 Code desktop app, repackaged from upstream's prebuilt release.
#
# Linux uses the .deb: its bundled Electron and native helpers are patched with autoPatchelf and
# run directly, not inside an AppImage sandbox, so `sudo` and the host environment keep working
# in the app's terminals. macOS uses the signed .app from the release zip, copied unmodified.
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  unzip,
  dpkg,
  autoPatchelfHook,
  wrapGAppsHook3,
  xdg-utils,

  # Electron's runtime libraries, as in nixpkgs' electron-bin.
  alsa-lib,
  at-spi2-atk,
  at-spi2-core,
  cairo,
  cups,
  dbus,
  expat,
  gdk-pixbuf,
  glib,
  gtk3,
  libdrm,
  libgbm,
  libGL,
  libnotify,
  libpulseaudio,
  libsecret,
  libuuid,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxkbfile,
  libxrandr,
  libxscrnsaver,
  libxshmfence,
  libxtst,
  nspr,
  nss,
  pango,
  pipewire,
  systemd,
  vulkan-loader,

  # One channel entry from sources.json, and its name ("stable" or "nightly").
  source,
  channel,

  # Extra programs on the app's PATH, such as agent CLIs (codex, claude-code, ...).
  providerPackages ? [ ],
}:

let
  inherit (stdenv.hostPlatform) system;
  asset =
    source.desktop.${system} or (throw "t3code-desktop: no upstream desktop build for ${system}");

  pname = if channel == "stable" then "t3code-desktop" else "t3code-desktop-${channel}";

  # The same defaults on both platforms: no telemetry, and no self-update into the read-only
  # store (the app would otherwise offer to install the next .deb with dpkg).
  wrapperArgs = [
    "--set-default T3CODE_TELEMETRY_ENABLED false"
    "--set-default T3CODE_DISABLE_AUTO_UPDATE true"
  ]
  ++ lib.optional (providerPackages != [ ]) "--prefix PATH : ${lib.makeBinPath providerPackages}";

  meta = {
    description = "Desktop control surface for coding agents (${channel})";
    homepage = "https://t3.codes";
    changelog = "https://github.com/pingdotgg/t3code/releases/tag/${source.tag}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "t3code-desktop";
    platforms = builtins.attrNames source.desktop;
  };

  passthru = {
    inherit channel providerPackages;
    inherit (source) tag;
  };

  linux = {
    nativeBuildInputs = [
      dpkg
      autoPatchelfHook
      makeWrapper
      wrapGAppsHook3
    ];

    buildInputs = [
      alsa-lib
      at-spi2-atk
      at-spi2-core
      cairo
      cups
      dbus
      expat
      gdk-pixbuf
      glib
      gtk3
      libdrm
      libgbm
      libnotify
      libsecret # t3-browser-secret
      libuuid
      libx11
      libxcb
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxkbcommon
      libxkbfile
      libxrandr
      libxscrnsaver
      libxshmfence
      libxtst
      nspr
      nss
      pango
      stdenv.cc.cc.lib
      vulkan-loader
    ];

    # dlopen()ed at runtime, so autoPatchelf can't see them.
    runtimeDependencies = [
      (lib.getLib systemd)
      libGL
      libnotify
      libpulseaudio
      libsecret
      pipewire
      vulkan-loader
    ];

    unpackPhase = ''
      runHook preUnpack
      dpkg-deb --extract "$src" .
      runHook postUnpack
    '';

    dontConfigure = true;
    dontBuild = true;
    dontStrip = true;
    dontWrapGApps = true;

    installPhase = ''
      runHook preInstall

      # /opt/T3 Code (Beta) for stable, /opt/T3 Code (Nightly) for nightly.
      appDir=$(dirname "$(find opt -mindepth 2 -maxdepth 2 -name resources.pak -print -quit)")
      if [[ ! -x "$appDir/t3code" ]]; then
        echo "error: no t3code executable in the .deb's /opt app directory" >&2
        exit 1
      fi

      app="$out/libexec/t3code-desktop"
      mkdir -p "$out/libexec" "$out/bin"
      cp -r "$appDir" "$app"

      # Needs setuid root, impossible in the store; Chromium uses user namespaces instead.
      rm -f "$app/chrome-sandbox"
      # Use nixpkgs' Vulkan loader, as nixpkgs' Electron does.
      ln -sf ${lib.getLib vulkan-loader}/lib/libvulkan.so.1 "$app/libvulkan.so.1"
      # musl builds of native addons can't link against glibc; Node loads the gnu ones.
      find "$app/resources" -name '*musl*' -prune -exec rm -rf {} +

      mkdir -p "$out/share"
      cp -r usr/share/icons usr/share/applications "$out/share/"
      if [[ -d usr/share/metainfo ]]; then cp -r usr/share/metainfo "$out/share/"; fi
      for entry in "$out"/share/applications/*.desktop; do
        sed -i -E 's|^Exec=.*|Exec=t3code-desktop %U|' "$entry"
      done

      runHook postInstall
    '';

    # After wrapGAppsHook3 has collected gappsWrapperArgs.
    preFixup = ''
      makeWrapper "$out/libexec/t3code-desktop/t3code" "$out/bin/t3code-desktop" \
        "''${gappsWrapperArgs[@]}" \
        ${lib.concatStringsSep " " wrapperArgs} \
        --set-default T3CODE_DESKTOP_LAUNCHER_PATH "$out/bin/t3code-desktop" \
        --suffix PATH : ${lib.makeBinPath [ xdg-utils ]}
    '';
  };

  darwin = {
    nativeBuildInputs = [
      makeWrapper
      unzip
    ];

    sourceRoot = ".";
    dontConfigure = true;
    dontBuild = true;
    # Leave the signed app bundle byte-for-byte as upstream shipped it.
    dontFixup = true;

    installPhase = ''
      runHook preInstall

      bundle=$(find . -mindepth 1 -maxdepth 1 -name '*.app' -print -quit)
      exe=$(find "$bundle/Contents/MacOS" -mindepth 1 -maxdepth 1 -type f -perm -u+x -print -quit)
      mkdir -p "$out/Applications" "$out/bin"
      cp -R "$bundle" "$out/Applications/"
      makeWrapper "$out/Applications/$(basename "$bundle")/Contents/MacOS/$(basename "$exe")" \
        "$out/bin/t3code-desktop" \
        ${lib.concatStringsSep " " wrapperArgs}

      runHook postInstall
    '';
  };
in
stdenv.mkDerivation (
  {
    inherit pname meta passthru;
    inherit (source) version;
    src = fetchurl { inherit (asset) url sha256; };
    strictDeps = true;
  }
  // (if stdenv.hostPlatform.isDarwin then darwin else linux)
)
