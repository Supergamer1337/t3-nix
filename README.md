<img src="assets/icon.svg" width="64" height="64" alt="">

# t3-nix

Nix packages for [T3 Code](https://t3.codes), stable and nightly, that follow upstream within the
hour. A GitHub Actions job checks [pingdotgg/t3code releases](https://github.com/pingdotgg/t3code/releases)
every hour. When a new release appears, it builds the new packages and commits them to `main`.

| Package                  | What                              | Runs                          |
| ------------------------ | --------------------------------- | ----------------------------- |
| `t3code` (default)       | `t3` CLI and server, stable       | `t3`                          |
| `t3code-desktop`         | Desktop app, stable               | `t3code-desktop`              |
| `t3code-nightly`         | `t3` CLI and server, nightly      | `t3`                          |
| `t3code-desktop-nightly` | Desktop app, nightly              | `t3code-desktop`              |

Systems: `x86_64-linux` and `aarch64-linux`. Upstream ships stable and nightly as alternatives
with the same command names, so install one channel of each package, not both.

Page previews work out of the box, with no nix-ld needed. See
[Preview browser](#preview-browser).

## Use

Try it without installing anything:

```sh
nix run github:Supergamer1337/t3-nix                    # t3, stable
nix run github:Supergamer1337/t3-nix#t3code-desktop-nightly
```

### NixOS module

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
            channel = "nightly"; # or "stable" (the default)
            # desktop.enable = false; # on headless machines: just the `t3` CLI and server
          };
        }
      ];
    };
  };
}
```

| Option                                    | Default    | Meaning                                                   |
| ----------------------------------------- | ---------- | --------------------------------------------------------- |
| `programs.t3code.enable`                  | `false`    | Install T3 Code                                           |
| `programs.t3code.channel`                 | `"stable"` | `"stable"` or `"nightly"`                                 |
| `programs.t3code.cli.enable`              | `true`     | Install `t3`                                              |
| `programs.t3code.desktop.enable`          | `true`     | Install `t3code-desktop`                                  |
| `programs.t3code.previewBrowser.enable`   | `true`     | Bundle the headless Chrome used for page previews (see [Preview browser](#preview-browser)) |
| `programs.t3code.providerPackages`        | `[ ]`      | Extra programs on T3 Code's PATH, such as agent CLIs      |
| `programs.t3code.package`, `desktopPackage` | per channel | Override the packages entirely                        |

The same module is available for home-manager as `t3-nix.homeModules.default`. It takes the same
options and installs into `home.packages`.

Run `nix flake update t3-nix` to pick up new releases. Every update is its own commit, so
`github:Supergamer1337/t3-nix/<rev>` pins any earlier version.

### Packages and overlay

Without the module, use `t3-nix.packages.${system}.t3code-desktop-nightly` and so on directly. Or
apply `t3-nix.overlays.default` and use `pkgs.t3code`, `pkgs.t3code-nightly`, and so on. Both the
module and the overlay build from your own `pkgs`, so they follow your nixpkgs.

While this repository is private, Nix needs a GitHub token to fetch it. Set
`access-tokens = github.com=<token>` in `nix.conf`, but keep the token out of the world-readable Nix
store: on NixOS, `!include` a secrets file from `nix.extraOptions`. A public repository needs no
token.

### Agent CLIs on PATH

T3 Code finds agents (`codex`, `claude`, `opencode`, ...) on your `PATH`, and the desktop app also
reads your login shell's environment. To pin specific builds into the wrapper, as llm-agents.nix
does, pass them in:

```nix
t3code-desktop.override {
  providerPackages = with inputs.llm-agents.packages.${system}; [ codex claude-code opencode ];
}
```

With the module, set `programs.t3code.providerPackages` instead.

### Preview browser

For page previews, T3 Code runs a Chrome for Testing headless shell. Each release pins the exact
version and sha256 in its source, and T3 Code normally downloads that build into
`~/.t3/tools/chrome-headless-shell/` on first use. On NixOS that download can't run without
nix-ld.

This flake packages that same pinned build (same version, same sha256) and patches it to run on
NixOS. Each time `t3` or `t3code-desktop` starts, the wrapper symlinks the patched build to the
path T3 Code checks:

```
${T3CODE_HOME:-~/.t3}/tools/chrome-headless-shell/<platform>/<version>
```

T3 Code then treats the browser as installed and never downloads it. The wrapper never replaces a
real directory already at that path.

To opt out, set `programs.t3code.previewBrowser.enable = false`, or use
`t3code.override { previewBrowser = null; }`. T3 Code then downloads the browser itself, which
needs `programs.nix-ld`.

## How it works

- **Binaries, not source builds.** The packages repackage upstream's release artifacts:
  - `t3` comes from the `t3-<version>-<platform>.tar.gz` CLI tarball, a Node single-executable app
    with its native addons.
  - The desktop app comes from the `.deb`.
  - Everything is patched with `autoPatchelf`. Electron runs directly, not inside an AppImage
    sandbox, so `sudo` and the host environment keep working in the app's terminals.

  An update only needs each asset's URL and sha256, and GitHub publishes those in the release
  metadata. That is why updates don't break on pnpm or cargo hash changes.
- **[`sources.json`](sources.json)** pins one release per channel, plus that release's preview
  browser. It is generated, so don't edit it by hand.
  - [`scripts/update.sh`](scripts/update.sh) rewrites it from the GitHub API, picking the newest
    release whose assets have all finished uploading.
  - It reads the browser pin from that release's `PreviewBrowser.ts`. If upstream ever moves the
    pin, the update still goes through, without a bundled browser, and the workflow run shows a
    warning.
  - Run it yourself with `nix run .#update`.
