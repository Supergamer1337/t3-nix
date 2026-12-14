{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeShellWrapper,
  installShellFiles,
  vulkan-loader,
  source,
  channel,
  providerPackages ? [ ],
  previewBrowser ? null,
}:

let
  inherit (stdenv.hostPlatform) system;
  asset = source.cli.${system} or (throw "t3code: no upstream CLI build for ${system}");
in
stdenv.mkDerivation {
  pname = if channel == "stable" then "t3code" else "t3code-${channel}";
  inherit (source) version;

  src = fetchurl { inherit (asset) url sha256; };

  strictDeps = true;

  nativeBuildInputs = [
    autoPatchelfHook
    makeShellWrapper
    installShellFiles
  ];

  buildInputs = [
    stdenv.cc.cc.lib
    vulkan-loader # transcribe-cpp GPU backend
  ];

  dontConfigure = true;
  dontBuild = true;
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/libexec/t3code" "$out/bin"
    cp -r . "$out/libexec/t3code"

    # autoPatchelf cannot satisfy the musl builds of native addons and Node never loads them
    find "$out/libexec/t3code/node_modules" -name '*musl*' -prune -exec rm -rf {} +

    makeShellWrapper "$out/libexec/t3code/t3" "$out/bin/t3" \
      ${lib.optionalString (previewBrowser != null) "--run ${previewBrowser.link}"} \
      ${
        lib.optionalString (providerPackages != [ ]) "--prefix PATH : ${lib.makeBinPath providerPackages}"
      } \
      --set-default T3CODE_TELEMETRY_ENABLED false

    runHook postInstall
  '';

  # The autoPatchelf hook runs after postFixup but the completions need a patched t3
  dontAutoPatchelf = true;
  postFixup = ''
    autoPatchelf -- "$out"
  ''
  + lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    for shell in bash fish zsh; do
      installShellCompletion --cmd t3 --"$shell" <(HOME="$TMPDIR" "$out/bin/t3" --completions "$shell")
    done
  '';

  doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  installCheckPhase = ''
    runHook preInstallCheck
    reported=$(HOME="$TMPDIR" "$out/bin/t3" --version)
    echo "t3 --version: $reported"
    if [[ $reported != *"$version"* ]]; then
      echo "error: expected t3 to report version $version" >&2
      exit 1
    fi
    runHook postInstallCheck
  '';

  passthru = {
    inherit channel providerPackages previewBrowser;
    inherit (source) tag;
  };

  meta = {
    description = "Control surface for coding agents (${channel} CLI and server)";
    homepage = "https://t3.codes";
    changelog = "https://github.com/pingdotgg/t3code/releases/tag/${source.tag}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "t3";
    platforms = builtins.attrNames source.cli;
  };
}
