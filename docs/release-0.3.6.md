# StarSketch 0.3.6 · 修复游戏更新后的网格识别

《沉星之序》更新到 Steam 版本 **27423988** 后，即使已经进入关卡，草稿纸也可能提示「未读到当前关卡」（`SS-GRID-002`），导致网格和吸附无法使用。**0.3.6 已为普通版和 Mod Loader 兼容版修复这个问题。**

- 更新了关卡和相机的识别方式，恢复打开草稿纸时的自动定位和切关后的网格刷新。
- 保留对旧版游戏的支持。手柄操作和自定义键位保持不变。

## 如何更新

1. 保存进度并退出游戏。已安装 0.3.5 的玩家可以在游戏目录的 `StarSketch-Manager` 中检查更新，无需先卸载。
2. 也可以下载 **`StarSketch-0.3.6-installer.zip`**，完整解压后运行 `StarSketch-安装卸载.exe`，选择游戏目录，点击「安装 / 更新」。安装器会保留当前加载模式。
3. 从 Steam 启动游戏，进入关卡后按 **E** 或同时按下手柄的 **LT + RT** 打开草稿纸。若网格仍有偏差，请回到普通游戏视角，等镜头停稳后选择「重新识别」。

手动安装普通版可下载 `StarSketch-0.3.6-r67271-test.zip`。请勿用手动包覆盖 Mod Loader 兼容版。

一体安装包内置 [fame2gin 的 DLL Mod Loader v1.0.1](https://www.nexusmods.com/orderofthesinkingstar/mods/3?tab=description)，首次安装默认使用普通版。该组件经单独许可随 StarSketch 在 GitHub 分发，保留作者的原始许可。
