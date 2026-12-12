#pragma once
#include <windows.h>
#include <array>
#include <atomic>
#include <bitset>
#include <cstddef>
#include <cstring>
#include <mutex>

namespace sketch {
inline constexpr std::array<unsigned, 8> movementKeys{'W','A','S','D',VK_UP,VK_LEFT,VK_DOWN,VK_RIGHT};

inline unsigned movementBit(unsigned key) {
    for (unsigned i = 0; i < movementKeys.size(); ++i)
        if (key == movementKeys[i]) return 1u << i;
    return 0;
}

using RawInputReader = decltype(&GetRawInputData);
constexpr UINT rawKeyboardBytes = offsetof(RAWINPUT, data) + sizeof(RAWKEYBOARD);

inline bool readRawKeyboard(HRAWINPUT handle, RawInputReader read, RAWINPUT& input) {
    UINT size = sizeof(input);
    const UINT bytes = read(handle, RID_INPUT, &input, &size, sizeof(RAWINPUTHEADER));
    return bytes >= rawKeyboardBytes && bytes <= sizeof(input) &&
           input.header.dwSize >= rawKeyboardBytes && input.header.dwSize <= bytes &&
           input.header.dwType == RIM_TYPEKEYBOARD;
}

// A local break packet exists only during the game's synchronous window callback.
// Never put its handle in the Windows message queue.
class RawKeyRelease {
    inline static thread_local RawKeyRelease* current = nullptr;
    RawKeyRelease* previous = current;
    RAWINPUT packet;

public:
    explicit RawKeyRelease(const RAWINPUT& press) : packet(press) {
        packet.data.keyboard.Flags |= RI_KEY_BREAK;
        packet.data.keyboard.Message = press.data.keyboard.Message == WM_SYSKEYDOWN ? WM_SYSKEYUP : WM_KEYUP;
        current = this;
    }
    ~RawKeyRelease() { current = previous; }
    RawKeyRelease(const RawKeyRelease&) = delete;
    RawKeyRelease& operator=(const RawKeyRelease&) = delete;
    HRAWINPUT handle() { return reinterpret_cast<HRAWINPUT>(this); }
    static RawKeyRelease* find(HRAWINPUT handle) {
        return current && current->handle() == handle ? current : nullptr;
    }
    UINT read(UINT command, LPVOID data, PUINT size, UINT headerSize) const {
        if (!size || headerSize != sizeof(RAWINPUTHEADER) || (command != RID_HEADER && command != RID_INPUT)) {
            SetLastError(ERROR_INVALID_PARAMETER);
            return UINT(-1);
        }
        const UINT bytes = command == RID_HEADER ? sizeof(RAWINPUTHEADER) : packet.header.dwSize;
        if (!data || *size < bytes) {
            *size = bytes;
            if (!data) return 0;
            SetLastError(ERROR_INSUFFICIENT_BUFFER);
            return UINT(-1);
        }
        std::memcpy(data, &packet, bytes);
        return bytes;
    }
};

class GameWindowInput {
    std::bitset<256> capturedPresses;
    struct MovementPress {
        UINT upMessage = 0;
        LPARAM upFlags = 0;
        bool stopSent = false;
    };
    std::array<MovementPress, movementKeys.size()> movement{};
    std::mutex rawMutex;
    std::array<RAWINPUT, movementKeys.size()> rawPresses{};
    std::atomic<unsigned> waitForRelease{0};

    MovementPress* movementPress(unsigned key) {
        for (size_t i = 0; i < movementKeys.size(); ++i)
            if (movementKeys[i] == key) return &movement[i];
        return nullptr;
    }

    bool blockPress(bool editing, unsigned key, bool repeat = false) {
        if (!repeat) capturedPresses.set(key, editing);
        return editing || capturedPresses.test(key);
    }

    bool blockRelease(unsigned key) {
        const bool captured = capturedPresses.test(key);
        capturedPresses.reset(key);
        return captured;
    }

public:
    // Run on the window thread. Only release presses already delivered to the game.
    template<class Deliver>
    void stopMovement(Deliver deliver) {
        std::array<RAWINPUT, movementKeys.size()> raw{};
        {
            std::lock_guard<std::mutex> lock(rawMutex);
            raw.swap(rawPresses);
        }
        for (size_t i = 0; i < movement.size(); ++i) {
            const MovementPress press = movement[i];
            const bool stopWindowKey = press.upMessage && !press.stopSent;
            if (!stopWindowKey && !raw[i].header.dwSize) continue;
            const unsigned key = movementKeys[i];
            waitForRelease.fetch_or(1u << i);
            if (stopWindowKey) {
                // The game still owns this press. Even if the early stop is
                // ignored, its physical key-up must pass through the window.
                movement[i].stopSent = true;
                deliver(press.upMessage, key, press.upFlags);
            }
            if (raw[i].header.dwSize) {
                RawKeyRelease release(raw[i]);
                deliver(WM_INPUT, raw[i].header.wParam, reinterpret_cast<LPARAM>(release.handle()));
            }
        }
    }

    // Include keys first pressed in the overlay. Sampling also recovers from an
    // up event delivered to a different window during a focus change.
    void sampleMovement(unsigned held, bool editing) {
        if (editing) waitForRelease.store(held);
        else if (waitForRelease.load()) waitForRelease.fetch_and(held);
    }

    bool waiting(unsigned key) const {
        const auto mask = waitForRelease.load();
        return mask && (mask & movementBit(key));
    }

