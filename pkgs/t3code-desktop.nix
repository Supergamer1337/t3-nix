# Built from the .deb because the AppImage runs in a bwrap sandbox where sudo fails
# in the app's terminals
{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  dpkg,
  autoPatchelfHook,
  makeShellWrapper,
  wrapGAppsHook3,
  lndir,
  xdg-utils,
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
  source,
  channel,
  providerPackages ? [ ],
  previewBrowser ? null,
}:

let
  inherit (stdenv.hostPlatform) system;
  asset =
    source.desktop.${system} or (throw "t3code-desktop: no upstream desktop build for ${system}");

  pname = if channel == "stable" then "t3code-desktop" else "t3code-desktop-${channel}";

  meta = {
    description = "Desktop control surface for coding agents (${channel})";
    homepage = "https://t3.codes";
    changelog = "https://github.com/pingdotgg/t3code/releases/tag/${source.tag}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "t3code-desktop";
    platforms = builtins.attrNames source.desktop;
  };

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
    libsecret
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

  # The wrapper options are not built in here, so the binary cache serves this whatever they are set to
  unwrapped = stdenv.mkDerivation {
    pname = "${pname}-unwrapped";
    inherit (source) version;

    src = fetchurl { inherit (asset) url sha256; };

    strictDeps = true;

    nativeBuildInputs = [
      dpkg
      autoPatchelfHook
    ];

    inherit buildInputs;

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

    installPhase = ''
      runHook preInstall

      # The app directory name differs between stable and nightly
      appDir=$(dirname "$(find opt -mindepth 2 -maxdepth 2 -name resources.pak -print -quit)")
      if [[ ! -x "$appDir/t3code" ]]; then
        echo "error: no t3code executable in the .deb's /opt app directory" >&2
        exit 1
      fi

      app="$out/libexec/t3code-desktop"
      mkdir -p "$out/libexec"
      cp -r "$appDir" "$app"

      # The store cannot hold setuid binaries so Chromium uses user namespaces instead of chrome-sandbox
      rm -f "$app/chrome-sandbox"
      # The bundled Vulkan loader cannot find GPU drivers on NixOS
      ln -sf ${lib.getLib vulkan-loader}/lib/libvulkan.so.1 "$app/libvulkan.so.1"
      # autoPatchelf cannot satisfy the musl builds of native addons and Node never loads them
      find "$app/resources" -name '*musl*' -prune -exec rm -rf {} +

      bash ${../scripts/patch-model-manifest.sh} "$app/resources/app.asar"

      mkdir -p "$out/share"
      cp -r usr/share/icons usr/share/applications "$out/share/"
      if [[ -d usr/share/metainfo ]]; then cp -r usr/share/metainfo "$out/share/"; fi
      for entry in "$out"/share/applications/*.desktop; do
        sed -i -E 's|^Exec=.*|Exec=t3code-desktop %U|' "$entry"
      done

      runHook postInstall
    '';

    meta = removeAttrs meta [ "mainProgram" ];
  };
in
stdenvNoCC.mkDerivation {
  inherit pname buildInputs;
  inherit (source) version;

  dontUnpack = true;

  strictDeps = true;

  nativeBuildInputs = [
    makeShellWrapper
    wrapGAppsHook3
    lndir
  ];

  dontWrapGApps = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/bin" "$out/share"
    lndir -silent ${unwrapped}/share "$out/share"
    runHook postInstall
  '';

  # T3CODE_DESKTOP_LAUNCHER_PATH makes the t3code:// handler the app registers start this wrapper
  # ENVFS_RESOLVE_ALWAYS makes envfs show /bin/bash to stat, which T3 Code calls on a script's
  # interpreter before spawning it
  preFixup = ''
    makeShellWrapper ${unwrapped}/libexec/t3code-desktop/t3code "$out/bin/t3code-desktop" \
      "''${gappsWrapperArgs[@]}" \
      ${lib.optionalString (previewBrowser != null) "--run ${previewBrowser.link}"} \
      ${
        lib.optionalString (providerPackages != [ ]) "--prefix PATH : ${lib.makeBinPath providerPackages}"
      } \
      --set-default T3CODE_TELEMETRY_ENABLED false \
      --set-default ENVFS_RESOLVE_ALWAYS 1 \
      --set-default T3CODE_DISABLE_AUTO_UPDATE true \
      --set-default T3CODE_DESKTOP_LAUNCHER_PATH "$out/bin/t3code-desktop" \
      --suffix PATH : ${lib.makeBinPath [ xdg-utils ]}
  '';

  passthru = {
    inherit
      unwrapped
      channel
      providerPackages
      previewBrowser
      ;
    inherit (source) tag;
  };

  inherit meta;
}
