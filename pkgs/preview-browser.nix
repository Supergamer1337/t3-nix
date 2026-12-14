# T3 Code downloads this pinned build into ~/.t3/tools where it only runs with nix-ld.
# The wrappers symlink this package there before T3 Code starts so it never downloads.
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
  source,
}:

let
  inherit (stdenv.hostPlatform) system;
  asset = source.${system} or (throw "t3code-preview-browser: no build pinned for ${system}");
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

  buildInputs = [
    alsa-lib
    at-spi2-core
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
    systemd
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
