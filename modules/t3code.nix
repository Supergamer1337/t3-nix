{ sources }:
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
        Upstream release channel to install. Both channels use the same command names, so a
        machine gets one or the other.
      '';
    };

    cli = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to install the `t3` CLI and server.";
      };

      package = mkOption {
        type = types.package;
        default = pick "t3code";
        defaultText = literalExpression "t3code or t3code-nightly, per `channel`, `previewBrowser` and `providerPackages`";
        description = "The CLI package to install.";
      };
    };

    desktop = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to install the desktop app (`t3code-desktop`). Turn it off on headless machines.";
      };

      package = mkOption {
        type = types.package;
        default = pick "t3code-desktop";
        defaultText = literalExpression "t3code-desktop or t3code-desktop-nightly, per `channel`, `previewBrowser` and `providerPackages`";
        description = "The desktop app package to install.";
      };
    };

    previewBrowser.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to bundle the headless Chrome that T3 Code uses for page previews, patched to run
        on NixOS. When disabled, T3 Code downloads it on first use and it only runs with nix-ld.
      '';
    };

    providerPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      example = literalExpression "with pkgs; [ codex claude-code ]";
      description = "Programs to put on T3 Code's PATH, such as agent CLIs.";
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
    ) (optional cfg.cli.enable cfg.cli.package ++ optional cfg.desktop.enable cfg.desktop.package)
  );
}
