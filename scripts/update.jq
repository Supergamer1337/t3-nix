# Builds sources.json from GitHub release metadata; run by update.sh.
#
# Inputs, each read with --slurpfile and so wrapped in a one-element array:
#   $releases  GET /repos/{repo}/releases?per_page=100
#   $latest    GET /repos/{repo}/releases/latest
#   $current   the sources.json being replaced ({} on first run)
#
# GitHub records a sha256 digest for every release asset, so nothing has to be downloaded here.

# The release asset each Nix system needs, per component. $v is the tag without its leading "v".
def wanted($v): {
  cli: {
    "x86_64-linux": "t3-\($v)-linux-x64.tar.gz",
    "aarch64-linux": "t3-\($v)-linux-arm64.tar.gz",
    "aarch64-darwin": "t3-\($v)-darwin-arm64.tar.gz"
  },
  desktop: {
    "x86_64-linux": "T3-Code-\($v)-amd64.deb",
    "aarch64-linux": "T3-Code-\($v)-arm64.deb",
    "aarch64-darwin": "T3-Code-\($v)-arm64.zip"
  }
};

# A release's channel entry, or null while any wanted asset is missing or still uploading.
def entry:
  (.tag_name | ltrimstr("v")) as $v
  | (.assets
      | map(select(.state == "uploaded" and ((.digest // "") | startswith("sha256:"))))
      | INDEX(.name)) as $assets
  | (wanted($v)
      | map_values(map_values(
          $assets[.]
          | if . == null then null
            else {url: .browser_download_url, sha256: (.digest | ltrimstr("sha256:"))}
            end))) as $files
  | if any($files[][]; . == null) then null
    else {version: $v, tag: .tag_name, published: .published_at} + $files
    end;

def stable_tag: test("^v[0-9]+\\.[0-9]+\\.[0-9]+$");
def nightly_tag: test("^v[0-9]+\\.[0-9]+\\.[0-9]+-nightly\\.[0-9]+\\.[0-9]+$");

# The newest of the given releases whose assets are all uploaded, or null.
def newest(releases): first(releases | entry | select(. != null)) // null;

($releases[0] | map(select(.draft | not)) | sort_by(.created_at) | reverse) as $published
| ($current[0] // {}) as $cur
| {
    # /releases/latest is GitHub's own notion of the current stable release; the list is the
    # fallback while its assets are still uploading. Until something complete turns up, keep
    # what we already have.
    stable: (newest(($latest[0], $published[])
                    | select((.prerelease | not) and (.tag_name | stable_tag)))
             // $cur.stable),
    nightly: (newest($published[] | select(.tag_name | nightly_tag)) // $cur.nightly)
  }
| if .stable == null or .nightly == null then
    error("no complete stable and nightly release found upstream")
  else . end
