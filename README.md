# wine-patch

Wine DLLs with fixes upstream Wine does not have yet, built for the Wine
version of Flathub's `org.winehq.Wine`. Only the DLLs a patch touches are
built; they go over an existing Wine of the same version, so there is no whole
Wine to build or to keep up to date.

## What is fixed

### Resource entries of another module

*DLLs: `ntdll.dll`, `kernelbase.dll`*

**Symptom:** a program crashes with an access violation (`0xC0000005`) while
loading an image, a skin or another resource, though it runs on Windows. The
address it reads is far outside any module.

**Cause:** the program finds a resource in one module and loads it with the
handle of another:

```c
HRSRC r = FindResource(NULL, name, type);   /* in the .exe */
HGLOBAL g = LoadResource(other_dll, r);     /* from a DLL */
```

Windows checks that the entry lies in the resource directory of the module
given, and fails the call; programs that do this handle the failure and go on.
Wine does not check. It adds the entry's offset to the wrong module's base and
returns the result as a valid pointer.

| Entry of module A, handle of module B | Windows 11 | Wine 11.0 |
|---|---|---|
| `LoadResource(B, entry)` | `NULL` | wild pointer |
| `SizeofResource(B, entry)` | `0` | the entry's size |
| `LdrAccessResource(B, entry, …)` | `STATUS_INVALID_IMAGE_FORMAT` | success, wild pointer |

**Fix:** the same check, in `LdrAccessResource()` and `SizeofResource()`.

## Using it

Take the archive for your Wine version from the
[releases](https://github.com/jing2uo/wine-patch/releases):
`wine-patch-<wine version>-<revision>.tar.xz`. The version has to match exactly
(`wine --version`), and the Wine has to be an unmodified upstream build: not
Staging, not Proton. `ntdll.dll` and the host side of Wine depend on each other's
internals.

**With [Cellar](https://github.com/jing2uo/cellar):** in the prefix's advanced
settings, add the archive on the "DLL patches" tab. Or:

```sh
cellar patches add wine-patch-11.0-1.tar.xz
cellar config <prefix> patched=ntdll,kernelbase
```

**With any other Wine:** make a patched copy of it, which is mostly links and
leaves the original alone:

```sh
scripts/overlay.sh /opt/wine-stable wine-patch-11.0-1 ~/wine-patched
~/wine-patched/bin/wine program.exe
```

It expects upstream's directory layout (`lib/wine/x86_64-unix`).

Each DLL carries the version it is for (`For Wine 11.0`, at offset `0x60`), so
that a tool can tell before Wine fails to start with it.

Copying the DLLs into a prefix's `system32` does nothing: Wine loads its own
`ntdll.dll` and `kernelbase.dll` from its installation, whatever the prefix
holds. Overwriting them in a flatpak installation is not a good idea either. The
files are hard links into flatpak's repository, so that damages it, and the next
update undoes the change.

## Releases

A [workflow](.github/workflows/build.yml) looks every day at which Wine the two
newest stable branches of `org.winehq.Wine` are built from. For a version without
a release it applies the patches to that source, builds, runs `tests/` under
Flathub's Wine and publishes `<wine version>-<revision>`. A patch that does not
apply to a new Wine, or does not work there, fails the run and nothing is
published.

## Building

```sh
./build.sh        # for the Wine Flathub ships now; needs podman
tests/run.sh      # needs flatpak and org.winehq.Wine
```

The result is in `dist/`. For another version, give its source:
`./build.sh <version> <tarball url> <sha256>`.

## Adding a patch

- Put it in `patches/`, numbered, against the Wine source tree (`-p1`), with
  a subject line and the reason above the diff. `build.sh` builds the modules it
  touches; it may only change PE code (`dlls/<module>/*`, not `unix/` parts).
- Add a test to `tests/` (`<name>.c` and `<name>.rc`) that fails without the
  patch.
- Raise the number in `revision`.
- Describe the symptom and the cause above.

A patch goes once the Wine on Flathub has the fix; the test then passes without
it, and the test run warns.

## License

LGPL-2.1-or-later, as Wine ([COPYING.LIB](COPYING.LIB)).
