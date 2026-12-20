{
  sources,
  packages,
  binaryCache,
}:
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
  inherit (pkgs.stdenv.hostPlatform) system;

  t3 =
    if cfg.pinnedNixpkgs then
      packages.${system} or (throw "programs.t3code: t3-nix has no packages for ${system}")
    else
      import ../pkgs { inherit pkgs sources; };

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
      description = "The release channel to install.";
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
        defaultText = literalExpression "t3code or t3code-nightly with `previewBrowser` and `providerPackages` applied";
        description = "The package that provides `t3`.";
      };
    };

    desktop = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to install the desktop app.";
      };

      package = mkOption {
        type = types.package;
        default = pick "t3code-desktop";
        defaultText = literalExpression "t3code-desktop or t3code-desktop-nightly with `previewBrowser` and `providerPackages` applied";
        description = "The package that provides the desktop app.";
      };
    };

    previewBrowser.enable = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to provide the headless browser T3 Code uses for page previews. Without it T3 Code
        downloads its own, which needs nix-ld.
      '';
    };

    pinnedNixpkgs = mkOption {
      type = types.bool;
      default = true;
      description = ''
        Whether to use the packages t3-nix builds against its own pinned nixpkgs, which its binary
        cache serves. Set to false to build them locally against this configuration's `pkgs`, so that
        its overlays and nixpkgs config apply.
      '';
    };

    providerPackages = mkOption {
      type = types.listOf types.package;
      default = [ ];
      example = literalExpression "with pkgs; [ codex claude-code ]";
      description = "Programs to put on T3 Code's PATH, such as agent CLIs.";
    };
  };

  # Home Manager can only write nix.conf when nix.package is set, and the daemon ignores
  # substituters from untrusted users, so only the NixOS module offers this
  options.programs.t3code.binaryCache = lib.optionalAttrs (class == "nixos") {
    enable = mkOption {
      type = types.bool;
      default = cfg.pinnedNixpkgs;
      defaultText = literalExpression "config.programs.t3code.pinnedNixpkgs";
      description = ''
        Whether to add the t3-nix binary cache to `nix.settings`. Nix reads it from the rebuild after
        the one that adds it.
      '';
    };
  };

  config = mkIf cfg.enable (
    lib.mkMerge [
      (lib.setAttrByPath (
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
      ) (optional cfg.cli.enable cfg.cli.package ++ optional cfg.desktop.enable cfg.desktop.package))

      (lib.optionalAttrs (class == "nixos") {
        nix.settings = mkIf cfg.binaryCache.enable {
          substituters = [ binaryCache.url ];
          trusted-public-keys = [ binaryCache.publicKey ];
        };
      })
    ]
  );
}
