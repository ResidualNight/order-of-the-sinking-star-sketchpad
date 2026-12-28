[简体中文](README.md) | **English**

# StarSketch · In-game Sketchpad for Order of the Sinking Star

![StarSketch in-game sketchpad](docs/images/starsketch-cover.png)

An in-game sketchpad for **[Order of the Sinking Star](https://store.steampowered.com/app/499170/Order_of_the_Sinking_Star/)** on Windows x64 / DirectX 12.

Draw freehand lines and arrows, place stars and numbered markers, and overlay a translucent checkerboard on the game screen. The grid uses game data and the camera's perspective. You can also select a camera manually. StarSketch is an independent project.

**[Version 0.4.0](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases/tag/v0.4.0)** adds local co-op, a laser pointer and pen support, and improves automatic grid detection. Thanks to [@biserhub](https://github.com/biserhub) for [native Windows pen input](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/pull/2) and [local co-op](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/pull/3).

Version 0.4.0 recognizes Steam build 27506648. On unknown builds, StarSketch keeps the gray [SS-GRID-001] notice and looks up the grid and level name by field name and type. If the scene camera entry point changes, it can try a fallback camera after validating the level. Check alignment in the normal gameplay view.

This page provides English instructions; the current in-game interface and installer use Chinese. Chinese button labels are included below to help you navigate them.

## Download and installation

**The graphical installer is recommended.** Both ZIPs contain the ordinary version. The graphical installer also includes the optional compatibility plugin and DLL Mod Loader. No development tools are required. Download one of the player packages below from **Assets** on the [0.4.0 release page](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases/tag/v0.4.0). GitHub's automatically generated **Source code** archives are not player packages.

| Method | Download | What it does |
| --- | --- | --- |
| Graphical installation / update / removal (recommended) | [StarSketch-0.4.0-installer.zip](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases/download/v0.4.0/StarSketch-0.4.0-installer.zip) | Select the game folder, install, check for updates, or uninstall |
| Manual file copy | [StarSketch-0.4.0-r67271-test.zip](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases/download/v0.4.0/StarSketch-0.4.0-r67271-test.zip) | Copy the DLL and assets yourself |

The manual ZIP retains its historical `r67271-test` filename suffix; it contains the same 0.4.0 release DLL and also supports the newer game builds.

### Option 1: Graphical installer / uninstaller

1. Save your progress and exit the game. **Extract the entire `StarSketch-0.4.0-installer.zip` into its own folder.** Do not run the EXE from inside the ZIP or extract only the EXE.
2. Run `StarSketch-安装卸载.exe`, or the `StarSketch-安装卸载.cmd` file in the same folder.
3. Browse to or paste the game installation folder that directly contains `sinking_star.exe`. In Steam, right-click the game in your Library, then choose **Manage → Browse local files**.
4. Click **检查目录** (Check folder), confirm that the folder is correct, then click **安装 / 更新** (Install / Update). Wait for the success message.
5. Launch the game normally through Steam. Press **E** to open the sketchpad, or use your saved binding if you have changed it.

Opening the sketchpad while holding WASD or an arrow key stops movement. After closing it, release the key and press it again to move.

If the prompt is missing, leave the game at the main menu and click **定位运行中的游戏** (Locate running game) in the installer. If you see `SS-LOAD-003`, click **复制诊断信息** (Copy diagnostics) to share the report with the author, even if there is no log file.

If the ordinary version still fails after restarting the game, use **普通版无法使用？** in installers that offer this button. For `SS-LOAD-003`, the same button reads **切换到兼容版…**. Close the game and review all three confirmations. If you see **已内置 Mod Loader**, the installer verifies and installs the loader automatically. Otherwise, select the original [DLL Mod Loader v1.0.1 ZIP](https://www.nexusmods.com/orderofthesinkingstar/mods/3?tab=files) when requested. The installer reuses a matching loader if present, removes the ordinary `dxgi.dll` and installs the compatible plugin. Choose **检查目录** and **恢复普通版** to switch back.

The installer automatically checks this project's GitHub releases when opened. You can also click **检查插件更新** (Check for plugin updates). When a newer version is found, it asks whether to update. Choosing Yes downloads, verifies, and installs the update; choosing No leaves the installation unchanged. Test releases are included. The online updater does not install the same version or downgrade.

If online updating fails, use the link at the bottom of the installer to open the GitHub releases page, download the latest complete installer ZIP, and follow the steps above. Network failures do not prevent installing or uninstalling with an already downloaded package.

The game folder keeps a management entry at `StarSketch-Manager/StarSketch-安装卸载.cmd`. It can check for updates or uninstall even after the original downloaded bundle has been deleted. The original 0.1.2 manager must first be updated using a newer complete installer before it can update online. The tool uses installation records and file hashes to manage its own files, preserving the game, saves, and unrelated files. It refuses to replace files while the game is running. Known manual installations of 0.1.1 and 0.1.2 can also be updated or removed. See the [installer guide (Chinese)](docs/安装工具说明.md).

**Existing 0.1.2 users:** Select your existing game folder in the newer complete installer and click **检查目录** (Check folder). Both manual and installer-based installations can be upgraded directly with **安装 / 更新** (Install / Update), without uninstalling first. You can also choose **卸载草稿纸** (Uninstall sketchpad). The original 0.1.2 manager has no online-update feature and needs this full installer update once. The game and saves are preserved; unknown or modified files are not forcibly overwritten or deleted.

### Option 2: Manual file copy

1. Save your progress, exit the game, and extract `StarSketch-0.4.0-r67271-test.zip`.
2. Copy **`dxgi.dll` and the entire `StarSketch-assets/` folder** into the folder containing `sinking_star.exe`. Do not put them inside an extra nested extraction folder.
3. Keep the included instructions and `licenses/` folder. Launch the game through Steam and press **E** to open the sketchpad.

The files should be arranged like this:

```text
Game installation folder/
├─ sinking_star.exe
├─ dxgi.dll
└─ StarSketch-assets/
   └─ NotoSerifSC.ttf
```

In compatibility mode, use the installer to update or restore ordinary mode. Do not manually add `dxgi.dll`.

For manual updates to ordinary mode, exit the game before replacing StarSketch's DLL and assets. To uninstall manually, exit the game and remove StarSketch's `dxgi.dll` and the original font inside `StarSketch-assets/`. Preserve any files you added yourself; other instructions, licenses, and game files do not need to be deleted. This method does not require running an installation script.

Always exit the game before installing, updating, or uninstalling with either method. If another mod already provides a `dxgi.dll` in the game folder, resolve compatibility before copying files over it. The graphical tool stops when it encounters an unknown DXGI proxy, modified installed files, or linked paths. It does not close the game for you.

## Controls

**Native Windows pen input.** While drawing, hover a Windows pen to position the cursor and touch the tablet to draw. Invert the pen or hold the barrel button during contact for right-click (erase by default). Drivers that only send mouse events still use the mouse path.

Under **键位与设置 → 数位笔压感与平滑**, enable pressure-sensitive width and smoothing independently. Both default to off. The settings and smoothing strength persist. Only freehand pen strokes use these options. Missing pressure falls back to fixed width. Faster movements receive less smoothing.

Usable candidate grids are adopted automatically. Use **网格精调** (Grid fine tuning) to choose stretch, centered letterboxing or centered cropping; changes apply immediately. Scene cameras also let you select the actual game-image aspect, while the original method uses the internal aspect it reads. For a centered 2560×1440 image inside a 2560×1600 window, select 16:9 and **居中黑边** (Centered letterboxing). Black bars are not detected automatically. Changing aspect or fit rebuilds the grid and resets lower-level fine tuning, so select the mapping before adjusting spacing. Mapping and geometry remain session-only.

### Local co-op

One player controls the game with an XInput controller while another annotates the same screen with a mouse or pen. Solo is the default. Press **F8** or choose **双人协作** on the mouse panel. The mode is saved. In co-op the game receives the controller directly, including LT + RT. Use a standard controller layout since keyboard and mouse mappings can still activate drawing shortcuts.

- When switching from solo drawing, release held buttons and triggers and center the sticks before using those controls in the game. If you switch directly from gameplay, you can keep moving with the stick.
- **E** (or your toggle binding) shows or hides the toolbar. You can still draw while it is hidden. Hover at the bottom center after auto-hide. Choose **更多** for the full panel.
- **L** toggles the laser. Trails fade within two seconds of release and do not affect undo history. **B** selects the pen.
- **Esc** dismisses panels or cancels a stroke first, then pauses drawing. Resume with your toggle binding. **F8** or **单人** returns to solo.
- Existing bindings take precedence over F8 and L. Use the buttons if needed. Marks are screen-fixed by default.

### Map anchors (optional)

While drawing, press **F7** or use the screen/map button on the panel or co-op bar. Existing shortcuts take priority. Each session starts in screen mode. Switching affects only new marks. The laser always stays in screen space.

- Strokes, stars, arrows and numbers follow the current scene camera plane when you pan or zoom. Line widths and icon sizes stay in screen units.
- If paused, adopt a scene camera in the picker after checking its height and orientation, or switch back to screen mode. Manual origin, spacing or perspective edits require a fresh camera selection.
- An invalid camera, a different level or focus loss hides map marks and protects them from the eraser. Uncleared marks reappear when the original level and a valid camera return. Auto-clear on level change still applies. The overworld map view is unsupported.

#### Multi-level terrain snapping

1. Switch to map anchors and enable **多层地形吸附** on the mouse panel, in co-op **更多**, or on the controller grid page. It starts off each session. **G** still toggles the grid and snapping.
2. Cyan outlines show nearby floors. The gold outline and Z label identify the target. The closest cell centre in grid units wins, with ties going to the higher floor. Choose a fixed height under **高度** to resolve overlaps.
3. Stars and numbers snap to floors. Swept numbering skips holes. Arrow endpoints may sit on different levels. Freehand strokes stay on the plane where they started. Changing levels releases the height lock.

When enabled, the overlay reads the local package index and the current level's static geometry. Missing data falls back to the regular camera plane. Moving platforms, loose blocks and dynamic mechanisms may be absent. Disable terrain snapping to use a single plane again.

### Controller controls (solo)

Press **LT + RT together** to open the sketchpad, then release both triggers. Automatic UI mode follows the opening device and keeps that layout for the session; settings can force either layout. Trigger entry can be disabled. When enabled, individual game triggers incur about 180ms of chord detection delay.

| Control | Action inside the sketchpad |
| --- | --- |
| Left / right stick | Move cursor / fine movement |
| D-pad | Step through grid cells, or small steps without a grid |
| RT / LT | Draw or place / erase whole marks |
| LB / RB | Previous / next tool; menu pages |
| Hold X + left stick | Choose a wheel icon; release X to execute; center or B cancels |
| Y | Undo |
| A | Quick panel / confirm; redo is available in the panel |
| Menu / B | Settings / cancel or back; idle B exits |
| View (overlapping rectangles) | Number tool only: restart at 1 without deleting marks; undoable |

The wheel contains **brush, arrow, star, number, clear, monochrome tint, and refresh grid**, with the selected name below. Hold for about 0.22s; tapping does nothing. Wheel clear is undoable. Settings offer wheel size (50%–150%, default 80%) and transparency (0%–75%).

Controller settings provide 11 remappable actions with matching Xbox glyphs. Assigning an occupied control swaps its actions. Redo can be bound separately; entry, sticks and D-pad remain fixed. Controller erasure removes entire intersected marks and groups each held gesture into one undo, while mouse erasure retains its partial-stroke behavior. The number-restart hint sits below the bottom toolbar.

Known game builds use a fast cache check. For unknown builds, the controller bridge checks where the initializer writes and where gameplay actually calls XInput. It attaches only if both instructions resolve to the same cache and the imports and memory sections pass validation. The game's existing input path remains available if validation fails. Native and Steam-provided XInput are supported; custom profiles emitting both keyboard/mouse and controller events are not guaranteed to deduplicate. Drawings, history and grids are session-only; bindings and appearance preferences persist.

### Keyboard and mouse

The table lists the default solo controls. While drawing, press **P** to select stars or **N** to select numbered markers.

| Key | Action |
| --- | --- |
| E | Enter / leave drawing mode |
| B | Freehand pen; drag with the left mouse button |
| A | Arrow; drag with the left mouse button to set its endpoints |
| P | Unnumbered star; left-click to place |
| N | Numbered marker with bold white serif digits and a black outline; drag to place consecutive numbers when snapping is confirmed |
| N+C | Restart subsequent numbering at 1 while preserving existing marks; undoable |
| Hold right mouse button | Partially erase strokes; erase arrows, stars, and numbered markers as whole marks |
| G | Show the grid and snap arrows, stars, and numbered markers to cell centers |
| T | Toggle the full-screen translucent checkerboard |
| Shift+G | Temporary camera picker: preview candidates, adjust flips/height, then apply for this localization |
| C | Clear marks while keeping the grid and checkerboard; undoable |
| Ctrl+Z / Ctrl+Y | Undo / redo |
| Esc | Cancel the current stroke or camera selection, or return to the game |

The main panel contains the tools, shared color swatches, grid detection, and temporary camera selection. Sizes, widths, opacity, and custom colors are under **键位与设置** (Key bindings & settings). The **网格精调** (Fine-tune grid) section appears on the main panel only while **网格与吸附** (Grid & snapping) is enabled. Key bindings & settings lets you rebind entering/leaving drawing mode, tools, camera selection, clear, undo, redo, and hold-to-erase. Single keys, Ctrl/Alt/Shift combinations, F1–F12, and two ordinary-key chords are supported. A single-key binding is confirmed when the key is released. Esc remains reserved for cancellation and closing; conflicting bindings do not overwrite existing ones. Erase can use a keyboard key or the right/middle mouse button.

The pen, arrows, and stars share three base colors—red, white, and blue—and two custom swatches. Edit the custom swatches in Key bindings & settings using RGB, HEX, or the color picker. Numbers increase from 1; deleting a number does not renumber the others. Clearing resets the sequence, and undo/redo restores it. With grid snapping enabled and confirmed, hold the left mouse button and drag to place numbers continuously. Fast movement fills crossed cells, and each drag is one undo step. Hold N+C together to restart subsequent numbering at 1 without changing existing marks; either press order works. The action supports rebinding, undo, and redo. To prevent accidental clearing, the default single-key N and C actions run on release. Color changes affect only later marks. Key bindings, colors, sizes, widths, opacity, and other preferences survive game restarts.

Key bindings & settings also provides **切换关卡自动清除标注** (Automatically clear marks when changing levels). It is off by default, and your choice is saved. When enabled, a reliably confirmed level transition clears marks and restarts numbering at 1; this is undoable. Loading, failed reads, an unchanged level identity with the same dimensions, toggling the sketchpad, and resizing do not trigger a clear.

Screen marks stay visible after leaving drawing mode. Drawings are not saved after the game exits. The Chinese input method is disabled only for the game window; system keyboard layouts and other applications are unchanged.

## Grid detection and supported scope

Version 0.4.0 shows a gray [SS-GRID-001] compatibility warning and continues localization and level monitoring on unverified or newer builds; runtime layouts and camera checks must still pass. It reads the logical grid and available character height, using either a scene pose or a fresh camera frame from the original method to build a perspective grid. The scene source does not require stack samples; usable candidates delivered by automatic localization are adopted immediately. Opening the sketchpad with E refreshes localization, even with the grid and checkerboard hidden; an automatically or manually adopted session grid is retained. A render/output size change schedules localization after the size has been stable for 250 ms. Repeated resizing cancels the previous pending request and uses the latest size. While localization is pending or fails, snapping and checkerboard rendering from the old automatic grid are suspended. The grid otherwise stays frozen during ordinary drawing.

Shift+G opens the temporary camera picker. Preview candidates, adjust flips or height, and click **本次采用** (Apply for this session) to use the displayed grid immediately. Closing and reopening drawing mode keeps it; canceling a later selection restores it. Explicit relocalization, a confirmed level change, or a render/output resize clears the old grid. Unconfirmed level data pauses snapping until the same level is confirmed again. Three-point and four-point calibration have been removed; cross-level camera learning is not implemented. See the [camera-picker guide (Chinese)](docs/临时相机选择说明.md).

The original data-driven grid was verified in the `torc_blocked` level on r67271 / Steam Build 26006400 at 3840×2160. Refreshing on opening and after stable resizing was verified in the normal overworld view while switching between 3840×2160 and 3200×1800. Cross-level automatic clearing in 0.2.0 needs broader in-game coverage. Other levels, characters on multiple height layers, resolutions, and graphics-mod combinations have not been comprehensively verified. Camera-orientation checks pass numerical regressions, but the previously reported live flip has not been reproduced in-game. See the [verification record (Chinese)](docs/验证记录.md).

When characters occupy different height layers, the default is the layer of the character projected closest to the screen center. You can override the height in Fine-tune grid or restore the character layer. Invalid data suspends snapping from the previous automatic result; use temporary camera selection when valid candidates are available. The overworld Tab/Q map view is outside the supported scope.

## Building from source

Since 0.1.3, errors carry stable identifiers. For example, `[SS-GRID-006]` means waiting for a fresh camera frame timed out, and `[SS-GRID-011]` indicates that an abnormal camera-orientation candidate was found. Version 0.4.0 can preview a fresh frame that passes every other check: use **上下翻转** (Flip vertically), **左右翻转** (Flip horizontally), then **确认并记住** (Confirm and remember) under Fine-tune grid. Snapping and tinting stay paused until confirmed. Direction choices persist with preferences; existing marks stay in place. When reporting a problem, include the complete identifier, triggering action, level, and resolution. See the [error-code reference (Chinese)](docs/错误代码.md).

You need Windows x64, PowerShell 5.1+, and a network connection for the initial compiler download. Dependency sources and the font are included in the repository; the toolchain is excluded from Git history.

```powershell
.\setup.ps1
.\build.ps1
.\package.ps1
# Optional: wrap the player ZIP from the previous step in the graphical installer
.\build.ps1 -LoaderTrial
# Default builds omit the third-party loader. For the separately authorized
# StarSketch GitHub release, the maintainer supplies the original v1.0.1 ZIP
# with -GitHubLoaderArchive on the command below.
.\package-installer.ps1
# Installer regressions: operate only on isolated fixtures under work/
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\installer_tests.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\update_tests.ps1
```

To use an existing LLVM-MinGW 20251021 toolchain:

```powershell
.\build.ps1 -ToolchainPath 'C:\path\to\llvm-mingw'
```

`build.ps1` builds the DLL, core tests, camera-stack tests, update-notice tests, UI lifecycle tests, and the legacy image diagnostic, then runs all four test suites. Outputs go into `build/`. `package.ps1` creates a ZIP in `dist/` containing only player runtime files, instructions, and licenses. The default build does not launch the game or replace an installed DLL.

## Project layout

| Directory | Contents |
| --- | --- |
| `src/` | DXGI/DX12 integration, marks, UI, and read-only grid localization from game data |
| `tests/` | Core, camera-stack, update-notice, UI lifecycle, and installer regressions; numerical camera samples and diagnostic sources |
| `installer/` | Graphical window, install/uninstall module, and native launcher sources |
| `docs/` | [Feature specification](docs/功能规格.md), [grid implementation](docs/网格数据方案评估.md), [verification record](docs/验证记录.md), and [change history](docs/更新记录.md) (Chinese) |
| `assets/` | Noto Serif SC font and license |
| `third_party/` | Required ImGui sources and provenance notes |

Local authentication files, toolchains, build outputs, game screenshots, extracted game data, and research logs are excluded from the repository. Player binaries are distributed through Releases rather than source history.

## License

Project code is licensed under [MIT](LICENSE). Third-party components retain their own licenses; see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) for sources and scope. The repository does not include game executables or level packages. The README cover was edited from official promotional artwork; the game artwork belongs to its respective rights holders and is not covered by this project's MIT license.
