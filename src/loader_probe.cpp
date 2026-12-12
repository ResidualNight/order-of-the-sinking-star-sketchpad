// Phase 1 only. No graphics, input, worker threads or log I/O under loader lock.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>

namespace {
HANDLE attached = nullptr;

bool isGame() {
    wchar_t path[MAX_PATH];
    const DWORD length = GetModuleFileNameW(nullptr, path, MAX_PATH);
    if (!length || length >= MAX_PATH) return false;
    const wchar_t* base = path;
    for (DWORD i = 0; i < length; ++i)
        if (path[i] == L'\\' || path[i] == L'/') base = path + i + 1;
    return lstrcmpiW(base, L"sinking_star.exe") == 0;
}

// Name is per session and PID. The observer also verifies process creation
// time, both module paths, the file digest and the ordinary DXGI diagnosis.
HANDLE signalAttach() {
    wchar_t name[64] = L"Local\\StarSketch.LoaderProbe.v1.";
    wchar_t digits[10];
    unsigned count = 0;
    DWORD pid = GetCurrentProcessId();
    do {
        digits[count++] = static_cast<wchar_t>(L'0' + pid % 10);
        pid /= 10;
    } while (pid);
    auto at = sizeof(L"Local\\StarSketch.LoaderProbe.v1.") / sizeof(wchar_t) - 1;
    while (count) name[at++] = digits[--count];
    HANDLE event = CreateEventW(nullptr, TRUE, TRUE, name);
    if (event && GetLastError() == ERROR_ALREADY_EXISTS) {
        CloseHandle(event);
        return nullptr;
    }
    return event;
}
}

BOOL WINAPI DllMain(HINSTANCE, DWORD reason, LPVOID) {
    if (reason == DLL_PROCESS_ATTACH) {
        if (!isGame()) return FALSE;
        attached = signalAttach();
        return attached != nullptr;
    }
    if (reason == DLL_PROCESS_DETACH && attached) CloseHandle(attached);
    return TRUE;
}
