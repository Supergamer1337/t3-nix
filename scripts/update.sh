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

# For page previews T3 Code downloads a Chrome for Testing headless shell, pinned by version and
# per-platform sha256 in PreviewBrowser.ts. Record that pin so Nix can package the same build.
warnings=()
warn() {
  echo "warning: $*" >&2
  warnings+=("$*")
}

# Prints the previewBrowser entry for a release tag, or null when its pin can't be found.
preview_browser() {
  local tag=$1 status pin
  status=$(curl --silent --show-error --location --retry 3 --retry-all-errors \
    --output "$tmp/PreviewBrowser.ts" --write-out '%{http_code}' \
    "https://raw.githubusercontent.com/$repo/$tag/apps/server/src/preview/PreviewBrowser.ts")
  if [[ $status == 404 ]]; then
    warn "$tag has no apps/server/src/preview/PreviewBrowser.ts; its packages won't bundle a preview browser."
    echo null
    return
  elif [[ $status != 200 ]]; then
    echo "error: fetching PreviewBrowser.ts for $tag returned HTTP $status" >&2
    return 1
  fi

  # Lines: version, linux64 sha256, linux-arm64 sha256.
  mapfile -t pin < <(awk '
    /^export const VERSION = "/ { split($0, q, "\""); version = q[2] }
    /^ *"?(linux64|linux-arm64)"?: *\{/ { platform = $1; gsub(/[":{]/, "", platform) }
    platform != "" && /sha256: *"/ { split($0, q, "\""); sha[platform] = q[2]; platform = "" }
    END { print version; print sha["linux64"]; print sha["linux-arm64"] }
  ' "$tmp/PreviewBrowser.ts")
  if ! [[ ${pin[0]:-} =~ ^[0-9]+(\.[0-9]+){3}$ && ${pin[1]:-} =~ ^[0-9a-f]{64}$ && ${pin[2]:-} =~ ^[0-9a-f]{64}$ ]]; then
    warn "Could not read the preview browser pin from $tag's PreviewBrowser.ts; its packages won't bundle a preview browser."
    echo null
    return
  fi

  # shellcheck disable=SC2016 # $v, $p, ... are jq variables.
  jq --null-input --arg v "${pin[0]}" --arg x64 "${pin[1]}" --arg arm64 "${pin[2]}" '
    def zip($p): "https://storage.googleapis.com/chrome-for-testing-public/\($v)/\($p)/chrome-headless-shell-\($p).zip";
    {
      version: $v,
      "x86_64-linux": {url: zip("linux64"), sha256: $x64},
      "aarch64-linux": {url: zip("linux-arm64"), sha256: $arm64}
    }'
}

# A release keeps the entry already recorded for it; only new tags are fetched.
for channel in stable nightly; do
  tag=$(jq --raw-output --arg c "$channel" '.[$c].tag' "$tmp/new.json")
  if jq --exit-status --arg c "$channel" --arg tag "$tag" \
    '(.[$c] // {}) | .tag == $tag and has("previewBrowser")' "$tmp/current.json" >/dev/null; then
    jq --arg c "$channel" '.[$c].previewBrowser' "$tmp/current.json" >"$tmp/preview-browser.json"
  else
    preview_browser "$tag" >"$tmp/preview-browser.json"
  fi
  jq --arg c "$channel" --slurpfile browser "$tmp/preview-browser.json" \
    '.[$c].previewBrowser = $browser[0]' "$tmp/new.json" >"$tmp/merged.json"
  mv "$tmp/merged.json" "$tmp/new.json"
done

if [[ -n ${GITHUB_ACTIONS:-} ]]; then
  for warning in "${warnings[@]}"; do echo "::warning::$warning"; done
fi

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
    | [$c, if $from == $to then "\($c) \($to) (sources refreshed)" else "\($c) \($from) -> \($to)" end]
    | @tsv')
channels=$(cut -f1 <<<"$changes" | paste -sd ' ' -)
summary=$(cut -f2 <<<"$changes")

cp "$tmp/new.json" "$file"
echo "$summary"
output changed=true "channels=$channels" "summary<<EOF" "$summary" EOF
