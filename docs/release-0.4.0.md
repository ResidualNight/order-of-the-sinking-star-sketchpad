# StarSketch 0.4.0 · 本地双人协作、数位笔与网格识别

现在可以两个人在同一块屏幕上一起解谜了。一个人用手柄操控角色，另一个人用鼠标或数位笔画路线、标记落点，或者用激光笔指给对方看。

特别感谢 **@biserhub** 贡献了 [Windows 原生数位笔支持（#2）](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/pull/2) 和 [本地双人协作与激光笔（#3）](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/pull/3)！

## 新功能

- **本地双人协作**默认关闭。按 **F8** 或点击「双人协作」切换。协作时 XInput 手柄交给游戏，**E** 可收起工具栏，收起后仍能画。再按 **F8** 回到单人模式。
- **激光笔**适合临时指路。协作时按 **L** 切换，松开后轨迹约两秒内消失，不占用撤销记录。默认按键盘 **B** 切回画笔。自定义快捷键冲突时，可用面板按钮。
- **Windows 原生数位笔**支持悬停定位、落笔绘制和倒转笔擦除，修复部分数位板能移动光标却画不出线的问题。默认也可按住侧键落笔擦除。

## 网格识别

- 适配 Steam 版本 **27506648**，修复网格正常识别时仍出现 `SS-GRID-001` 版本提示的问题。
- 游戏更新后，草稿纸会尝试按字段名和类型重新定位网格与关卡名。找不到场景相机入口时，如果能独立验证当前关卡，还会尝试备用相机。未知版本仍会显示兼容性提示，请在普通游戏视角检查网格贴合。

## 如何更新

保存进度并退出游戏。在游戏目录的 `StarSketch-Manager` 中检查更新，或下载 **[StarSketch-0.4.0-installer.zip](https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases/download/v0.4.0/StarSketch-0.4.0-installer.zip)**，完整解压后运行 `StarSketch-安装卸载.exe`，选择游戏目录并点击「安装 / 更新」。安装器会保留普通版或 Mod Loader 兼容版模式。

手动包 `StarSketch-0.4.0-r67271-test.zip` 沿用历史文件名，仅供普通版手动安装。请勿用它覆盖 Mod Loader 兼容版。

一体安装包内置 [fame2gin 的 DLL Mod Loader v1.0.1](https://www.nexusmods.com/orderofthesinkingstar/mods/3?tab=description)，经单独许可随 StarSketch 在 GitHub 分发，保留作者的原始许可。

---

## English

**Local co-op** lets one player control the game with an XInput controller while the other draws with a mouse or Windows pen. Press **F8** to switch modes, **E** to hide the toolbar while drawing, and **L** to toggle the laser pointer. Its trail fades in about two seconds without affecting undo history.

Thanks to **[@biserhub](https://github.com/biserhub)** for native Windows pen support and local co-op with the laser pointer. Pen input now supports hover, drawing and erasing on compatible tablets.

StarSketch recognizes Steam build **27506648** and no longer shows the unverified-build notice on that build. On unknown builds it can locate grid and level fields by name and type, and try a fallback camera after validating the level. Check grid alignment in normal gameplay.

Exit the game and check for updates in `StarSketch-Manager`, or extract the full **StarSketch-0.4.0-installer.zip** and run `StarSketch-安装卸载.exe`. The installer keeps your existing installation mode. The manual ZIP is for ordinary installations only.
