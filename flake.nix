{
  description = "T3 Code (stable and nightly), repackaged from upstream releases and updated hourly";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;

      # The systems upstream publishes both a CLI and a desktop build for.
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = f: lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});

      # Written by scripts/update.sh; never edit by hand.
      sources = lib.importJSON ./sources.json;

      updateScript =
        pkgs:
        pkgs.writeShellApplication {
          name = "t3code-update";
          runtimeInputs = [
            pkgs.curl
            pkgs.jq
          ];
          # The script locates update.jq next to itself, so run it from a copy of scripts/.
          text = ''exec ${./scripts}/update.sh "''${1:-sources.json}"'';
        };
    in
    {
      overlays.default =
        final: _prev:
        import ./pkgs {
          pkgs = final;
          inherit sources;
        };

      # `programs.t3code.{enable,channel,...}`; see modules/t3code.nix.
      nixosModules.default = import ./modules/t3code.nix { inherit sources; } "nixos";
      darwinModules.default = import ./modules/t3code.nix { inherit sources; } "darwin";
      homeModules.default = import ./modules/t3code.nix { inherit sources; } "homeManager";

      packages = forAllSystems (
        pkgs:
        let
          t3 = import ./pkgs { inherit pkgs sources; };
        in
        t3 // { default = t3.t3code; }
      );

      apps = forAllSystems (pkgs: {
        update = {
          type = "app";
          program = lib.getExe (updateScript pkgs);
          meta.description = "Point sources.json at the newest upstream T3 Code releases";
        };
      });

      checks = forAllSystems (
        pkgs:
        removeAttrs self.packages.${pkgs.stdenv.hostPlatform.system} [ "default" ]
        // {
          # writeShellApplication runs shellcheck on the wrapper; check the real script too.
          update-script = pkgs.runCommand "update-script-shellcheck" {
            nativeBuildInputs = [ pkgs.shellcheck ];
          } "shellcheck ${./scripts/update.sh} && touch $out";
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
          modules = import ./checks/modules.nix {
            inherit
              pkgs
              nixpkgs
              self
              sources
              ;
          };
        }
      );

      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          packages = with pkgs; [
            curl
            jq
            shellcheck
            nixfmt-tree
          ];
        };
      });

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);
    };
}
