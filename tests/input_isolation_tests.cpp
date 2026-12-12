#include "input_isolation.hpp"
#include <array>
#include <bitset>
#include <cassert>
#include <cstring>
#include <initializer_list>

namespace {
constexpr UINT keyboardBytes = offsetof(RAWINPUT, data) + sizeof(RAWKEYBOARD);

UINT WINAPI testRawInput(HRAWINPUT handle, UINT command, LPVOID data, PUINT size, UINT headerSize) {
    assert(headerSize == sizeof(RAWINPUTHEADER));
    if (!handle) return UINT(-1);
    const auto& input = *reinterpret_cast<const RAWINPUT*>(handle);
    const UINT bytes = command == RID_HEADER ? headerSize : input.header.dwSize;
    if (!data) {
        *size = bytes;
        return 0;
    }
    if (*size < bytes) return UINT(-1);
    std::memcpy(data, &input, bytes);
    return bytes;
}

RAWINPUT keyboardInput(USHORT key, bool releasing) {
    RAWINPUT input{};
    input.header.dwType = RIM_TYPEKEYBOARD;
    input.header.dwSize = keyboardBytes;
    input.data.keyboard.VKey = key;
    input.data.keyboard.Message = releasing ? WM_KEYUP : WM_KEYDOWN;
    input.data.keyboard.MakeCode = static_cast<USHORT>(MapVirtualKeyW(key, MAPVK_VK_TO_VSC));
    if (key >= VK_LEFT && key <= VK_DOWN) input.data.keyboard.Flags = RI_KEY_E0;
    if (releasing) input.data.keyboard.Flags |= RI_KEY_BREAK;
    return input;
}

struct GameKeyboard {
    sketch::GameWindowInput windowInput;
    std::bitset<256> byMessage;
    std::bitset<256> byRawInput;
    bool editing = false;
    unsigned windowStops = 0, rawStops = 0;

    void consumeRaw(HRAWINPUT handle, bool stopping = false) {
        UINT size = 0;
        constexpr UINT headerSize = sizeof(RAWINPUTHEADER);
        assert(sketch::readGameRawInput(windowInput, editing, testRawInput, handle, RID_INPUT,
                                        nullptr, &size, headerSize) == 0);
        assert(size == keyboardBytes);
        RAWINPUTHEADER header{};
        assert(sketch::readGameRawInput(windowInput, editing, testRawInput, handle, RID_HEADER,
                                        &header, &size, headerSize) == headerSize);
        assert(header.dwType == RIM_TYPEKEYBOARD && header.dwSize == keyboardBytes);
        RAWINPUT delivered{};
        assert(sketch::readGameRawInput(windowInput, editing, testRawInput, handle, RID_INPUT,
                                        &delivered, &size, headerSize) == keyboardBytes);
        if (stopping) {
            const auto& key = delivered.data.keyboard;
            assert(key.Message == WM_KEYUP && (key.Flags & RI_KEY_BREAK));
            assert(key.MakeCode == MapVirtualKeyW(key.VKey, MAPVK_VK_TO_VSC));
            assert(bool(key.Flags & RI_KEY_E0) == (key.VKey >= VK_LEFT && key.VKey <= VK_DOWN));
            assert(byRawInput.test(key.VKey));
            ++rawStops;
        }
        byRawInput.set(delivered.data.keyboard.VKey, !(delivered.data.keyboard.Flags & RI_KEY_BREAK));
    }

    void send(USHORT key, bool releasing, bool repeat = false) {
        auto input = keyboardInput(key, releasing);
        const auto handle = reinterpret_cast<HRAWINPUT>(&input);
        if (!windowInput.blocksRaw(editing, handle, testRawInput)) consumeRaw(handle);
        const UINT message = releasing ? WM_KEYUP : WM_KEYDOWN;
        LPARAM flags = 1 | (LPARAM(input.data.keyboard.MakeCode) << 16);
        if (input.data.keyboard.Flags & RI_KEY_E0) flags |= 1L << 24;
        if (repeat) flags |= 1L << 30;
        if (!windowInput.blocks(editing, message, key, flags)) byMessage.set(key, !releasing);
    }

