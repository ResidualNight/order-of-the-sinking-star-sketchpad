// A cooperative Windows test process, not a replacement for the community loader.
// It loads only the explicitly named test DLL. No game binary or game data needed.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#ifdef COMMUNITY_LOADER
#include <mmsystem.h>
#endif
#include <cstdio>
#include <string>

int wmain(int argc, wchar_t** argv) {
    wchar_t folder[MAX_PATH]{};
    const UINT n = GetSystemDirectoryW(folder, MAX_PATH);
    if (!n || n >= MAX_PATH || argc != 2) return 2;
    const std::wstring system = folder;
    const bool normal = wcscmp(argv[1], L"normal") == 0;
    const std::wstring dxgi = normal ? L".\\dxgi.dll" : system + L"\\dxgi.dll";
    if (!LoadLibraryW(dxgi.c_str())) return 3;
#ifdef COMMUNITY_LOADER
    // Only the external loader can discover and load the probe in this build.
    if (!normal && wcscmp(argv[1], L"community") != 0) return 7;
    // Build 26825502 imports timeBeginPeriod. Balance the short request in this process.
    if (timeBeginPeriod(1) != TIMERR_NOERROR) return 8;
    if (timeEndPeriod(1) != TIMERR_NOERROR) return 9;
#else
    HMODULE probe = nullptr;
    if (wcscmp(argv[1], L"probe") == 0) {
        wchar_t path[MAX_PATH]{};
        const DWORD len = GetModuleFileNameW(nullptr, path, MAX_PATH);
        if (!len || len >= MAX_PATH) return 4;
        std::wstring dll(path);
        dll.resize(dll.find_last_of(L'\\') + 1);
        dll += L"ssmods\\StarSketch.LoaderProbe.dll";
        probe = LoadLibraryW(dll.c_str());
        if (!probe) return 5;
    } else if (!normal && wcscmp(argv[1], L"plain") != 0) {
        return 6;
    }
#endif
    puts("ready");
    fflush(stdout);
    getchar();
#ifndef COMMUNITY_LOADER
    if (probe) FreeLibrary(probe);
#endif
    return 0;
}
