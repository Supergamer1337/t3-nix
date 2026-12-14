# `programs.t3code`: one module body for NixOS and home-manager.
#
# Packages are built from the configuration's own `pkgs`, like the overlay, so they follow the
# system's nixpkgs.
{ sources }:
# "nixos" or "homeManager".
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
    mkEnableOption
    mkIf
    mkOption
    optional
    optionalAttrs
    types
    ;

  cfg = config.programs.t3code;
  t3 = import ../pkgs { inherit pkgs sources; };

  # t3code / t3code-nightly, t3code-desktop / t3code-desktop-nightly, adjusted per the options.
  pick =
    name:
    let
      package = t3.${name + lib.optionalString (cfg.channel != "stable") "-${cfg.channel}"};
    in
    package.override (
      optionalAttrs (cfg.providerPackages != [ ]) { inherit (cfg) providerPackages; }
      // optionalAttrs (!cfg.previewBrowser.enable) { previewBrowser = null; }
    );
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

    previewBrowser.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to bundle the headless Chrome that T3 Code uses for page previews: the exact
        build each release pins, patched to run on NixOS. When disabled, T3 Code downloads that
        build itself on first use, which needs `programs.nix-ld` to run.
      '';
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
      default = pick "t3code";
      defaultText = literalExpression "t3code or t3code-nightly, per `channel`, `previewBrowser` and `providerPackages`";
      description = "The CLI package to install.";
    };

    desktopPackage = mkOption {
      type = types.package;
      default = pick "t3code-desktop";
      defaultText = literalExpression "t3code-desktop or t3code-desktop-nightly, per `channel`, `previewBrowser` and `providerPackages`";
      description = "The desktop app package to install.";
    };
  };

  config = mkIf cfg.enable (
    lib.setAttrByPath (
      if class == "homeManager" then
        [
          "home"
          "packages"
        ]
      else
        [
          "environment"
          "systemPackages"
        ]
    ) (optional cfg.cli.enable cfg.package ++ optional cfg.desktop.enable cfg.desktopPackage)
  );
}
