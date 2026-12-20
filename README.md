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

## Flake setup

Add `t3-nix` to your `flake.nix` inputs:

```nix
inputs.t3-nix = {
  url = "github:Supergamer1337/t3-nix";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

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
| `cli.enable` | `true` | Install the `t3` CLI and server |
| `cli.package` | per `channel` | Override the CLI package |
| `desktop.enable` | `true` | Install `t3code-desktop` |
| `desktop.package` | per `channel` | Override the desktop package |
| `previewBrowser.enable` | `true` | Bundle headless Chromium for page previews |
| `providerPackages` | `[ ]` | Extra packages on T3 Code's `PATH` (e.g. agent CLIs) |

Setting `cli.package` or `desktop.package` overrides `channel`, `previewBrowser.enable`, and `providerPackages` for that package.

### Overlay / packages

Apply `t3-nix.overlays.default` or pull directly from `t3-nix.packages.${system}`:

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

- Update with `nix flake update t3-nix`. There is no binary cache, though local builds are fast (unpack + `autoPatchelf` on upstream binaries).
- Page previews symlink the bundled headless Chromium into `${T3CODE_HOME:-~/.t3}/tools/chrome-headless-shell` at startup so `nix-ld` is not required (`previewBrowser.enable = false` disables this).
- Wrappers default `T3CODE_TELEMETRY_ENABLED=false` and (on desktop) `T3CODE_DISABLE_AUTO_UPDATE=true`; setting either in your environment takes precedence.
