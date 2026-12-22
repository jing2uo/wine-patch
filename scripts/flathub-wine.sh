#!/usr/bin/env bash
# The Wine releases Flathub's org.winehq.Wine is built from, one line each:
#   <version> <source url> <sha256>
# read from the manifests of its two newest stable branches (two runtimes
# are supported at a time), newest first. Branches on the same Wine give one
# line.
set -euo pipefail

repo=flathub/org.winehq.Wine
branches=$(git ls-remote --heads "https://github.com/$repo" 'branch/stable-*' |
    sed -n 's#.*refs/heads/\(branch/stable-[0-9.]*\)$#\1#p' | sort -rV | head -2)
[ -n "$branches" ] || { echo "no stable branch in $repo" >&2; exit 1; }

for b in $branches; do
    curl -fsSL --retry 3 "https://raw.githubusercontent.com/$repo/$b/org.winehq.Wine.yml" |
        awk -v branch="$b" '
            !found && $1 == "url:" && $2 ~ /^https:\/\/dl\.winehq\.org\/wine\/source\/.*\/wine-[^\/]*\.tar\.xz$/ { url = $2; next }
            url && !found && $1 == "sha256:" {
                v = url; sub(/.*\/wine-/, "", v); sub(/\.tar\.xz$/, "", v)
                print v, url, $2; found = 1
            }
            END { if (!found) { print branch ": no Wine source in the manifest" > "/dev/stderr"; exit 1 } }'
done | awk '!seen[$0]++'
