# `programs.t3code`: one module body for NixOS, nix-darwin and home-manager.
#
# Packages are built from the configuration's own `pkgs`, like the overlay, so they follow the
# system's nixpkgs.
{ sources }:
# "nixos", "darwin" or "homeManager".
class:

{
  config,
  lib,
  pkgs,
  ...
}:

let
  inherit (lib)
    literalExpression
    mkDefault
    mkEnableOption
    mkIf
    mkMerge
    mkOption
    optional
    optionalAttrs
    types
    ;

  cfg = config.programs.t3code;
  t3 = import ../pkgs { inherit pkgs sources; };

  # t3code / t3code-nightly, t3code-desktop / t3code-desktop-nightly
  pick = name: t3.${name + lib.optionalString (cfg.channel != "stable") "-${cfg.channel}"};
  withProviders =
    package:
    if cfg.providerPackages == [ ] then
      package
    else
      package.override { inherit (cfg) providerPackages; };

  packagesOption =
    if class == "homeManager" then
      [
        "home"
        "packages"
      ]
    else
      [
        "environment"
        "systemPackages"
      ];

  # What upstream's downloaded chrome-headless-shell links against (its NEEDED entries).
  previewBrowserLibraries = with pkgs; [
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
in
{
  _class = class;
  key = "t3-nix/modules/t3code.nix#${class}";

  options.programs.t3code = {
    enable = mkEnableOption "T3 Code, a control surface for coding agents";

    channel = mkOption {
      type = types.enum [
        "stable"
        "nightly"
      ];
      default = "stable";
      description = ''
        Upstream release channel to install. Both are kept within an hour of upstream. They
        share command names (`t3`, `t3code-desktop`), so a machine gets one or the other.
      '';
    };

    cli.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to install the `t3` CLI and server.";
    };

    desktop.enable = mkOption {
      type = types.bool;
      default = true;
      description = "Whether to install the desktop app (`t3code-desktop`). Turn it off on headless machines.";
    };

    providerPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      example = literalExpression "with pkgs; [ codex claude-code ]";
      description = ''
        Programs to put on T3 Code's PATH, such as agent CLIs. Agents already on your PATH are
        found without this.
      '';
    };

    package = mkOption {
      type = types.package;
      default = withProviders (pick "t3code");
      defaultText = literalExpression "t3code or t3code-nightly, per `channel`, with `providerPackages`";
      description = "The CLI package to install.";
    };

    desktopPackage = mkOption {
      type = types.package;
      default = withProviders (pick "t3code-desktop");
      defaultText = literalExpression "t3code-desktop or t3code-desktop-nightly, per `channel`, with `providerPackages`";
      description = "The desktop app package to install.";
    };
  }
  // optionalAttrs (class == "nixos") {
    previewBrowser.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to make page previews work. T3 Code downloads a pinned headless Chrome on first
        use; this enables `programs.nix-ld` with the libraries that browser needs so it can run.
      '';
    };
  };

  config = mkIf cfg.enable (mkMerge [
    (lib.setAttrByPath packagesOption (
      optional cfg.cli.enable cfg.package ++ optional cfg.desktop.enable cfg.desktopPackage
    ))
    (optionalAttrs (class == "nixos") (
      mkIf cfg.previewBrowser.enable {
        programs.nix-ld = {
          enable = mkDefault true;
          libraries = previewBrowserLibraries;
        };
      }
    ))
  ]);
}
