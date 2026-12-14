def wanted($v): {
  cli: {
    "x86_64-linux": "t3-\($v)-linux-x64.tar.gz",
    "aarch64-linux": "t3-\($v)-linux-arm64.tar.gz"
  },
  desktop: {
    "x86_64-linux": "T3-Code-\($v)-amd64.deb",
    "aarch64-linux": "T3-Code-\($v)-arm64.deb"
  }
};

# Upstream publishes a release before its assets finish uploading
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

def newest(releases): first(releases | entry | select(. != null)) // null;

($releases[0] | map(select(.draft | not)) | sort_by(.created_at) | reverse) as $published
| ($current[0] // {}) as $cur
| {
    stable: (newest(($latest[0], $published[])
                    | select((.prerelease | not) and (.tag_name | stable_tag)))
             // $cur.stable),
    nightly: (newest($published[] | select(.tag_name | nightly_tag)) // $cur.nightly)
  }
| if .stable == null or .nightly == null then
    error("no complete stable and nightly release found upstream")
  else . end
