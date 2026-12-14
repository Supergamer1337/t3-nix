# The `t3` CLI/server, repackaged from upstream's prebuilt release tarball.
#
# The tarball holds `t3` (a Node single-executable app with RUNPATH $ORIGIN/lib), the web client,
# native node addons and the resource monitor; all of it is patched with autoPatchelf.
{
  lib,
  stdenv,
  fetchurl,
  autoPatchelfHook,
  makeShellWrapper,
  installShellFiles,
  vulkan-loader,

  # One channel entry from sources.json, and its name ("stable" or "nightly").
  source,
  channel,

  # Extra programs on t3's PATH, such as agent CLIs (codex, claude-code, ...).
  providerPackages ? [ ],

  # The headless Chrome for page previews (./preview-browser.nix). With null, T3 Code downloads
  # it on first use instead, and that download only runs with nix-ld.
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
  # Upstream ships t3 unstripped; leave the embedded app and native addons untouched.
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/libexec/t3code" "$out/bin"
    cp -r . "$out/libexec/t3code"

    # musl builds of native addons can't link against glibc; Node loads the gnu ones.
    find "$out/libexec/t3code/node_modules" -name '*musl*' -prune -exec rm -rf {} +

    makeShellWrapper "$out/libexec/t3code/t3" "$out/bin/t3" \
      ${lib.optionalString (previewBrowser != null) "--run ${previewBrowser.link}"} \
      ${
        lib.optionalString (providerPackages != [ ]) "--prefix PATH : ${lib.makeBinPath providerPackages}"
      } \
      --set-default T3CODE_TELEMETRY_ENABLED false

    runHook postInstall
  '';

  # Patch explicitly, so the completions below can run the patched binary.
  dontAutoPatchelf = true;
  postFixup = ''
    autoPatchelf -- "$out"
  ''
  + lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
    for shell in bash fish zsh; do
      installShellCompletion --cmd t3 --"$shell" <(HOME="$TMPDIR" "$out/bin/t3" --completions "$shell")
    done
  '';

  # `t3 --version` loads the embedded app, so it catches a binary that patching broke.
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
