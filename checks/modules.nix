# Evaluates the NixOS and home-manager modules, without building anything, and checks that each
# installs the right packages. Failures surface during `nix flake check --no-build`.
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

  # home-manager isn't an input, so declare just the option the module sets.
  home =
    (lib.evalModules {
      class = "homeManager";
      modules = [
        self.homeModules.default
        {
          config._module.args.pkgs = pkgs;
          options.home.packages = lib.mkOption {
            type = lib.types.listOf lib.types.package;
            default = [ ];
          };
        }
        {
          programs.t3code = {
            enable = true;
            desktop.enable = false;
            previewBrowser.enable = false;
          };
        }
      ];
    }).config;

  t3Packages = lib.filter (p: lib.hasPrefix "t3code" p.name);
  names = map (p: p.name);
  expect =
    what: actual: expected:
    lib.assertMsg (
      actual == expected
    ) "${what}: expected ${builtins.toJSON expected}, got ${builtins.toJSON actual}";

  nixosT3 = t3Packages nixos.environment.systemPackages;
  homeT3 = t3Packages home.home.packages;
in
assert expect "NixOS, nightly" (names nixosT3) [
  "t3code-nightly-${sources.nightly.version}"
  "t3code-desktop-nightly-${sources.nightly.version}"
];
assert expect "NixOS bundles the preview browser" (map (p: p.previewBrowser != null) nixosT3) [
  true
  true
];
assert expect "NixOS leaves nix-ld alone" nixos.programs.nix-ld.enable false;
assert expect "home-manager, CLI only" (names homeT3) [ "t3code-${sources.stable.version}" ];
assert expect "home-manager, preview browser off" (map (p: p.previewBrowser) homeT3) [ null ];
pkgs.writeText "t3-nix-module-checks" "ok\n"