- **[`.github/workflows/update.yml`](.github/workflows/update.yml)** runs hourly at :23:
  - When nothing is new, it stops after a few seconds without installing Nix.
  - When something is new, it evaluates every system, builds the changed packages on
    x86_64-linux, and commits `sources.json` (for example `t3code: nightly 0.1.17-nightly.… -> …`).
  - A failing build never reaches `main`.
  - On Mondays it also bumps nixpkgs in `flake.lock`.
  - You can also run it manually from the Actions tab.
- **[`.github/workflows/ci.yml`](.github/workflows/ci.yml)** builds every package on pushes and
  pull requests.

### Defaults the wrappers set

All of these use `--set-default`, so your own environment overrides them:

- `T3CODE_TELEMETRY_ENABLED=false`, as in llm-agents.nix.
- `T3CODE_DISABLE_AUTO_UPDATE=true` for the desktop app. It cannot update itself inside the Nix
  store, and the `.deb` build would otherwise offer to run `dpkg`.
- `T3CODE_DESKTOP_LAUNCHER_PATH` points at the wrapper, so the `t3code://` URL handler starts the
  wrapped app.

### Differences from llm-agents.nix

- **Built from upstream's binaries, not compiled from source.** The trade-off is that new releases
  arrive within the hour instead of days later.
- **The preview browser is the build upstream pins.** llm-agents.nix patches T3 Code to use
  nixpkgs' Playwright headless shell instead. That build is currently 156.0.8078.4, older than the
  156.0.8078.70 minimum that upstream's source calls safe.
- **No agent CLIs on the wrapper's PATH by default.** See
  [Agent CLIs on PATH](#agent-clis-on-path) to add them.
- **Linux only.** aarch64-linux evaluates in CI, but only x86_64-linux is built there.

## Binary cache (optional)

The packages are mostly downloads plus a patchelf pass, so a cache saves little. If you want one
anyway, create a [Cachix](https://cachix.org) cache, then on this repository:

1. Set the variable `CACHIX_NAME`.
2. Set the secret `CACHIX_AUTH_TOKEN`.

Both workflows then push what they build. Add the cache to your `nix.settings.substituters` and
`trusted-public-keys`.

## Development

`direnv allow` (or `nix develop`) gives you `curl`, `jq`, `shellcheck` and `nixfmt`.

- `nix fmt` formats the code.
- `nix flake check` builds everything for your system.
- `nix build .#t3code-desktop-nightly` builds one package.
