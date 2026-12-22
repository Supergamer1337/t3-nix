{
  lib,
  stdenv,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  makeShellWrapper,
  installShellFiles,
  lndir,
  vulkan-loader,
  source,
  channel,
  providerPackages ? [ ],
  previewBrowser ? null,
}:

let
  inherit (stdenv.hostPlatform) system;
  asset = source.cli.${system} or (throw "t3code: no upstream CLI build for ${system}");

  pname = if channel == "stable" then "t3code" else "t3code-${channel}";

  meta = {
    description = "Control surface for coding agents (${channel} CLI and server)";
    homepage = "https://t3.codes";
    changelog = "https://github.com/pingdotgg/t3code/releases/tag/${source.tag}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "t3";
    platforms = builtins.attrNames source.cli;
  };

  # The wrapper options are not built in here, so the binary cache serves this whatever they are set to
  unwrapped = stdenv.mkDerivation {
    pname = "${pname}-unwrapped";
    inherit (source) version;

    src = fetchurl { inherit (asset) url sha256; };

    strictDeps = true;

    nativeBuildInputs = [
      autoPatchelfHook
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

      mkdir -p "$out/libexec/t3code"
      cp -r . "$out/libexec/t3code"

      # autoPatchelf cannot satisfy the musl builds of native addons and Node never loads them
      find "$out/libexec/t3code/node_modules" -name '*musl*' -prune -exec rm -rf {} +

      bash ${../scripts/patch-model-manifest.sh} "$out/libexec/t3code/t3"

      runHook postInstall
    '';

    # The autoPatchelf hook runs after postFixup but the completions need a patched t3
    dontAutoPatchelf = true;
    postFixup = ''
      autoPatchelf -- "$out"
    ''
    + lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
      for shell in bash fish zsh; do
        installShellCompletion --cmd t3 --"$shell" \
          <(HOME="$TMPDIR" T3CODE_TELEMETRY_ENABLED=false "$out/libexec/t3code/t3" --completions "$shell")
      done
    '';

    doInstallCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
    installCheckPhase = ''
      runHook preInstallCheck
      reported=$(HOME="$TMPDIR" T3CODE_TELEMETRY_ENABLED=false "$out/libexec/t3code/t3" --version)
      echo "t3 --version: $reported"
      if [[ $reported != *"$version"* ]]; then
        echo "error: expected t3 to report version $version" >&2
        exit 1
      fi
      runHook postInstallCheck
    '';

    meta = removeAttrs meta [ "mainProgram" ];
  };
in
stdenvNoCC.mkDerivation {
  inherit pname;
  inherit (source) version;

  dontUnpack = true;

  nativeBuildInputs = [
    makeShellWrapper
    lndir
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/bin" "$out/share"
    lndir -silent ${unwrapped}/share "$out/share"

    makeShellWrapper ${unwrapped}/libexec/t3code/t3 "$out/bin/t3" \
      ${lib.optionalString (previewBrowser != null) "--run ${previewBrowser.link}"} \
      ${
        lib.optionalString (providerPackages != [ ]) "--prefix PATH : ${lib.makeBinPath providerPackages}"
      } \
      --set-default T3CODE_TELEMETRY_ENABLED false \
      --set-default ENVFS_RESOLVE_ALWAYS 1

    runHook postInstall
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