    void open() {
        editing = true;
        windowInput.stopMovement([&](UINT message, WPARAM key, LPARAM flags) {
            if (message == WM_INPUT) {
                consumeRaw(reinterpret_cast<HRAWINPUT>(flags), true);
                return;
            }
            assert(message == WM_KEYUP && byMessage.test(key));
            assert((flags & 0xc000ffffu) == 0xc0000001u);
            assert(((flags >> 16) & 0xff) == MapVirtualKeyW(UINT(key), MAPVK_VK_TO_VSC));
            assert(bool(flags & (1L << 24)) == (key >= VK_LEFT && key <= VK_DOWN));
            ++windowStops;
            byMessage.reset(key);
        });
    }
};

void releaseAcrossEditing(std::initializer_list<USHORT> keys, bool closeBeforeRelease) {
    GameKeyboard game;
    std::bitset<256> held;
    for (auto key : keys) {
        game.send(key, false);
        held.set(key);
    }
    assert(game.byMessage == held && game.byRawInput == held);

    game.open();
    assert(game.byMessage.none() && game.byRawInput.none());
    assert(game.windowStops == keys.size() && game.rawStops == keys.size());
    for (auto key : keys) game.send(key, false, true);
    game.send('F', false);  // A new press while the sketchpad owns input.
    assert(game.byMessage.none() && game.byRawInput.none());
    if (closeBeforeRelease) {
        game.editing = false;
        for (auto key : keys) {
            assert(game.windowInput.waiting(key));
            game.send(key, false, true);
        }
        assert(game.byMessage.none() && game.byRawInput.none());
        game.open();
        assert(game.windowStops == keys.size() && game.rawStops == keys.size());
        game.editing = false;
    }
    for (auto key : keys) {
        game.send(key, true);
        assert(!game.windowInput.waiting(key));
        assert(game.byMessage.none() && game.byRawInput.none());
    }
    game.editing = false;
    for (auto key : keys) game.send(key, false);
    assert(game.byMessage.count() == keys.size() && game.byRawInput == game.byMessage);
    for (auto key : keys) game.send(key, true);
    assert(game.byMessage.none() && game.byRawInput.none());
}

void checkIndependentMovement() {
    GameKeyboard game;
    game.send('W', false);
    game.send('A', false);
    game.send(VK_SHIFT, false);
    game.open();
    assert(game.byMessage.count() == 1 && game.byMessage.test(VK_SHIFT));
    assert(game.byRawInput == game.byMessage);
    game.send('D', false);
    game.editing = false;
    game.send('D', false, true);
    game.send('A', true);
    game.send('A', false);
    game.send('W', false, true);
    assert(game.byMessage.count() == 2 && game.byMessage.test('A'));
    assert(game.byRawInput == game.byMessage);
    assert(game.windowInput.waiting('W') && game.windowInput.waiting('D'));
    game.windowInput.sampleMovement(0, false);
    assert(!game.windowInput.waiting('W') && !game.windowInput.waiting('D'));
    game.send('W', false);
    assert(game.byMessage.test('W') && game.byRawInput.test('W'));
}

// The game may ignore callbacks made outside its normal message pump.
// Discard the early stop and require a real key-up to reach each input path.
void checkPhysicalReleaseFallback(USHORT key, bool closeFirst, bool systemKey) {
    sketch::GameWindowInput input;
    const UINT down = systemKey ? WM_SYSKEYDOWN : WM_KEYDOWN;
    const UINT up = systemKey ? WM_SYSKEYUP : WM_KEYUP;
    const LPARAM flags = systemKey ? (1L << 29) : 0;
    assert(!input.blocks(false, down, key, flags));
    auto press = keyboardInput(key, false);
    input.recordRaw(&press, keyboardBytes);
    int earlyStops = 0;
    input.stopMovement([&](UINT event, WPARAM, LPARAM) {
        assert(event == up || event == WM_INPUT);
        ++earlyStops;
    });
    assert(earlyStops == 2);
    input.sampleMovement(sketch::movementBit(key), true);
    assert(input.blocks(true, down, key, flags | (1L << 30)));
    // A second make without the repeat flag must not transfer the outstanding up.
    assert(input.blocks(true, down, key, flags));
    if (closeFirst) assert(input.blocks(false, down, key, flags | (1L << 30)));
    auto release = keyboardInput(key, true);
    auto handle = reinterpret_cast<HRAWINPUT>(&release);
    assert(!input.blocksRaw(!closeFirst, handle, testRawInput));
    // Raw break and async polling can both precede the real window key-up.
    input.sampleMovement(0, !closeFirst);
    if (closeFirst) assert(input.blocks(false, down, key, flags | (1L << 30)));
    assert(!input.blocks(!closeFirst, up, key, flags));
    assert(!input.waiting(key));
    assert(!input.blocks(false, down, key, flags));
    assert(!input.blocks(false, up, key, flags));
    // A separate press originating inside the overlay stays private.
    assert(input.blocks(true, down, key, flags));
    assert(input.blocks(false, up, key, flags));
}

void checkCapturedKey() {
    sketch::GameWindowInput input;
    constexpr LPARAM repeat = 1L << 30;
    assert(input.blocks(true, WM_KEYDOWN, 'E', 0));
    assert(input.blocks(true, WM_KEYDOWN, 'E', repeat));
    assert(input.blocks(false, WM_KEYDOWN, 'E', repeat));
    assert(input.blocks(true, WM_KEYDOWN, 'E', repeat));  // Rapid reopen before release.
    assert(input.blocks(false, WM_KEYUP, 'E', 0));
    assert(!input.blocks(false, WM_KEYDOWN, 'E', 0));
    assert(input.blocks(true, WM_KEYDOWN, 'E', repeat));
    assert(!input.blocks(true, WM_KEYUP, 'E', 0));

    assert(!input.blocks(false, WM_SYSKEYDOWN, VK_MENU, 0));
    assert(!input.blocks(true, WM_SYSKEYUP, VK_MENU, 0));
    assert(input.blocks(true, WM_SYSKEYDOWN, VK_MENU, 0));
    assert(input.blocks(true, WM_SYSKEYUP, VK_MENU, 0));

    // The release can go to a different window. A fresh down after returning
    // re-arms the key even when this window did not receive the release.
    assert(input.blocks(true, WM_KEYDOWN, 'W', 0));
    assert(!input.blocks(false, WM_KEYDOWN, 'W', 0));
    assert(!input.blocks(false, WM_KEYUP, 'W', 0));

    assert(input.blocks(true, WM_KEYDOWN, 256, 0));
    assert(!input.blocks(false, WM_KEYUP, 256, 0));
}

void checkMouseButtons() {
    struct Button { UINT down, up, doubleClick; WPARAM param; };
    const Button buttons[] = {
        {WM_LBUTTONDOWN, WM_LBUTTONUP, WM_LBUTTONDBLCLK, 0},
        {WM_RBUTTONDOWN, WM_RBUTTONUP, WM_RBUTTONDBLCLK, 0},
        {WM_MBUTTONDOWN, WM_MBUTTONUP, WM_MBUTTONDBLCLK, 0},
        {WM_XBUTTONDOWN, WM_XBUTTONUP, WM_XBUTTONDBLCLK, MAKEWPARAM(0, XBUTTON1)},
        {WM_XBUTTONDOWN, WM_XBUTTONUP, WM_XBUTTONDBLCLK, MAKEWPARAM(0, XBUTTON2)},
    };
    for (auto button : buttons) {
        for (bool editingOnRelease : {false, true}) {
            sketch::GameWindowInput input;
            assert(!input.blocks(false, button.down, button.param, 0));
            assert(!input.blocks(editingOnRelease, button.up, button.param, 0));
            assert(input.blocks(true, button.down, button.param, 0));
            assert(input.blocks(editingOnRelease, button.up, button.param, 0));
            assert(input.blocks(true, button.doubleClick, button.param, 0));
            assert(input.blocks(editingOnRelease, button.up, button.param, 0));
        }
    }

    sketch::GameWindowInput input;
    assert(!input.blocks(false, WM_LBUTTONDOWN, 0, 0));
    assert(input.blocks(true, WM_RBUTTONDOWN, 0, 0));
    assert(!input.blocks(true, WM_LBUTTONUP, 0, 0));
    assert(input.blocks(false, WM_RBUTTONUP, 0, 0));

    for (UINT message : {WM_CHAR, WM_SYSCHAR, WM_MOUSEMOVE, WM_MOUSEWHEEL, WM_MOUSEHWHEEL}) {
        assert(input.blocks(true, message, 0, 0));
        assert(!input.blocks(false, message, 0, 0));
    }
}
}

