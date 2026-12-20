# t3-nix

[![CI](https://github.com/Supergamer1337/t3-nix/actions/workflows/ci.yml/badge.svg)](https://github.com/Supergamer1337/t3-nix/actions/workflows/ci.yml)
[![Update](https://github.com/Supergamer1337/t3-nix/actions/workflows/update.yml/badge.svg)](https://github.com/Supergamer1337/t3-nix/actions/workflows/update.yml)

Nix flake for [T3 Code](https://t3.codes) (stable and nightly), repackaged from [upstream Linux releases](https://github.com/pingdotgg/t3code/releases) and updated hourly. Supports `x86_64-linux` and `aarch64-linux`.

## Try it

```sh
nix run github:Supergamer1337/t3-nix                # stable CLI (t3)
nix run github:Supergamer1337/t3-nix#t3code-desktop # stable desktop
nix run github:Supergamer1337/t3-nix#t3code-nightly # nightly CLI
```

## Binary cache

CI builds every package for both systems and pushes it to [Cachix](https://t3-nix.cachix.org) before an update lands on `main`, so nothing needs to build locally. The newest stable and nightly builds are pinned so they stay in the cache. Older nightlies are evicted as new ones arrive. To use the cache:

- `nix run` and `nix build` on this flake offer to add it from the flake's `nixConfig`. This only works if you are a trusted user.
- The NixOS module adds it to `nix.settings` (`programs.t3code.binaryCache.enable`). It takes effect from the rebuild after the one that enables the module.
- Otherwise, add it to your Nix configuration yourself:

```nix
nix.settings = {
  substituters = [ "https://t3-nix.cachix.org" ];
  trusted-public-keys = [ "t3-nix.cachix.org-1:W0hAtauS8ZU2I6rvE+mp7LTN33g2IVFj77qXDPV3OtY=" ];
};
```

Cache hits need the packages from `t3-nix.packages.${system}`, or the modules with their default `pinnedNixpkgs = true`. The overlay builds against your own nixpkgs, so it always builds locally. That build is quick, because it only unpacks and patches the upstream binaries.

## Flake setup

Add `t3-nix` to your `flake.nix` inputs:

```nix
inputs.t3-nix.url = "github:Supergamer1337/t3-nix";
```

Don't set `inputs.nixpkgs.follows` on it. The binary cache only holds builds made against t3-nix's own pinned nixpkgs.

### NixOS / Home Manager

Import `t3-nix.nixosModules.default` (or `t3-nix.homeModules.default`):

```nix
{ inputs, pkgs, ... }:
{
  imports = [ inputs.t3-nix.nixosModules.default ];

  programs.t3code = {
    enable = true;
    # channel = "nightly";
    # providerPackages = with pkgs; [ codex claude-code ];
  };
}
```

Options under `programs.t3code`:

| Option | Default | Description |
| --- | --- | --- |
| `enable` | `false` | Install T3 Code |
| `channel` | `"stable"` | `"stable"` or `"nightly"` |
| `pinnedNixpkgs` | `true` | Use the builds made against t3-nix's pinned nixpkgs, which the binary cache serves. Set it to `false` to build locally against your `pkgs` |
| `binaryCache.enable` | `pinnedNixpkgs` | NixOS only: add the binary cache to `nix.settings` |
| `cli.enable` | `true` | Install the `t3` CLI and server |
| `cli.package` | per `channel` | Override the CLI package |
| `desktop.enable` | `true` | Install `t3code-desktop` |
| `desktop.package` | per `channel` | Override the desktop package |
| `previewBrowser.enable` | `true` | Bundle headless Chromium for page previews |
| `providerPackages` | `[ ]` | Extra packages on T3 Code's `PATH` (e.g. agent CLIs) |

Setting `cli.package` or `desktop.package` overrides `channel`, `pinnedNixpkgs`, `previewBrowser.enable`, and `providerPackages` for that package.

`providerPackages` and `previewBrowser.enable` only change a small wrapper script. The app itself still comes from the cache.

### Overlay / packages

Pull directly from `t3-nix.packages.${system}` (cached), or apply `t3-nix.overlays.default` (built locally against your nixpkgs):

```nix
nixpkgs.overlays = [ inputs.t3-nix.overlays.default ];
environment.systemPackages = [ pkgs.t3code pkgs.t3code-desktop ];
```

| Package | Channel | Binary |
| --- | --- | --- |
| `t3code` (`default`) | stable | `t3` |
| `t3code-desktop` | stable | `t3code-desktop` |
| `t3code-nightly` | nightly | `t3` |
| `t3code-desktop-nightly` | nightly | `t3code-desktop` |

Both channels expose the same binaries, so install only one channel at a time.

## Notes

- Update with `nix flake update t3-nix`.
- Page previews symlink the bundled headless Chromium into `${T3CODE_HOME:-~/.t3}/tools/chrome-headless-shell` at startup so `nix-ld` is not required (`previewBrowser.enable = false` disables this).
- Wrappers default `T3CODE_TELEMETRY_ENABLED=false` and (on desktop) `T3CODE_DISABLE_AUTO_UPDATE=true`; setting either in your environment takes precedence.
