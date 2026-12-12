#pragma once
// Loaded by ssloader during process startup. Only sign up for the game's
// existing CreateDXGIFactory2 call here. Do not initialize DXGI, create a
// window, perform file writes, start a worker or wait under the loader lock.
namespace sketch::loader {
inline bool attachFactory(HMODULE self) noexcept {
    wchar_t game[MAX_PATH]{}, path[MAX_PATH]{}, system[MAX_PATH]{};
    auto exe = GetModuleHandleW(nullptr);
    auto n = GetModuleFileNameW(exe, game, MAX_PATH);
    if (!n || n >= MAX_PATH) return false;
    auto leaf = wcsrchr(game, L'\\');
    if (!leaf || _wcsicmp(leaf + 1, L"sinking_star.exe")) return false;
    const auto prefix = size_t(leaf + 1 - game);
    auto local = [&](HMODULE module, const wchar_t* relative) {
        if (!module) return false;
        auto count = GetModuleFileNameW(module, path, MAX_PATH);
        return count > prefix && count < MAX_PATH &&
               !_wcsnicmp(game, path, prefix) && !_wcsicmp(path + prefix, relative);
    };
    if (!local(self, L"ssmods\\StarSketch.dll") ||
        !local(GetModuleHandleW(L"winmm.dll"), L"winmm.dll")) return false;
    // Never compete with an ordinary install, even if Windows skipped it.
    wcscpy_s(leaf + 1, MAX_PATH - prefix, L"dxgi.dll");
    if (GetFileAttributesW(game) != INVALID_FILE_ATTRIBUTES || GetLastError() != ERROR_FILE_NOT_FOUND)
        return false;
    auto dxgi = GetModuleHandleW(L"dxgi.dll");
    auto len = GetSystemDirectoryW(system, MAX_PATH);
    if (!dxgi || !len || len >= MAX_PATH - 10) return false;
    wcscat_s(system, L"\\dxgi.dll");
    n = GetModuleFileNameW(dxgi, path, MAX_PATH);
    if (!n || n >= MAX_PATH || _wcsicmp(path, system)) return false;
    auto expected = GetProcAddress(dxgi, "CreateDXGIFactory2");
    if (!expected) return false;

    // Windows has resolved the main image's static imports before invoking
    // dependency initializers. Accept just one named, unmodified DXGI entry.
    auto base = reinterpret_cast<unsigned char*>(exe);
    auto dos = reinterpret_cast<const IMAGE_DOS_HEADER*>(base);
    if (dos->e_magic != IMAGE_DOS_SIGNATURE || dos->e_lfanew <= 0 || dos->e_lfanew > 1048576) return false;
    auto nt = reinterpret_cast<const IMAGE_NT_HEADERS64*>(base + dos->e_lfanew);
    if (nt->Signature != IMAGE_NT_SIGNATURE || nt->OptionalHeader.Magic != IMAGE_NT_OPTIONAL_HDR64_MAGIC)
        return false;
    auto dir = nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_IMPORT];
    size_t size = nt->OptionalHeader.SizeOfImage;
    if (!dir.VirtualAddress || dir.VirtualAddress >= size || dir.Size > size - dir.VirtualAddress) return false;
    auto imports = reinterpret_cast<const IMAGE_IMPORT_DESCRIPTOR*>(base + dir.VirtualAddress);
    void** slot = nullptr;
    for (size_t d = 0; d < dir.Size / sizeof(*imports) && imports[d].Name; ++d) {
        const auto& imp = imports[d];
        if (size_t(imp.Name) + sizeof("dxgi.dll") > size ||
            _strnicmp(reinterpret_cast<const char*>(base + imp.Name), "dxgi.dll", sizeof("dxgi.dll"))) continue;
        if (!imp.OriginalFirstThunk || !imp.FirstThunk || imp.FirstThunk % sizeof(void*)) return false;
        for (size_t i = 0; ; i += sizeof(IMAGE_THUNK_DATA64)) {
            if (imp.OriginalFirstThunk + i + sizeof(IMAGE_THUNK_DATA64) > size ||
                imp.FirstThunk + i + sizeof(void*) > size) return false;
            auto entry = reinterpret_cast<const IMAGE_THUNK_DATA64*>(base + imp.OriginalFirstThunk + i);
            auto rva = entry->u1.AddressOfData;
            if (!rva) break;
            if (IMAGE_SNAP_BY_ORDINAL64(rva) || rva >= size ||
                size - rva < sizeof(WORD) + sizeof("CreateDXGIFactory2")) continue;
            if (memcmp(base + rva + sizeof(WORD), "CreateDXGIFactory2", sizeof("CreateDXGIFactory2"))) continue;
            if (slot) return false;
            slot = reinterpret_cast<void**>(base + imp.FirstThunk + i);
        }
    }
    if (!slot || *slot != reinterpret_cast<void*>(expected)) return false;
    DWORD old = 0, ignored = 0;
    if (!VirtualProtect(slot, sizeof(void*), PAGE_READWRITE, &old)) return false;
    auto previous = InterlockedCompareExchangePointer(slot, reinterpret_cast<void*>(&ProxyCreateDXGIFactory2),
                                                      reinterpret_cast<void*>(expected));
    VirtualProtect(slot, sizeof(void*), old, &ignored);
    // A successful exchange must leave the DLL resident. ssloader retains
    // plugins until exit, as does the existing controller bridge on first use.
    return previous == reinterpret_cast<void*>(expected);
}
}
