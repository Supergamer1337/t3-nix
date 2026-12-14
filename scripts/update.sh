#!/usr/bin/env bash
# Point sources.json at the newest complete upstream T3 Code releases (stable and nightly).
#
#   scripts/update.sh [path/to/sources.json]     (or: nix run .#update)
#
# Needs curl and jq. Set GITHUB_TOKEN to avoid GitHub's 60 requests/hour anonymous limit.
# Prints one line per changed channel, such as "nightly 0.1.17-nightly.20261214.6183 ->
# 0.1.17-nightly.20261214.6195", and nothing when already up to date. Under GitHub Actions it
# also sets the step outputs `changed` (true/false), `channels` and `summary`.
set -euo pipefail

repo=${T3CODE_UPSTREAM:-pingdotgg/t3code}
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
file=${1:-$here/../sources.json}

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

api() {
  local auth=()
  if [[ -n ${GITHUB_TOKEN:-} ]]; then auth=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
  curl --fail --silent --show-error --location --retry 3 --retry-all-errors \
    -H "Accept: application/vnd.github+json" -H "X-GitHub-Api-Version: 2022-11-28" \
    "${auth[@]}" "https://api.github.com/repos/$repo/$1"
}

output() {
  if [[ -n ${GITHUB_OUTPUT:-} ]]; then printf '%s\n' "$@" >>"$GITHUB_OUTPUT"; fi
}

api "releases?per_page=100" >"$tmp/releases.json"
api "releases/latest" >"$tmp/latest.json"
if [[ -f $file ]]; then cp "$file" "$tmp/current.json"; else echo '{}' >"$tmp/current.json"; fi

jq --null-input \
  --slurpfile releases "$tmp/releases.json" \
  --slurpfile latest "$tmp/latest.json" \
  --slurpfile current "$tmp/current.json" \
  --from-file "$here/update.jq" >"$tmp/new.json"

if cmp --silent "$tmp/new.json" "$file"; then
  output changed=false
  exit 0
fi

# One "<channel>\t<summary line>" row per channel whose entry changed.
# shellcheck disable=SC2016 # $c, $old, ... are jq variables.
changes=$(jq --null-input --raw-output \
  --slurpfile old "$tmp/current.json" --slurpfile new "$tmp/new.json" '
    ["stable", "nightly"][] as $c
    | select($old[0][$c] != $new[0][$c])
    | ($old[0][$c].version // "none") as $from
    | $new[0][$c].version as $to
    | [$c, if $from == $to then "\($c) \($to) (assets re-uploaded)" else "\($c) \($from) -> \($to)" end]
    | @tsv')
channels=$(cut -f1 <<<"$changes" | paste -sd ' ' -)
summary=$(cut -f2 <<<"$changes")

cp "$tmp/new.json" "$file"
echo "$summary"
output changed=true "channels=$channels" "summary<<EOF" "$summary" EOF
