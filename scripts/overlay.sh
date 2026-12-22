#!/usr/bin/env bash
# overlay.sh <wine dir> <patched dir> <out dir>
#
# Makes <out dir> a Wine that is <wine dir> with the DLLs of <patched dir>:
# run <out dir>/bin/wine. <wine dir> (the directory holding bin/wine) is not
# changed, and has to stay where it is: nearly everything in <out dir> is a
# link into it.
set -euo pipefail

[ $# = 3 ] || { sed -n '2,8s/^# \{0,1\}//p' "$0" >&2; exit 2; }
wine=$(realpath "$1") patched=$(realpath "$2") out=$3
unix=lib/wine/x86_64-unix
[ -f "$wine/$unix/ntdll.so" ] || { echo "$wine: no $unix/ntdll.so" >&2; exit 1; }
[ ! -e "$out" ] || { echo "$out exists" >&2; exit 1; }

mkdir -p "$out/bin" "$out/lib/wine"
ln -s "$wine/share" "$out/share"
for f in "$wine"/bin/*; do
    # wineboot, regedit, ... are links to wine, which goes by its own name.
    if [ "$(readlink "$f")" = wine ]; then ln -s wine "$out/bin/${f##*/}"; else ln -s "$f" "$out/bin/"; fi
done
for f in "$wine"/lib/*; do
    [ "${f##*/}" = wine ] || ln -s "$f" "$out/lib/"
done
for d in "$wine"/lib/wine/*/; do
    d=${d%/}
    mkdir "$out/lib/wine/${d##*/}"
    ln -s "$d"/* "$out/lib/wine/${d##*/}/"
done
# Wine finds its DLLs from where its loader and ntdll.so really are, links
# resolved: these are copies.
for f in bin/wine "$unix/ntdll.so" "$unix/wine" "$unix/wine-preloader"; do
    [ -e "$wine/$f" ] || continue
    cp --remove-destination "$(realpath "$wine/$f")" "$out/$f"
done
for arch in i386-windows x86_64-windows; do
    ln -sf "$patched/$arch"/* "$out/lib/wine/$arch/"
done
