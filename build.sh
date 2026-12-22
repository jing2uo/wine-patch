#!/usr/bin/env bash
# build.sh [<wine version> <source url> <sha256>]
#
# Builds the modules patches/ touches, for i386 and x86_64, from that Wine
# release plus the patches, in a container (podman). With no arguments: the
# Wine Flathub ships now (scripts/flathub-wine.sh). Output:
#
#   dist/wine-patch-<version>-<revision>/{i386,x86_64}-windows/
#   dist/wine-patch-<version>-<revision>.tar.xz
#   dist/SHA256SUMS
#
# Downloads and the build tree are in .build/.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"

if [ "${IN_CONTAINER:-}" != 1 ]; then
    if [ $# = 0 ]; then
        target=$(scripts/flathub-wine.sh | head -1)
        read -r version url sha256 <<<"$target"
        set -- "$version" "$url" "$sha256"
    fi
    [ $# = 3 ] || { sed -n '2,13s/^# \{0,1\}//p' "$0" >&2; exit 2; }
    image=localhost/wine-patch-build
    podman build -t "$image" -f Containerfile .
    mount=
    # A rootful podman: files written in the container stay ours.
    if [ "$(podman info --format '{{.Host.Security.Rootless}}')" = false ]; then
        mount=":idmap=uids=$(id -u)-0-1;gids=$(id -g)-0-1"
    fi
    exec podman run --rm --security-opt label=disable -v "$PWD:/work$mount" -w /work \
        -e IN_CONTAINER=1 "$image" ./build.sh "$@"
fi

version=$1 url=$2 sha256=$3
name=wine-patch-$version-$(cat revision)
top=$PWD src=$PWD/.build/wine-$version obj=$PWD/.build/obj-$version

# The patches say what to build: a patch in dlls/<module>/ rebuilds <module>.
# Only the PE side can be replaced in a Wine built elsewhere.
files=$(sed -n 's#^+++ b/\([^[:space:]]*\).*#\1#p' patches/*.patch | sort -u)
if bad=$(grep -vE '^dlls/[^/]+/[^/]+$' <<<"$files"); then
    echo "patches may only touch PE code, dlls/<module>/<file>: $bad" >&2
    exit 1
fi
modules=$(cut -d/ -f2 <<<"$files" | sort -u)

mkdir -p .build dist
tarball=.build/${url##*/}
[ -f "$tarball" ] || { curl -fL --retry 3 -o "$tarball.part" "$url" && mv "$tarball.part" "$tarball"; }
echo "$sha256  $tarball" | sha256sum -c -

rm -rf "$src" "$obj" "dist/$name"
tar -C .build -xf "$tarball"
for p in patches/*.patch; do
    echo "==> $p"
    patch -d "$src" -p1 --no-backup-if-mismatch <"$p"
done

mkdir -p "$obj" && cd "$obj"
# The host side is not built: configure does without its libraries.
"$src/configure" --enable-archs=i386,x86_64 --disable-tests \
    --without-x --without-freetype --without-alsa --without-pulse \
    --without-cups --without-gphoto --without-oss --without-udev \
    --without-v4l2 --without-sane --without-usb --without-gnutls \
    --without-krb5 --without-sdl --without-vulkan --without-gstreamer \
    --without-dbus --without-fontconfig --without-pcap --without-netapi >configure.log ||
    { tail -50 configure.log >&2; exit 1; }

targets=()
for m in $modules; do
    case $m in *.*) file=$m ;; *) file=$m.dll ;; esac
    for arch in i386 x86_64; do targets+=("dlls/$m/$arch-windows/$file"); done
done
make -j"$(nproc)" "${targets[@]}"

# stamp writes the Wine version into a DLL, which says it nowhere else: "For
# Wine 11.0" at 0x60, in what is left of the DOS stub between Wine's own mark
# (32 bytes at 0x40) and the PE header. Nothing reads it but who asks.
stamp() {
    python3 - "$1" "For Wine $version" <<'PY'
import struct, sys
with open(sys.argv[1], "r+b") as f:
    head = f.read(0x80)
    text = sys.argv[2].encode()
    assert head[0x40:0x51] == b"Wine builtin DLL\0", "no builtin mark"
    assert struct.unpack_from("<I", head, 0x3C)[0] >= 0x80, "no room for the stamp"
    assert len(text) < 0x20, "version too long"
    f.seek(0x60)
    f.write(text.ljust(0x20, b"\0"))
PY
}

out=$top/dist/$name
for t in "${targets[@]}"; do
    dir=${t%/*} arch=${t%-windows/*}
    arch=${arch##*/}
    case $arch in i386) strip=i686-w64-mingw32-strip ;; *) strip=$arch-w64-mingw32-strip ;; esac
    mkdir -p "$out/${dir##*/}"
    "$strip" --strip-all -o "$out/${dir##*/}/${t##*/}" "$t"
    stamp "$out/${dir##*/}/${t##*/}"
done

# tests/run.sh runs these.
tests=$top/.build/tests
rm -rf "$tests" && mkdir -p "$tests"
for c in "$top"/tests/*.c; do
    t=$(basename "$c" .c)
    for arch in i686 x86_64; do
        "$arch-w64-mingw32-windres" "${c%.c}.rc" -O coff -o "$tests/$t.o"
        "$arch-w64-mingw32-gcc" -O1 -Wall -o "$tests/$t-$arch.exe" "$c" "$tests/$t.o"
    done
    rm "$tests/$t.o"
done

cp "$src/COPYING.LIB" "$out/"
cp -r "$top/patches" "$out/"

cd "$top/dist"
tar --sort=name --owner=0 --group=0 --numeric-owner -cJf "$name.tar.xz" "$name"
sha256sum "$name.tar.xz" >SHA256SUMS
cat SHA256SUMS
