{ pkgs, sources }:

let
  # The pin is null when update.sh could not read it from upstream
  previewBrowser =
    channel:
    let
      pin = sources.${channel}.previewBrowser or null;
    in
    if pin == null then null else pkgs.callPackage ./preview-browser.nix { source = pin; };

  args = channel: {
    inherit channel;
    source = sources.${channel};
    previewBrowser = previewBrowser channel;
  };
in
{
  t3code = pkgs.callPackage ./t3code.nix (args "stable");
  t3code-desktop = pkgs.callPackage ./t3code-desktop.nix (args "stable");
  t3code-nightly = pkgs.callPackage ./t3code.nix (args "nightly");
  t3code-desktop-nightly = pkgs.callPackage ./t3code-desktop.nix (args "nightly");
}
