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

Systems: `x86_64-linux`, `aarch64-linux`, `aarch64-darwin`. Upstream ships stable and nightly as
alternatives with the same command names, so install one channel of each package, not both.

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
| `programs.t3code.providerPackages`        | `[ ]`      | Extra programs on T3 Code's PATH, such as agent CLIs      |
| `programs.t3code.package`, `desktopPackage` | per channel | Override the packages entirely                        |
| `programs.t3code.previewBrowser.enable`   | `true`     | NixOS only: enable nix-ld so page previews work (see below) |

The same module is available for home-manager (`t3-nix.homeModules.default`, which installs into
`home.packages`) and nix-darwin (`t3-nix.darwinModules.default`). Both lack `previewBrowser`,
because nix-ld is a system-level setting.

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

## How it works

- **Binaries, not source builds.** The packages repackage upstream's release artifacts:
  - `t3` comes from the `t3-<version>-<platform>.tar.gz` CLI tarball, a Node single-executable app
    with its native addons.
  - The desktop app comes from the `.deb` on Linux, and from the signed `.app` zip on macOS.
  - On Linux everything is patched with `autoPatchelf`. Electron runs directly, not inside an
    AppImage sandbox, so `sudo` and the host environment keep working in the app's terminals.

  An update only needs each asset's URL and sha256, and GitHub publishes those in the release
  metadata. That is why updates don't break on pnpm or cargo hash changes.
- **[`sources.json`](sources.json)** pins one release per channel. It is generated, so don't edit
  it by hand. [`scripts/update.sh`](scripts/update.sh) rewrites it from the GitHub API and picks the
  newest release whose assets have all finished uploading. Run it yourself with `nix run .#update`.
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
- `T3CODE_DESKTOP_LAUNCHER_PATH` points at the wrapper on Linux, so the `t3code://` URL handler
  starts the wrapped app.

### Differences from llm-agents.nix

- **Built from upstream's binaries, not compiled from source.** The trade-off is that new releases
  arrive within the hour instead of days later.
- **Headless browser for previews.** T3 Code downloads upstream's pinned Chrome headless shell into
  `~/.t3/tools` on first use, as it does on every platform. That binary needs nix-ld on NixOS.
  - The NixOS module's `previewBrowser.enable` (on by default) turns on `programs.nix-ld` and
    adds the 17 libraries the browser links against.
  - Without the module, enable nix-ld yourself.
  - llm-agents.nix swaps in nixpkgs' Playwright headless shell instead. That build is currently
    156.0.8078.4, older than the 156.0.8078.70 minimum that upstream's source calls safe.
- **No agent CLIs on the wrapper's PATH by default.** See
  [Agent CLIs on PATH](#agent-clis-on-path) to add them.
- **Untested on macOS.** The macOS packages evaluate, but CI only builds Linux x86_64.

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
