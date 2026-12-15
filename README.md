<img src="assets/icon.svg" width="64" height="64" alt="">

# t3-nix

A Nix flake that packages stable and nightly [T3 Code](https://github.com/pingdotgg/t3code) releases for Linux.

A GitHub Actions job checks upstream releases every hour, verifies the build, and commits new versions to `main`. The packages patch upstream's prebuilt Linux release binaries for NixOS, so updates track upstream within the hour. Run `nix flake update t3-nix` to pick up new releases.

To try the stable CLI without installing it, run `nix run github:Supergamer1337/t3-nix`.

## Usage

Add the flake to your NixOS configuration and enable `programs.t3code`.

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

The same module is available for home-manager as `t3-nix.homeModules.default` and installs into `home.packages`. If you do not use the module, the flake also exposes `overlays.default` and `packages.<system>.*` (`t3code`, `t3code-desktop`, `t3code-nightly`, and `t3code-desktop-nightly`).

## Good to know

- **Private repository.** This repository is currently private, so Nix needs a GitHub token to fetch it. Set `access-tokens = github.com=<token>` in `nix.conf` and keep the token out of the world-readable Nix store. On NixOS, load it from a secrets file with `!include` in `nix.extraOptions`.
- **One channel per machine.** Stable and nightly use the same `t3` and `t3code-desktop` command names, so install one channel per machine.
- **Custom package overrides.** Setting `cli.package` or `desktop.package` yourself replaces the module's default package wiring, so `channel`, `previewBrowser.enable`, and `providerPackages` stop applying to that package.
- **Agent CLIs on `PATH`.** T3 Code finds agent CLIs such as `codex` and `claude` on `PATH`. Add their packages to `providerPackages` to put them on the wrapper's `PATH`.
- **Preview browser.** On start, the wrappers symlink the bundled headless browser into `${T3CODE_HOME:-~/.t3}/tools/chrome-headless-shell/<platform>/<version>` so T3 Code skips downloading a build that needs `nix-ld`. Existing real directories at that path stay untouched. If you turn `previewBrowser.enable` off, page previews need `programs.nix-ld`.
- **Wrapper defaults.** The wrappers default `T3CODE_TELEMETRY_ENABLED` to `false` and set `T3CODE_DISABLE_AUTO_UPDATE=true` on the desktop app so it updates through Nix. Your own environment variables override both defaults.
- **Linux only and local builds.** Only `x86_64-linux` and `aarch64-linux` are supported. There is no binary cache, so each machine builds the packages locally. Local builds finish quickly because the derivations only unpack and patch existing binaries.

For working on this repository, `nix develop` provides the dev tools and `nix flake check` validates and builds the packages.
