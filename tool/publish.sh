#!/bin/bash
# Adds installers to a version's GitHub release, and their checksums to its
# SHA256SUMS.txt, making the release if it isn't there yet:
#   tool/publish.sh v0.1.0 dist/Grimoire-0.1.0-macos.dmg
set -euo pipefail

tag=${1:?Usage: tool/publish.sh <tag> <file>...}
shift
[ $# -gt 0 ] || { echo "No files to publish." >&2; exit 1; }
repo=${GITHUB_REPOSITORY:-grimoire-codex/grimoire-desktop}

if ! gh release view "$tag" --repo "$repo" > /dev/null 2>&1; then
  gh release create "$tag" --repo "$repo" --verify-tag --prerelease \
    --title "Grimoire for desktop $tag (alpha)" --generate-notes \
    --notes "**Early alpha.** See [how to install](https://github.com/$repo#install)."
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sums="$work/SHA256SUMS.txt"
if gh release view "$tag" --repo "$repo" --json assets --jq '.assets[].name' |
  grep -x SHA256SUMS.txt > /dev/null; then
  gh release download "$tag" --repo "$repo" --pattern SHA256SUMS.txt --dir "$work"
fi
touch "$sums"

for file in "$@"; do
  name=$(basename "$file")
  # A file published again takes the place of its old line.
  awk -v name="$name" '$2 != name' "$sums" > "$work/kept"
  mv -f "$work/kept" "$sums"
  (cd "$(dirname "$file")" && shasum -a 256 "$name") >> "$sums"
done

gh release upload "$tag" "$@" "$sums" --repo "$repo" --clobber
