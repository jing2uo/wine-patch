#include <stdio.h>
#include <string.h>
#include <windows.h>

/* A resource entry found in this .exe, then handed to LoadResource() and
 * SizeofResource() with another module's handle. The expected results are
 * those of Windows 11. */

typedef LONG (WINAPI *access_fn)(HMODULE, const void *, void **, ULONG *);
int main(void)
{
    HMODULE other = LoadLibraryA("user32.dll");
    HRSRC r = FindResourceA(NULL, MAKEINTRESOURCEA(1), (LPCSTR)RT_RCDATA);
    access_fn access = (access_fn)GetProcAddress(GetModuleHandleA("ntdll.dll"), "LdrAccessResource");
    void *p = NULL; ULONG size = 0;
    LONG st; int bad = 0;
    if (!other || !r) { printf("setup failed\n"); return 2; }
#define CHECK(what, ok) do { int o = (ok); printf("%s: %s\n", o ? "ok  " : "FAIL", what); bad |= !o; } while (0)
    CHECK("own entry loads", LoadResource(NULL, r) && !memcmp(LockResource(LoadResource(NULL, r)), "wine-patch", 10));
    CHECK("own entry has its size", SizeofResource(NULL, r) == 10);
    CHECK("foreign entry does not load", !LoadResource(other, r));
    CHECK("foreign entry has no size", !SizeofResource(other, r));
    st = access(other, r, &p, &size);
    CHECK("LdrAccessResource gives STATUS_INVALID_IMAGE_FORMAT", st == (LONG)0xC000007B);
    return bad;
}