    bool blocksRaw(bool editing, HRAWINPUT handle, RawInputReader read) {
        if (!editing && !waitForRelease.load()) return false;
        RAWINPUT input{};
        if (!readRawKeyboard(handle, read, input)) return editing;
        const auto& keyboard = input.data.keyboard;
        const bool up = (keyboard.Flags & RI_KEY_BREAK) != 0;
        const unsigned bit = movementBit(keyboard.VKey);
        if (!bit) return editing && !up;
        if (up) {
            waitForRelease.fetch_and(~bit);
            return false;
        }
        if (editing) waitForRelease.fetch_or(bit);
        return waiting(keyboard.VKey);
    }

    // Only a successful payload read means the game actually received the press.
    void recordRaw(const void* data, UINT bytes) {
        if (!data || bytes < rawKeyboardBytes || bytes > sizeof(RAWINPUT)) return;
        RAWINPUT input{};
        std::memcpy(&input, data, bytes);
        if (input.header.dwType != RIM_TYPEKEYBOARD || input.header.dwSize != bytes) return;
        for (size_t i = 0; i < movementKeys.size(); ++i) {
            if (movementKeys[i] != input.data.keyboard.VKey) continue;
            std::lock_guard<std::mutex> lock(rawMutex);
            rawPresses[i] = (input.data.keyboard.Flags & RI_KEY_BREAK) ? RAWINPUT{} : input;
            return;
        }
    }

    bool blocks(bool editing, UINT message, WPARAM wparam, LPARAM lparam) {
        // Keep a captured press together with its repeats and eventual release,
        // even if editing ends first. Other held keys still get their physical release.
        switch (message) {
        case WM_KEYDOWN: case WM_SYSKEYDOWN: {
            if (wparam >= capturedPresses.size()) break;
            const bool repeat = (lparam & (1L << 30)) != 0;
            const unsigned key = unsigned(wparam);
            auto* press = movementPress(key);
            if (press && press->stopSent && (editing || repeat)) return true;
            const bool blocked = blockPress(editing, key, repeat);
            if (press) {
                if (editing) waitForRelease.fetch_or(movementBit(key));
                else if (!repeat) waitForRelease.fetch_and(~movementBit(key));
                if (blocked || waiting(key)) return true;
                press->stopSent = false;
                press->upMessage = message == WM_SYSKEYDOWN ? WM_SYSKEYUP : WM_KEYUP;
                // Preserve scan code, extended-key and Alt context. Key-up count is always one.
                press->upFlags = (lparam & 0x21ff0000u) | 0xc0000001u;
            }
            return blocked;
        }
        case WM_KEYUP: case WM_SYSKEYUP:
            if (auto* press = movementPress(unsigned(wparam))) {
                *press = {};
                waitForRelease.fetch_and(~movementBit(unsigned(wparam)));
            }
            if (wparam < capturedPresses.size()) return blockRelease(unsigned(wparam));
            break;
        case WM_LBUTTONDOWN: case WM_LBUTTONDBLCLK: return blockPress(editing, VK_LBUTTON);
        case WM_LBUTTONUP: return blockRelease(VK_LBUTTON);
        case WM_RBUTTONDOWN: case WM_RBUTTONDBLCLK: return blockPress(editing, VK_RBUTTON);
        case WM_RBUTTONUP: return blockRelease(VK_RBUTTON);
        case WM_MBUTTONDOWN: case WM_MBUTTONDBLCLK: return blockPress(editing, VK_MBUTTON);
        case WM_MBUTTONUP: return blockRelease(VK_MBUTTON);
        case WM_XBUTTONDOWN: case WM_XBUTTONDBLCLK:
            if (HIWORD(wparam) == XBUTTON1) return blockPress(editing, VK_XBUTTON1);
            if (HIWORD(wparam) == XBUTTON2) return blockPress(editing, VK_XBUTTON2);
            break;
        case WM_XBUTTONUP:
            if (HIWORD(wparam) == XBUTTON1) return blockRelease(VK_XBUTTON1);
            if (HIWORD(wparam) == XBUTTON2) return blockRelease(VK_XBUTTON2);
            break;
        }
        return editing && ((message >= WM_KEYFIRST && message <= WM_KEYLAST) ||
                           (message >= WM_MOUSEFIRST && message <= WM_MOUSELAST));
    }
};

class ForegroundKeyboard {
    std::bitset<256> previous, waitForRelease;
    bool focused = true;
    bool refocused = false;

public:
    bool beginSample(bool foreground) {
        const bool lostFocus = focused && !foreground;
        refocused = foreground && !focused;
        focused = foreground;
        return lostFocus;
    }

    struct Sample { bool down, tapped; };
    Sample sample(unsigned key, SHORT state) {
        const bool held = (state & 0x8000) != 0;
        // Returning to the window must not turn an already-held key into a shortcut.
        if (refocused) waitForRelease.set(key, held);
        const bool waiting = waitForRelease.test(key);
        if (!held) waitForRelease.reset(key);
        const bool down = focused && held && !waiting;
        const bool tapped = focused && !refocused && !waiting && !held && !previous.test(key) && (state & 1);
        previous.set(key, down);
        return {down, tapped};
    }
};

inline UINT readGameRawInput(GameWindowInput& windowInput, bool editing, RawInputReader read, HRAWINPUT handle,
                             UINT command, LPVOID data, PUINT size, UINT headerSize) {
    if (auto* release = RawKeyRelease::find(handle)) return release->read(command, data, size, headerSize);
    // The game may query the size/header before asking for the keyboard data.
    if (windowInput.blocksRaw(editing, handle, read)) {
        if (size) *size = 0;
        // A failed payload read must not let the game reuse its previous input buffer.
        if (data) {
            SetLastError(ERROR_INVALID_HANDLE);
            return UINT(-1);
        }
        return 0;
    }
    const UINT bytes = read(handle, command, data, size, headerSize);
    if (command == RID_INPUT) windowInput.recordRaw(data, bytes);
    return bytes;
}
}
