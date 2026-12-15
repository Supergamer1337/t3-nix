<img src="assets/icon.svg" width="64" height="64" alt="">

# t3-nix

Stable and nightly [T3 Code](https://github.com/pingdotgg/t3code) for NixOS. A job checks upstream every hour and commits new releases here, and the packages are upstream's own Linux binaries patched to run under Nix. Run `nix flake update t3-nix` to update.

## Packages

| Package | Description |
| --- | --- |
| `t3code` | Stable `t3` CLI and server (`default`). |
| `t3code-desktop` | Stable `t3code-desktop` app. |
| `t3code-nightly` | Nightly `t3` CLI and server. |
| `t3code-desktop-nightly` | Nightly `t3code-desktop` app. |

Try the stable CLI without installing it using `nix run github:Supergamer1337/t3-nix`, or run any other package with `nix run github:Supergamer1337/t3-nix#<package>`. The flake also provides `overlays.default`, which adds all four packages to `pkgs`.

## Module

Add the flake to your NixOS configuration, import `t3-nix.nixosModules.default`, and enable `programs.t3code`.

```nix
{
  inputs.t3-nix = {
    url = "github:Supergamer1337/t3-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = { nixpkgs, t3-nix, ... }: {
    nixosConfigurations.my-machine = nixpkgs.lib.nixosSystem {
      modules = [
        t3-nix.nixosModules.default
        {
          programs.t3code = {
            enable = true;
            channel = "nightly";
          };
        }
      ];
    };
  };
}
```

| Option | Default | Description |
| --- | --- | --- |
| `programs.t3code.enable` | `false` | Install T3 Code. |
| `programs.t3code.channel` | `"stable"` | Release channel, either `"stable"` or `"nightly"`. |
| `programs.t3code.cli.enable` | `true` | Install the `t3` CLI and server. |
| `programs.t3code.cli.package` | per channel | Package providing `t3`. |
| `programs.t3code.desktop.enable` | `true` | Install the `t3code-desktop` app. |
| `programs.t3code.desktop.package` | per channel | Package providing the desktop app. |
| `programs.t3code.previewBrowser.enable` | `true` | Bundle the headless browser for page previews. |
| `programs.t3code.providerPackages` | `[ ]` | Extra packages placed on T3 Code's `PATH`, such as agent CLIs. |

The same module is available for home-manager as `t3-nix.homeModules.default` with the same options, installing into `home.packages`.

## Good to know

- **One channel per machine.** Stable and nightly both provide `t3` and `t3code-desktop`, so install one channel per machine.
- **Custom package overrides.** Setting `cli.package` or `desktop.package` overrides the module's default package, so `channel`, `previewBrowser.enable`, and `providerPackages` no longer apply to it.
- **Agent CLIs on `PATH`.** T3 Code looks for agent CLIs such as `codex` and `claude` on `PATH`. List their packages in `providerPackages` to make them available to T3 Code.
- **Preview browser.** On startup, the wrappers symlink the bundled headless browser into `${T3CODE_HOME:-~/.t3}/tools/chrome-headless-shell/<platform>/<version>` so T3 Code skips downloading a binary that requires `nix-ld`. A real directory already at that path stays untouched. If you disable `previewBrowser.enable`, page previews require `programs.nix-ld`.
- **Wrapper defaults.** The wrappers default `T3CODE_TELEMETRY_ENABLED` to `false`, and on the desktop app they also default `T3CODE_DISABLE_AUTO_UPDATE` to `true` so updates go through Nix. Any values you set in your environment take precedence.
- **Linux only and local builds.** Only `x86_64-linux` and `aarch64-linux` are supported. There is no binary cache, so packages build locally, though builds are quick because they only unpack and patch existing binaries.
