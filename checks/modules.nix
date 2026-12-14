# Evaluates the NixOS, nix-darwin and home-manager modules, without building anything, and checks
# that each installs the right packages. Failures surface during `nix flake check --no-build`.
{
  pkgs,
  nixpkgs,
  self,
  sources,
}:

let
  inherit (pkgs) lib;

  nixos =
    (nixpkgs.lib.nixosSystem {
      modules = [
        self.nixosModules.default
        {
          nixpkgs.hostPlatform = pkgs.stdenv.hostPlatform.system;
          boot.loader.grub.enable = false;
          fileSystems."/" = {
            device = "none";
            fsType = "tmpfs";
          };
          system.stateVersion = lib.trivial.release;
          programs.t3code = {
            enable = true;
            channel = "nightly";
          };
        }
      ];
    }).config;

  # home-manager and nix-darwin aren't inputs, so declare just the option the module sets.
  stubbed =
    module: class: path: config:
    (lib.evalModules {
      inherit class;
      modules = [
        module
        {
          config._module.args.pkgs = pkgs;
          options = lib.setAttrByPath path (
            lib.mkOption {
              type = lib.types.listOf lib.types.package;
              default = [ ];
            }
          );
        }
        { programs.t3code = config; }
      ];
    }).config;

  home = stubbed self.homeModules.default "homeManager" [ "home" "packages" ] {
    enable = true;
    desktop.enable = false;
  };
  darwin = stubbed self.darwinModules.default "darwin" [ "environment" "systemPackages" ] {
    enable = true;
    cli.enable = false;
  };

  t3Names = packages: lib.filter (lib.hasPrefix "t3code") (map (p: p.name) packages);
  expect =
    what: actual: expected:
    lib.assertMsg (
      actual == expected
    ) "${what}: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";
in
assert expect "NixOS, nightly" (t3Names nixos.environment.systemPackages) [
  "t3code-nightly-${sources.nightly.version}"
  "t3code-desktop-nightly-${sources.nightly.version}"
];
assert expect "NixOS enables nix-ld for previews" nixos.programs.nix-ld.enable true;
assert expect "NixOS gives nix-ld NSS" (lib.elem pkgs.nss nixos.programs.nix-ld.libraries) true;
assert expect "home-manager, CLI only" (t3Names home.home.packages) [
  "t3code-${sources.stable.version}"
];
assert expect "nix-darwin, desktop only" (t3Names darwin.environment.systemPackages) [
  "t3code-desktop-${sources.stable.version}"
];
pkgs.writeText "t3-nix-module-checks" "ok\n"
