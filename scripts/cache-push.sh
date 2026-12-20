#!/usr/bin/env bash
# Pushes the given flake attributes (e.g. .#t3code) to Cachix and pins each one as
# <attr>-<system>. The 5 GB limit is shared with every nightly, and garbage collection
# skips pinned paths, so the newest build of each package always stays in the cache.
set -euo pipefail

cache=${CACHIX_CACHE:-t3-nix}
system=$(nix config show system)

for attr in "$@"; do
  path=$(nix build --no-link --print-out-paths "$attr")
  cachix push "$cache" "$path"
  cachix pin "$cache" "${attr#*#}-$system" "$path" --keep-revisions 1
done
