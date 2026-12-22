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

Add `t3-nix` to your `flake.nix` inputs (omit `inputs.nixpkgs.follows` for [binary cache](#binary-cache) hits):

```nix
inputs.t3-nix.url = "github:Supergamer1337/t3-nix";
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
| `pinnedNixpkgs` | `true` | Use cached builds from this flake's `nixpkgs` (`false` builds against your `pkgs`) |
| `cli.enable` | `true` | Install the `t3` CLI and server |
| `cli.package` | per `channel` | Override the CLI package |
| `desktop.enable` | `true` | Install `t3code-desktop` |
| `desktop.package` | per `channel` | Override the desktop package |
| `previewBrowser.enable` | `true` | Bundle headless Chromium for page previews |
| `providerPackages` | `[ ]` | Extra packages on T3 Code's `PATH` (e.g. agent CLIs) |

Setting `cli.package` or `desktop.package` overrides `channel`, `pinnedNixpkgs`, `previewBrowser.enable`, and `providerPackages` for that package.

### Packages / overlay

Use `t3-nix.packages.${system}` directly (cached) or apply `t3-nix.overlays.default` (built against your `pkgs`):

```nix
# Packages
environment.systemPackages = [
  inputs.t3-nix.packages.${pkgs.stdenv.hostPlatform.system}.t3code
  inputs.t3-nix.packages.${pkgs.stdenv.hostPlatform.system}.t3code-desktop
];

# Overlay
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

## Binary cache

Prebuilt packages are cached on [Cachix](https://t3-nix.cachix.org). Run `cachix use t3-nix` or add it to your Nix configuration:

```nix
nix.settings = {
  extra-substituters = [ "https://t3-nix.cachix.org" ];
  extra-trusted-public-keys = [ "t3-nix.cachix.org-1:W0hAtauS8ZU2I6rvE+mp7LTN33g2IVFj77qXDPV3OtY=" ];
};
```

## Notes

- Update with `nix flake update t3-nix`.
- Page previews symlink the bundled headless Chromium into `${T3CODE_HOME:-~/.t3}/tools/chrome-headless-shell` at startup so `nix-ld` is not required (`previewBrowser.enable = false` disables this).
- Wrappers default `T3CODE_TELEMETRY_ENABLED=false` and (on desktop) `T3CODE_DISABLE_AUTO_UPDATE=true`. Setting either in your environment takes precedence.
- T3 Code normally stops fetching its [model manifest](https://github.com/pingdotgg/t3code/blob/main/apps/server/src/provider/model-manifest.json) when its "Provider update checks" setting (`enableProviderUpdateChecks`) is off, so new models may not appear. These packages are patched to always fetch it from GitHub, so you can turn off update checks and still get new models. The description in T3 Code's settings still shows the upstream behavior.
- Wrappers also default `ENVFS_RESOLVE_ALWAYS=1`, so on systems using [envfs](https://github.com/Mic92/envfs) T3 Code can start scripts whose interpreter is a path like `/bin/bash`.
