# StarSketch 0.3.5 · 可选的 Mod Loader 兼容版

普通版启动后没有草稿纸提示、检查目录显示 `SS-LOAD-003` 时，现在可以试用兼容版。**普通版能正常使用的玩家无需切换。** 安装器不会自动启用兼容版。

## 下载和更新

- 推荐下载 **`StarSketch-0.3.5-installer.zip`**，完整解压后运行 `StarSketch-安装卸载.exe`。一体包已内置 DLL Mod Loader v1.0.1，无需另行下载。
- 已安装 0.3.4 的玩家请先保存并退出游戏，可通过游戏目录下的 `StarSketch-Manager` 检查更新，也可以直接使用新版安装器。无需先卸载。
- `StarSketch-0.3.5-r67271-test.zip` 仅供手动安装普通版。请勿将它覆盖到兼容版目录。

## 普通版无法使用时

1. 先安装普通版，从 Steam 启动游戏。在主菜单点击安装器的「定位运行中的游戏」，核对目录并检查诊断信息。修复缺失文件、重启游戏后仍有问题，再考虑切换。
2. 保存并退出游戏。检测到 `SS-LOAD-003` 时点击「切换到兼容版…」，没有该错误码也可点击「普通版无法使用？」。请逐项阅读三次确认。选择「否」即取消。
3. 安装器校验文件后先移除普通版 `dxgi.dll`，再安装 `ssmods\StarSketch.dll` 和需要的加载器。重新从 Steam 启动游戏，看到「草稿纸 · ML」后按 **E** 打开。
4. 如需切回，退出游戏，使用新版安装器点击「检查目录」和「恢复普通版」。从游戏目录中的管理器切换时，请按提示选择同一份 StarSketch 一体安装包 ZIP。

**已有其他 Mod 时请注意**，加载器也会加载 `ssmods` 及下一级目录中的其他 DLL。仅保留可信插件。安装器会复用已验证的相同加载器，遇到未知的同名 DLL 会停止。恢复或卸载时会保留原有或其他插件正在使用的加载器。

感谢 fame2gin 制作的 [DLL Mod Loader v1.0.1](https://www.nexusmods.com/orderofthesinkingstar/mods/3?tab=description)。该组件经单独许可随 StarSketch 在 GitHub 分发，不适用 StarSketch 的 MIT 许可证。
