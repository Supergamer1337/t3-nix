# The Chrome for Testing headless shell T3 Code uses for page previews: the exact build each
# release pins (version and sha256 from its PreviewBrowser.ts), patched to run on NixOS.
#
# T3 Code would otherwise download that same build into ~/.t3/tools on first use, where it only
# runs with nix-ld. The t3 and desktop wrappers link this package there instead (passthru.link).
{
  lib,
  stdenv,
  fetchurl,
  unzip,
  autoPatchelfHook,
  patchelfUnstable,
  writeShellScript,
  alsa-lib,
  at-spi2-core,
  dbus,
  expat,
  glib,
  libgbm,
  libx11,
  libxcb,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxkbcommon,
  libxrandr,
  nspr,
  nss,
  systemd,

  # A channel's `previewBrowser` entry from sources.json.
  source,
}:

let
  inherit (stdenv.hostPlatform) system;
  asset = source.${system} or (throw "t3code-preview-browser: no build pinned for ${system}");
  # Chrome for Testing's platform names, which T3 Code also uses in its install path.
  platform =
    {
      x86_64-linux = "linux64";
      aarch64-linux = "linux-arm64";
    }
    .${system};
in
stdenv.mkDerivation (finalAttrs: {
  pname = "t3code-preview-browser";
  inherit (source) version;

  src = fetchurl { inherit (asset) url sha256; };

  strictDeps = true;

  nativeBuildInputs = [
    unzip
    autoPatchelfHook
    patchelfUnstable
  ];

  # Its NEEDED entries; it bundles ANGLE, SwiftShader and its own Vulkan loader.
  buildInputs = [
    alsa-lib
    at-spi2-core # libatk, libatk-bridge, libatspi
    dbus
    expat
    glib
    libgbm
    libx11
    libxcb
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxkbcommon
    libxrandr
    nspr
    nss
    stdenv.cc.cc.lib
    systemd # libudev
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec"
    cp -r . "$out/libexec/chrome-headless-shell"
    runHook postInstall
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck
    "$out/libexec/chrome-headless-shell/chrome-headless-shell" --version | grep -F "$version"
    runHook postInstallCheck
  '';

  passthru = {
    inherit platform;
    executable = "${finalAttrs.finalPackage}/libexec/chrome-headless-shell/chrome-headless-shell";

    # Run by the wrappers before T3 Code starts: point the install path T3 Code checks,
    # <home>/tools/chrome-headless-shell/<platform>/<version>, at this package. A real directory
    # there (an earlier download) is left alone.
    link = writeShellScript "t3code-link-preview-browser" ''
      home=''${T3CODE_HOME:-''${HOME:+$HOME/.t3}}
      [ -n "$home" ] || exit 0
      link="$home/tools/chrome-headless-shell/${platform}/${finalAttrs.version}"
      target=${finalAttrs.finalPackage}/libexec/chrome-headless-shell
      if [ -L "$link" ] || [ ! -e "$link" ]; then
        if [ "$(readlink "$link")" != "$target" ]; then
          mkdir -p "''${link%/*}" && ln -sfn "$target" "$link"
        fi
      fi 2>/dev/null || true
    '';
  };

  meta = {
    description = "Chrome for Testing headless shell, as pinned by T3 Code for page previews";
    homepage = "https://googlechromelabs.github.io/chrome-for-testing/";
    license = lib.licenses.bsd3;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "chrome-headless-shell";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
