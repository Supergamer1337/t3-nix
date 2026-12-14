# Every package this flake provides, for one nixpkgs instance. Used by `packages`,
# `overlays.default` and the modules.
{ pkgs, sources }:

let
  # The headless Chrome a channel's release pins for page previews, or null if its pin couldn't
  # be read (then T3 Code downloads the browser itself, which needs nix-ld).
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