void checkInputIsolation() {
    for (bool closeBeforeRelease : {false, true}) {
        for (USHORT key : std::array<USHORT, 8>{'W', 'A', 'S', 'D', VK_UP, VK_LEFT, VK_DOWN, VK_RIGHT}) {
            releaseAcrossEditing({key}, closeBeforeRelease);
            checkPhysicalReleaseFallback(key, closeBeforeRelease, false);
            checkPhysicalReleaseFallback(key, closeBeforeRelease, true);
        }
        for (auto vertical : {'W', 'S'}) {
            for (auto horizontal : {'A', 'D'}) releaseAcrossEditing(
                {static_cast<USHORT>(vertical), static_cast<USHORT>(horizontal)}, closeBeforeRelease);
        }
        for (auto vertical : {VK_UP, VK_DOWN}) {
            for (auto horizontal : {VK_LEFT, VK_RIGHT}) releaseAcrossEditing(
                {static_cast<USHORT>(vertical), static_cast<USHORT>(horizontal)}, closeBeforeRelease);
        }
    }

    checkCapturedKey();
    checkIndependentMovement();
    checkMouseButtons();
    auto press = keyboardInput('W', false);
    auto truncated = keyboardInput('W', true);
    --truncated.header.dwSize;
    RAWINPUT mouse{};
    mouse.header.dwType = RIM_TYPEMOUSE;
    mouse.header.dwSize = sizeof(mouse);
    mouse.data.mouse.usButtonFlags = RI_MOUSE_LEFT_BUTTON_UP;
    RAWINPUT hid{};
    hid.header.dwType = RIM_TYPEHID;
    hid.header.dwSize = sizeof(hid) + 32;
    for (auto* packet : {&press, &truncated, &mouse, &hid, static_cast<RAWINPUT*>(nullptr)}) {
        const auto handle = reinterpret_cast<HRAWINPUT>(packet);
        sketch::GameWindowInput windowInput;
        assert(windowInput.blocksRaw(true, handle, testRawInput));
        UINT size = sizeof(RAWINPUT);
        RAWINPUT delivered{};
        delivered.header.dwType = RIM_TYPEKEYBOARD;
        delivered.data.keyboard.VKey = 'D';
        assert(sketch::readGameRawInput(windowInput, true, testRawInput, handle, RID_INPUT,
                                        nullptr, &size, sizeof(RAWINPUTHEADER)) == 0);
        assert(size == 0);
        size = sizeof(RAWINPUT);
        assert(sketch::readGameRawInput(windowInput, true, testRawInput, handle, RID_INPUT,
                                        &delivered, &size, sizeof(RAWINPUTHEADER)) == UINT(-1));
        assert(size == 0 && delivered.data.keyboard.VKey == 'D');
    }
}
