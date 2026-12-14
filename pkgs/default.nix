# Every package this flake provides, for one nixpkgs instance. Used by both `packages` and
# `overlays.default`.
{ pkgs, sources }:

let
  cli =
    channel:
    pkgs.callPackage ./t3code.nix {
      inherit channel;
      source = sources.${channel};
    };
  desktop =
    channel:
    pkgs.callPackage ./t3code-desktop.nix {
      inherit channel;
      source = sources.${channel};
    };
in
{
  t3code = cli "stable";
  t3code-desktop = desktop "stable";
  t3code-nightly = cli "nightly";
  t3code-desktop-nightly = desktop "nightly";
}
