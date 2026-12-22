#!/usr/bin/env bash
# tests/run.sh [<patched dir>]
#
# Runs the tests build.sh compiled under Flathub's org.winehq.Wine, as it is
# and with the patched DLLs over it (default: the one build in dist/). Fails
# unless every test passes with the DLLs. A test that passes without them
# too gets a warning: that patch may no longer be needed.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

if [ "${IN_WINE:-}" != 1 ]; then
    dirs=("${1:-}")
    [ -n "${dirs[0]}" ] || dirs=("$here"/dist/wine-patch-*/)
    [ ${#dirs[@]} = 1 ] || { echo "several builds in dist/: name one" >&2; exit 2; }
    exec flatpak run --env=IN_WINE=1 --filesystem="$here" --nosocket=x11 --nosocket=wayland \
        --command=bash org.winehq.Wine//"${WINE_BRANCH:-stable-26.08}" "$here/tests/run.sh" "$(realpath "${dirs[0]}")"
fi

patched=$1
version=$(/app/bin/wine --version)
case ${patched##*/} in
    wine-patch-"${version#wine-}"-*) ;;
    *) echo "$patched is not for $version" >&2; exit 1 ;;
esac
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export WINEPREFIX=$tmp/pfx WINEDEBUG=-all WINEDLLOVERRIDES='mscoree,mshtml='
unset DISPLAY WAYLAND_DISPLAY
"$here/scripts/overlay.sh" /app "$patched" "$tmp/patched"

failed=0
for wine in /app "$tmp/patched"; do
    "$wine/bin/wine" wineboot -u >/dev/null 2>&1
    for exe in "$here"/.build/tests/*.exe; do
        name=$(basename "$exe" .exe)
        ok=1
        out=$(timeout 60 "$wine/bin/wine" "$exe" 2>&1) || ok=0
        if [ "$wine" = /app ]; then
            echo "== $name, $version as it is"
            [ $ok = 0 ] || echo "::warning::$name passes without the patches"
        else
            echo "== $name, patched"
            [ $ok = 1 ] || failed=1
        fi
        echo "$out"
    done
    "$wine/bin/wineserver" -k || true
    "$wine/bin/wineserver" -w
done
exit $failed
