# StarSketch 0.3.4 社区加载器验证版

仅用于普通版已安装且出现 SS-LOAD-003 的电脑。这个工具只验证插件能否启动，不显示草稿纸，不修改游戏 EXE、安装记录或普通版 DLL。正常用户无需运行。

## 运行

1. 将验证包解压到游戏目录以外。启动普通版游戏，停在主菜单。双击 StarSketch-LoaderProbe.cmd 并按回车。没有检测到 SS-LOAD-003 会停止。
2. 确认路径正确并同意试验后，在游戏仍运行时输入 YES。等待工具提示再保存并退出游戏。
3. 需要另行下载《沉星之序》DLL Mod Loader v1.0.1。来源为 https://www.nexusmods.com/orderofthesinkingstar/mods/3?tab=files 。工具不包含或自动安装加载器。若还没安装，请依作者说明在退出游戏后安装。已有 winmm.dll 时不要覆盖，若无法确认它来自上述加载器，请取消。加载器会加载 ssmods 下的其他 DLL，请先确认其来源可信。
4. 确认游戏已关闭且社区加载器已就位，输入 READY。工具将添加 ssmods\StarSketch.LoaderProbe.dll。用 Steam 启动游戏，停在主菜单后回车。保留结果行。
5. 保存并退出游戏，回车清理。中途关闭工具可以在退出游戏后再次运行，输入 CLEAN 并粘贴游戏目录。清理只删除与本包校验值一致的测试插件。中断后可能留有空的 ssmods 目录。不要删除其他 Mod。若社区加载器是单独为本次测试新增的，请按作者说明移除本次自行添加的加载器文件。

## 结果

通过要求同一游戏目录、新启动的进程、普通版仍报 SS-LOAD-003、游戏目录的 winmm.dll 和指定插件均在进程内、插件初始化信号有效，并且本轮 ssloader.log 确认加载成功。只有其中一部分证据时，不能判定整个流程通过。工具不上传报告，不读取存档，不修改系统配置。验证工具只识别实测版本的 winmm.dll（SHA-256 为 6ba0ce7b05d800fd67cdcf3d2187a959e217cbefff445250ab9e988fb93cc7ab）。其他 Mod 也可能使用同名文件，校验不匹配将停止。版本号取自压缩包文件名，DLL 本身没有版本信息。

## 开发验证

在源码目录运行 build-loader-probe.ps1，传入 -InstallerArchive 指向未修改的 0.3.4 正式安装 ZIP，必要时传入 -ToolchainPath 指向 LLVM-MinGW。默认测试使用隔离目录和自有 Windows 测试进程。只有显式提供 -CommunityLoader 指向已自行核实来源的社区 winmm.dll 才会在隔离测试进程中运行该外部 DLL。隔离目录不提供系统安全沙箱。请勿传入来源不明的文件。

测试程序与真实游戏独立，不会启动或修改真实游戏。测试进程验证不代表真实游戏、DX12 绘图、相机或输入功能验收。

## DX12 本机试用版 ML 1

这是独立分支上的开发试验。只有显式指定 build.ps1 的 -LoaderTrial 参数时才构建 build\StarSketch.dll，普通构建仍输出 dxgi.dll。测试程序 tests\loader_dx12_tests.ps1 使用 -LoaderArchive（上文的外部压缩包）、-OrdinaryArchive（0.3.4 正式安装包）和 -ToolchainPath（LLVM-MinGW），在临时目录运行两个隐藏窗口进程。第三方 DLL 不随包提供。

独立插件路径固定为 ssmods\StarSketch.dll，字体和日志仍位于游戏根目录下的原位置。只有在主程序名称、加载器路径、系统 DXGI 和唯一的工厂入口均匹配，并且没有同目录 dxgi.dll 时才启用。沿用普通版交换链、绘图、手柄和网格代码，不在加载器初始化回调里创建 DXGI 工厂。试用版不请求在线更新，提示带 ML 标识，设置与普通版共用。已加载其他版本或恢复了原入口时，试用插件拒绝初始化。

本机经明确授权临时切换测试，不改变 SS-LOAD-003 诊断工具的启用条件。游戏退出后才能切换或恢复。测试期间不要运行普通版安装、修复或更新。实机关注 Steam 启动后左下角的「草稿纸 · ML」、E 键开关和移动松键、切关和吸附、手柄 LT+RT。故障时保留 ssloader.log 和 StarSketch.log。
