#!/usr/bin/env bash
# Makes T3 Code fetch its model manifest even when the "Provider update checks" setting is off.
#
# Upstream gates both on enableProviderUpdateChecks (apps/server/src/provider/ModelManifest.ts):
#   if (settings !== null && !settings.enableProviderUpdateChecks) return manifest;
# Blanking the property access leaves `!settings`, which is never true there. All other uses of the
# setting stay as they are. The replacement has the same length because the code is embedded in a
# Node executable or an asar archive, which both address their contents by offset.
set -euo pipefail

file=$1
export LC_ALL=C

property=.enableProviderUpdateChecks
blank=${property//?/ }
id='[A-Za-z0-9_$]+'
before="if\\($id!==null&&!$id"
# The manifest URL right after the check tells it apart from other uses of the setting
after="\\)return $id;$id=$id;let $id=yield\\*$id\\.get\\(\`https://[^\`]*/model-manifest\\.json\`"

count=$({ grep -aoE "$before\\$property$after" "$file" || true; } | wc -l)
if [[ $count != 1 ]]; then
  echo "error: expected one model manifest update check in $file, found $count" >&2
  echo "Upstream changed ModelManifest.ts: update or drop scripts/patch-model-manifest.sh" >&2
  exit 1
fi

size=$(stat -c %s "$file")
sed -i -E "s#($before)\\$property($after)#\\1$blank\\2#" "$file"
if [[ $(stat -c %s "$file") != "$size" ]] || grep -qaE "$before\\$property$after" "$file"; then
  echo "error: failed to patch the model manifest update check in $file" >&2
  exit 1
fi
