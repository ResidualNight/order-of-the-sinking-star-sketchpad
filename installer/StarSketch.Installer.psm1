Set-StrictMode -Version 2
$ErrorActionPreference='Stop'
$script:Product='StarSketch'
$script:StateName='StarSketch-install.json'
$script:ManagerName='StarSketch-Manager'
$script:RunningGameProbe={ @(Get-Process -Name sinking_star -ErrorAction SilentlyContinue).Count -gt 0 }
$script:PayloadMap=[ordered]@{
 'dxgi.dll'='dxgi.dll'
 'StarSketch-assets/NotoSerifSC.ttf'='StarSketch-assets/NotoSerifSC.ttf'
 '使用说明.txt'='StarSketch-assets/使用说明.txt'
 'licenses/Dear-ImGui-MIT.txt'='StarSketch-assets/licenses/Dear-ImGui-MIT.txt'
 'licenses/LLVM.txt'='StarSketch-assets/licenses/LLVM.txt'
 'licenses/MinGW-COPYING'='StarSketch-assets/licenses/MinGW-COPYING'
 'licenses/MinGW-COPYING.MinGW-w64.txt'='StarSketch-assets/licenses/MinGW-COPYING.MinGW-w64.txt'
 'licenses/MinGW-COPYING.MinGW-w64-runtime.txt'='StarSketch-assets/licenses/MinGW-COPYING.MinGW-w64-runtime.txt'
 'licenses/MinGW-COPYING.winpthreads.txt'='StarSketch-assets/licenses/MinGW-COPYING.winpthreads.txt'
 'licenses/OFL-NotoSerifSC.txt'='StarSketch-assets/licenses/OFL-NotoSerifSC.txt'
 'licenses/StarSketch-MIT.txt'='StarSketch-assets/licenses/StarSketch-MIT.txt'
}
$script:ManagerFiles=@('StarSketch-Setup.ps1','StarSketch.Installer.psm1','StarSketch-安装卸载.cmd','StarSketch-package.json')
$script:OwnedPaths=@($script:PayloadMap.Values)+@($script:ManagerFiles | ForEach-Object{"$script:ManagerName/$_"})
$script:PluginPath='ssmods/StarSketch.dll'
$script:LoaderHash='6ba0ce7b05d800fd67cdcf3d2187a959e217cbefff445250ab9e988fb93cc7ab'
$script:LoaderPaths=@($script:PluginPath,'winmm.dll')
function Format-StarSketchError($Message){
 if($Message -is [Exception]){
  for($cause=$Message;$cause;$cause=$cause.InnerException){if($cause.Message -match '^\[SS-(INSTALL|UPDATE|COMPAT|LOAD)-\d{3}\] '){return $cause.Message}}
  $Message=$Message.GetBaseException().Message
 }
 $Message=[string]$Message
 if($Message -match '^\[SS-(INSTALL|UPDATE|COMPAT|LOAD)-\d{3}\] '){return $Message}
 return "[SS-INSTALL-099] $Message"
}
function Get-StarSketchHash([string]$Path){
 # The graphical host can run without the Windows PowerShell Get-FileHash command.
 $stream=[IO.File]::OpenRead($Path)
 try{
  $sha256=[Security.Cryptography.SHA256]::Create()
  try{return [BitConverter]::ToString($sha256.ComputeHash($stream)).Replace('-','').ToLowerInvariant()}
  finally{$sha256.Dispose()}
 }finally{$stream.Dispose()}
}
function Assert-StarSketchPlainPath([string]$Path){
 $cursor=[IO.Path]::GetFullPath($Path)
 while($cursor){
  if(Test-Path -LiteralPath $cursor){
   if((Get-Item -LiteralPath $cursor -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw "[SS-INSTALL-001] 路径含有链接或重定向目录，已停止操作：$cursor"}
  }
  $parent=[IO.Directory]::GetParent($cursor)
  if(!$parent){break};$cursor=$parent.FullName
 }
}
function Get-StarSketchGameDirectory([string]$Path){
 if([string]::IsNullOrWhiteSpace($Path)){throw '[SS-INSTALL-002] 请先选择沉星之序的游戏安装文件夹。'}
 $value=$Path.Trim().Trim('"')
 if(![IO.Path]::IsPathRooted($value)){throw '[SS-INSTALL-003] 请选择完整的游戏文件夹路径。'}
 $root=[IO.Path]::GetFullPath($value)
 if($root.Length -gt [IO.Path]::GetPathRoot($root).Length){$root=$root.TrimEnd([IO.Path]::DirectorySeparatorChar)}
 if(!(Test-Path -LiteralPath $root -PathType Container)){throw '[SS-INSTALL-004] 选择的文件夹不存在。'}
 Assert-StarSketchPlainPath $root
 $exe=Join-Path $root 'sinking_star.exe'
 if(!(Test-Path -LiteralPath $exe -PathType Leaf)){throw '[SS-INSTALL-005] 该文件夹没有 sinking_star.exe。请选择游戏程序所在的文件夹。'}
 Assert-StarSketchPlainPath $exe
 return $root
}
function Get-StarSketchTarget([string]$Root,[string]$Relative){
 if($Relative -ne $script:StateName -and $Relative -notin $script:OwnedPaths -and $Relative -notin $script:LoaderPaths){throw "[SS-INSTALL-006] 安装记录包含不属于草稿纸的文件，已停止操作：$Relative"}
 $full=[IO.Path]::GetFullPath((Join-Path $Root $Relative))
 if(!$full.StartsWith($Root.TrimEnd([IO.Path]::DirectorySeparatorChar)+[IO.Path]::DirectorySeparatorChar,[StringComparison]::OrdinalIgnoreCase)){throw '[SS-INSTALL-007] 文件路径超出所选游戏目录。'}
 Assert-StarSketchPlainPath $full
 if((Test-Path -LiteralPath $full) -and !(Test-Path -LiteralPath $full -PathType Leaf)){throw "[SS-INSTALL-008] 目标位置不是普通文件：$Relative"}
 return $full
}
function Get-StarSketchPackage([string]$Path){
 if(!(Test-Path -LiteralPath $Path -PathType Leaf)){throw '[SS-INSTALL-009] 缺少安装包清单。请完整解压安装包后重试。'}
 Assert-StarSketchPlainPath $Path
 $info=Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
 if($info.product -ne $script:Product -or $info.schema -ne 1 -or $info.version -notmatch '^\d+\.\d+\.\d+$'){throw '[SS-INSTALL-010] 安装包清单格式无效。'}
 $files=@($info.files);$names=@($files | ForEach-Object{$_.path})
 if($files.Count -ne $script:PayloadMap.Count -or @($names | Sort-Object -Unique).Count -ne $files.Count){throw '[SS-INSTALL-011] 安装包文件清单不完整。'}
 foreach($item in $files){if($item.path -notin @($script:PayloadMap.Keys) -or $item.sha256 -notmatch '^[0-9a-f]{64}$'){throw '[SS-INSTALL-012] 安装包包含未知文件或无效校验值。'}}
 $dll=@($files | Where-Object path -eq 'dxgi.dll')[0]
 if($dll.sha256 -notin @($info.known_dll_sha256)){throw '[SS-INSTALL-013] 安装包 DLL 身份校验失败。'}
 foreach($hash in @($info.known_dll_sha256)){if($hash -notmatch '^[0-9a-f]{64}$'){throw '[SS-INSTALL-014] 安装包版本识别清单无效。'}}
 $repairFiles=$info.PSObject.Properties['known_repair_files']
 if($repairFiles){
  if($repairFiles.Value -isnot [pscustomobject]){throw '[SS-INSTALL-010] 安装包修复清单格式无效。'}
  foreach($entry in $repairFiles.Value.PSObject.Properties){
   if($entry.Name -ceq 'dxgi.dll' -or $entry.Name -cnotin $script:OwnedPaths -or
      $entry.Value -isnot [array] -or !$entry.Value.Count -or @($entry.Value -cnotmatch '\A[0-9a-f]{64}\z').Count){
    throw '[SS-INSTALL-010] 安装包修复清单格式无效。'
   }
  }
 }
 if($info.PSObject.Properties['loader_plugin']){
  $plugin=$info.loader_plugin
  if($plugin.sha256 -cnotmatch '\A[0-9a-f]{64}\z' -or $plugin.size -lt 1MB -or $plugin.size -gt 8MB -or
     $plugin.gzip_base64 -isnot [string] -or $plugin.gzip_base64.Length -gt 12MB -or
     $plugin.sha256 -notin $info.known_loader_plugins -or @($info.known_loader_plugins -cnotmatch '\A[0-9a-f]{64}\z').Count){
    throw '[SS-INSTALL-010] 兼容版组件清单无效。'
  }
 }
 return $info
}
function Read-StarSketchState([string]$Root,$Package){
 $statePath=Get-StarSketchTarget $Root $script:StateName
 if(!(Test-Path -LiteralPath $statePath)){return $null}
 $state=Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
 if($state.product -ne $script:Product -or $state.schema -notin @(1,2) -or $state.version -notmatch '^\d+\.\d+\.\d+$'){throw '[SS-INSTALL-015] 现有安装记录无效，未改动任何文件。'}
 $files=@($state.files)
 if(!$files.Count -or $files.Count -gt 32){throw '[SS-INSTALL-016] 安装记录文件数量无效。'}
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($item in $files){
  if(($state.schema -eq 1 -and $item.path -in $script:LoaderPaths) -or !$seen.Add([string]$item.path) -or $item.sha256 -notmatch '^[0-9a-f]{64}$' -or $item.path -eq $script:StateName){throw '[SS-INSTALL-017] 安装记录包含重复或无效条目。'}
  $null=Get-StarSketchTarget $Root $item.path
 }
 if($state.schema -eq 2){
  $plugin=@($files | Where-Object path -eq $script:PluginPath)
  $loader=@($files | Where-Object path -eq 'winmm.dll')
  if(!$Package.PSObject.Properties['loader_plugin'] -or $state.mode -ne 'loader' -or $seen.Contains('dxgi.dll') -or
     $plugin.Count -ne 1 -or $plugin[0].sha256 -notin $Package.known_loader_plugins -or
     ($loader.Count -and $loader[0].sha256 -ne $script:LoaderHash)){
   throw '[SS-INSTALL-040] 无法确认兼容版归属，请使用相同或更新版本的完整安装器。'
  }
  return $state
 }
 $dll=@($files | Where-Object path -eq 'dxgi.dll')
 if($dll.Count -ne 1 -or $dll[0].sha256 -notin @($Package.known_dll_sha256)){throw '[SS-INSTALL-018] 无法确认现有 DLL 属于本工具，请使用对应版本的管理工具。'}
 return $state
}
function Assert-StarSketchStopped{
 if(& $script:RunningGameProbe){throw '[SS-INSTALL-019] 请先保存进度并退出沉星之序，再安装、更新或卸载。工具不会关闭游戏。'}
}
function Get-StarSketchLegacyState([string]$Root,$Package){
 $dll=Get-StarSketchTarget $Root 'dxgi.dll'
 if(!(Test-Path -LiteralPath $dll)){return $null}
 $hash=Get-StarSketchHash $dll
 if($hash -notin @($Package.known_dll_sha256)){throw '[SS-INSTALL-020] 检测到其他模组或未知来源的 dxgi.dll，已停止操作。请先自行处理兼容性。'}
 $files=@([pscustomobject]@{path='dxgi.dll';sha256=$hash})
 $font=Get-StarSketchTarget $Root 'StarSketch-assets/NotoSerifSC.ttf'
 if(Test-Path -LiteralPath $font){
  $fontHash=Get-StarSketchHash $font
  $expected=@($Package.files | Where-Object path -eq 'StarSketch-assets/NotoSerifSC.ttf')[0].sha256
  if($fontHash -ne $expected){throw '[SS-INSTALL-021] 现有字体文件已被修改，未改动任何文件。请先备份并检查 StarSketch-assets。'}
  $files+=[pscustomobject]@{path='StarSketch-assets/NotoSerifSC.ttf';sha256=$fontHash}
 }
 return [pscustomobject]@{product=$script:Product;schema=1;version='manual';files=$files}
}
function Assert-StarSketchOwnedFiles([string]$Root,$State){
 if(!$State){return}
 foreach($item in @($State.files)){
  $path=Get-StarSketchTarget $Root $item.path
  if((Test-Path -LiteralPath $path) -and (Get-StarSketchHash $path) -ne $item.sha256){throw "[SS-INSTALL-022] 文件与安装记录不符：$($item.path)。若上次更新中断，请退出游戏后用同一完整包点击「安装 / 更新」。未知文件不会被覆盖。"}
 }
}
function Get-StarSketchLegacyVersion($State,$Package){
 $dllHash=@($State.files | Where-Object path -eq 'dxgi.dll')[0].sha256
 $bundledHash=@($Package.files | Where-Object path -eq 'dxgi.dll')[0].sha256
 if($dllHash -eq $bundledHash){return $Package.version}
 if($dllHash -eq 'fb767808a0389e543af41d3f9496e849ddeda0a1b8b7c8dbc3fb50fa16828617'){return '0.1.1'}
 if($dllHash -in @('d8b4cd185bcb01f37bc9477bedcff5370928d1ad95430df33b279086199c8c29','9f7bab48c931d01152a328cea80e3f12537750708c4aae5e1f222066505ad575','4a05fdb377c3c1428431e35cf6e1edec3f55b20e799e49ff4c8ccc185aa292d2')){return '0.1.2'}
 return '0.0.0'
}
function Get-StarSketchDxgiSnapshot([string]$GameExecutable){
 try{$processes=@([Diagnostics.Process]::GetProcessesByName('sinking_star'))}
 catch{return [pscustomobject]@{state='unavailable'}}
 $matching=[Collections.Generic.List[Diagnostics.Process]]::new()
 $otherDirectory=$false
 $unavailable=$false
 try{
  foreach($process in $processes){
   try{
    if($process.HasExited){continue}
    $executable=$process.MainModule
    if(!$executable){$unavailable=$true;continue}
    if(!$GameExecutable -or $executable.FileName -ieq $GameExecutable){$matching.Add($process)}else{$otherDirectory=$true}
   }catch{$unavailable=$true}
  }
  if($matching.Count -gt 1){return [pscustomobject]@{state='multiple_instances'}}
  if(!$unavailable -and $matching.Count -eq 1){
   $process=$matching[0]
   try{
    if(!$GameExecutable){
     $path=$process.MainModule.FileName
     if($process.HasExited -or [IO.Path]::GetFileName($path) -ine 'sinking_star.exe'){return [pscustomobject]@{state='unavailable'}}
     return [pscustomobject]@{state='located';executable=$path}
    }
    $started=$process.StartTime.ToUniversalTime()
    $modules=$process.Modules
    $dxgi=@($modules | Where-Object ModuleName -ieq 'dxgi.dll' | ForEach-Object FileName)
    if(!$process.HasExited){return [pscustomobject]@{state='running';processId=$process.Id;started=$started;dxgi=$dxgi;modules=$modules}}
   }catch{$unavailable=$true}
  }
 }finally{foreach($process in $processes){$process.Dispose()}}
 $state=if($unavailable){'unavailable'}elseif($otherDirectory){'different_directory'}else{'not_running'}
 return [pscustomobject]@{state=$state}
}
function Find-StarSketchRunningGame{
 $snapshot=Get-StarSketchDxgiSnapshot ''
 switch($snapshot.state){
  'located' {return Get-StarSketchGameDirectory ([IO.Path]::GetDirectoryName($snapshot.executable))}
  'multiple_instances' {throw '[SS-LOAD-006] 有多个游戏实例，无法自动选择。请只保留一个游戏实例，或手动浏览目录。'}
  'not_running' {throw '[SS-LOAD-007] 请从 Steam 启动游戏，停在主菜单后再点「定位运行中的游戏」，也可以直接浏览游戏目录。'}
  default {throw '[SS-LOAD-007] 无法确定游戏路径。请使用 Steam 的「管理 → 浏览本地文件」选择游戏目录。'}
 }
}
function Get-StarSketchKnownDxgiStatus{
 # Query just the native DXGI section. Never map it or load a DLL to test resolution.
 if(![Environment]::Is64BitProcess){return '无法判断（非 64 位安装器）'}
 if(!('StarSketch.DxgiSectionCheck' -as [type])){
  Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;
namespace StarSketch {
    public static class DxgiSectionCheck {
        [StructLayout(LayoutKind.Sequential)]
        struct UnicodeString {
            public ushort Length, MaximumLength;
            public IntPtr Buffer;
        }
        [StructLayout(LayoutKind.Sequential)]
        struct ObjectAttributes {
            public int Length;
            public IntPtr RootDirectory, ObjectName;
            public uint Attributes;
            public IntPtr SecurityDescriptor, SecurityQualityOfService;
        }
        [DllImport("ntdll.dll")]
        static extern uint NtOpenSection(out SafeFileHandle handle, uint access, ref ObjectAttributes attributes);
        public static uint Query() {
            const string name = @"\KnownDlls\dxgi.dll";
            const uint SectionQuery = 1, CaseInsensitive = 0x40;
            UnicodeString text = new UnicodeString();
            ObjectAttributes attributes = new ObjectAttributes();
            try {
                text.Buffer = Marshal.StringToHGlobalUni(name);
                text.Length = (ushort)(name.Length * 2);
                text.MaximumLength = (ushort)(text.Length + 2);
                attributes.Length = Marshal.SizeOf(attributes);
                attributes.Attributes = CaseInsensitive;
                attributes.ObjectName = Marshal.AllocHGlobal(Marshal.SizeOf(text));
                Marshal.StructureToPtr(text, attributes.ObjectName, false);
                SafeFileHandle handle;
                uint status = NtOpenSection(out handle, SectionQuery, ref attributes);
                if (handle != null) handle.Dispose();
                return status;
            } finally {
                Marshal.FreeHGlobal(attributes.ObjectName);
                Marshal.FreeHGlobal(text.Buffer);
            }
        }
    }
}
'@
 }
 $code=[StarSketch.DxgiSectionCheck]::Query().ToString('X8')
 switch($code){
  '00000000' {return '存在'}
  'C0000034' {return '未找到'}
  'C0000022' {return '无法判断（拒绝访问）'}
  default {return "无法判断（NTSTATUS 0x$code）"}
 }
}
function Get-StarSketchKnownDxgiRegistration{
 $key=[Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SYSTEM\CurrentControlSet\Control\Session Manager\KnownDLLs')
 if(!$key){return '无法读取'}
 try{
  foreach($name in $key.GetValueNames()){
   if($key.GetValue($name,$null,[Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) -ieq 'dxgi.dll'){return '有'}
  }
  return '无'
 }finally{$key.Dispose()}
}
function Get-StarSketchOverlaySummary($Snapshot){
 # Reuse the same process snapshot. Only fixed labels can leave this function.
 if(!$Snapshot.PSObject.Properties['modules'] -or !$Snapshot.modules){return '无法读取'}
 $names=@($Snapshot.modules | ForEach-Object ModuleName)
 $found=@(foreach($entry in ([ordered]@{
  'Steam'='gameoverlayrenderer64.dll'
  'Discord'='DiscordHook64.dll'
  'RTSS'='RTSSHooks64.dll'
  'OBS'='graphics-hook64.dll'
  'NVIDIA'='nvspcap64.dll'
  'AMD'='amdihk64.dll'
  'ReShade'='ReShade64.dll'
 }).GetEnumerator()){
  if($entry.Value -in $names){$entry.Key}
 })
 if(!$found.Count){return '未匹配'}
 return ($found -join '、')
}
function Get-StarSketchLoadEnvironment([string]$GameExecutable,$Snapshot){
 '【SS-LOAD-003 环境检测】'
 $key=$null
 $build='未知'
 $display=''
 try{
  $key=[Microsoft.Win32.Registry]::LocalMachine.OpenSubKey('SOFTWARE\Microsoft\Windows NT\CurrentVersion')
  if($key){
   $number=$key.GetValue('CurrentBuildNumber')
   $revision=$key.GetValue('UBR')
   if($number -match '\A\d{4,6}\z'){
    $build=$number
    if($revision -is [int]){$build="$build.$revision"}
   }
   $version=$key.GetValue('DisplayVersion')
   if($version -match '\A[0-9]{2}(H[12]|\d{2})\z'){$display="（$version）"}
  }
 }catch{}finally{if($key){$key.Dispose()}}
 "Windows 内部版本 $build$display"
 try{$runtime=Get-StarSketchKnownDxgiStatus}catch{$runtime='无法判断'}
 try{$registered=Get-StarSketchKnownDxgiRegistration}catch{$registered='无法读取'}
 "运行时 \KnownDlls\dxgi.dll $runtime"
 "注册表 KnownDLLs 直接列出 dxgi.dll $registered"
 $fileVersion='无法读取'
 try{
  $v=[Diagnostics.FileVersionInfo]::GetVersionInfo((Join-Path ([Environment]::SystemDirectory) 'dxgi.dll'))
  $fileVersion='{0}.{1}.{2}.{3}' -f $v.FileMajorPart,$v.FileMinorPart,$v.FileBuildPart,$v.FilePrivatePart
 }catch{}
 "系统 DXGI 文件版本 $fileVersion"
 try{$overlays=Get-StarSketchOverlaySummary $Snapshot}catch{$overlays='无法读取'}
 "游戏内常见覆盖层或录屏模块（仅供排查） $overlays"
 try{"游戏 EXE SHA-256 $((Get-StarSketchHash $GameExecutable))"}catch{'游戏 EXE SHA-256 无法读取'}
 if($build -match '^22000(\.|$)'){'Windows 主版本号与问题 #1 的反馈一致。'}
}
function Get-StarSketchLogPaths([string]$Root,[uint32]$ProcessId){
 Join-Path $Root 'StarSketch.log'
 # A relocated profile can point at a disconnected drive. Do not let a
 # missing fallback directory prevent inspection of the game-directory log.
 if($env:LOCALAPPDATA){
  try{Join-Path $env:LOCALAPPDATA "StarSketch\StarSketch-$ProcessId.log" -ErrorAction Stop}catch{}
 }
}
function Get-StarSketchStartupLogReport([string]$Root,$Snapshot){
 $sections=[Collections.Generic.List[string]]::new()
 $oldLog=$false
 $unreadable=$false
 foreach($path in Get-StarSketchLogPaths $Root $Snapshot.processId){
  try{
   if(!(Test-Path -LiteralPath $path -PathType Leaf)){continue}
   Assert-StarSketchPlainPath $path
   $log=Get-Item -LiteralPath $path
   if(!$log.Length){continue}
   # The shared log is append-only and older startup lines do not identify a process.
   if($log.CreationTimeUtc -lt $Snapshot.started -or $log.LastWriteTimeUtc -lt $Snapshot.started){$oldLog=$true;continue}
   $stream=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
   try{
    $offset=[Math]::Max(0L,$stream.Length-8KB)
    $stream.Position=$offset
    $reader=[IO.BinaryReader]::new($stream)
    try{$text=[Text.Encoding]::UTF8.GetString($reader.ReadBytes(8KB))}finally{$reader.Dispose()}
   }finally{$stream.Dispose()}
   if($offset){
    $firstNewline=$text.IndexOf("`n")
    if($firstNewline -lt 0){$unreadable=$true;continue}
    $text=$text.Substring($firstNewline+1)
   }
   # WinForms and the Unicode clipboard both treat a NUL as end of text.
   $text=$text.Replace([char]0,[char]0xfffd).TrimStart([char]0xfeff).Trim()
   if($text){$sections.Add("$($log.Name)（本次启动后新建，末尾最多 8 KiB）`r`n$text")}
  }catch{$unreadable=$true}
 }
 if(!$sections.Count){$sections.Add('未找到本次启动的可用 StarSketch 日志，可直接反馈以上检查结果。')}
 if($oldLog){$sections.Add('早于本次启动创建或写入的日志已略过。')}
 if($unreadable){$sections.Add('有日志无法读取完整的末尾内容。')}
 return $sections -join "`r`n`r`n"
}
function Get-StarSketchLoadStatus([string]$Root){
 $gameExecutable=Join-Path $Root 'sinking_star.exe'
 $snapshot=Get-StarSketchDxgiSnapshot $gameExecutable
 switch($snapshot.state){
  'not_running' {return @{message='要确认草稿纸是否加载，请从 Steam 启动游戏，进入主菜单后保持游戏运行，再点击「检查目录」。'}}
  'different_directory' {return @{message='[SS-LOAD-002] 运行中的游戏来自另一个目录。点「定位运行中的游戏」检查实际目录，退出游戏后在该目录安装普通版。'}}
  'multiple_instances' {return @{message='[SS-LOAD-006] 选定目录有多个游戏实例正在运行。请只保留要检查的实例，再点击「检查目录」。'}}
  'unavailable' {return @{message='暂时无法读取游戏进程的模块。请等游戏进入主菜单，再用 64 位安装工具点击「检查目录」。'}}
  'running' {}
  default {return @{message='暂时无法确认游戏加载状态，请稍后重新检查。'}}
 }
 $modules=@($snapshot.dxgi)
 if((Join-Path $Root 'dxgi.dll') -in $modules){
  foreach($path in Get-StarSketchLogPaths $Root $snapshot.processId){
   $log=Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
   if($log -and !$log.PSIsContainer -and $log.Length -gt 0 -and $log.LastWriteTimeUtc -ge $snapshot.started){
    return @{message="游戏已加载草稿纸 DLL，找到本次启动后写入的日志 $($log.Name)。"}
   }
  }
  return @{message='[SS-LOAD-005] 游戏已加载目录中的草稿纸 DLL，暂未找到本次启动写入的日志。请进入主菜单后重查。'}
 }
 if(!$modules.Count){return @{message='游戏尚未加载 DXGI。请进入主菜单后再检查。'}}
 $systemDxgi=Join-Path ([Environment]::SystemDirectory) 'dxgi.dll'
 if($modules.Count -eq 1 -and $modules[0] -ieq $systemDxgi){
  $message=@(
   '[SS-LOAD-003] 普通版运行文件已通过校验。本次游戏只加载了 Windows 系统 DXGI。'
   "已加载的 DXGI $($modules[0])"
   ('游戏进程 PID {0}，启动 UTC {1:o}' -f $snapshot.processId,$snapshot.started)
  )
  try{
   $record=Get-Item -LiteralPath (Join-Path $Root $script:StateName) -ErrorAction Stop
   $message+=('安装记录写入 UTC {0:o}' -f $record.LastWriteTimeUtc)
   if($record.LastWriteTimeUtc -gt $snapshot.started){
    $message+='安装记录晚于本次游戏启动。请先保存、完全退出游戏，再从 Steam 启动并重新检查普通版。'
   }
  }catch{} # A manual installation has no receipt.
  try{$message+=@(Get-StarSketchLoadEnvironment $gameExecutable $snapshot)}
  catch{$message+='环境检测未能完成，仍可复制其他检查结果。'}
  $logText=$null
  try{$logText=Get-StarSketchStartupLogReport $Root $snapshot}catch{}
  if([string]::IsNullOrWhiteSpace($logText)){$logText='未找到本次启动的可用 StarSketch 日志，可直接反馈以上检查结果。'}
  return @{
   message=$message -join "`r`n"
   log_report=$logText
   target=[pscustomobject]@{processId=$snapshot.processId;created=$snapshot.started.ToFileTimeUtc();root=$Root}
  }
 }
 return @{message='[SS-LOAD-004] 游戏加载了其他位置的 DXGI，当前游戏目录中的草稿纸 DLL 未加载。'}
}
function Get-StarSketchStatus([string]$GameDirectory,$Package,[switch]$CheckLoad){
 $root=Get-StarSketchGameDirectory $GameDirectory
 $state=Read-StarSketchState $root $Package
 if($state -and $state.schema -eq 2){return Get-StarSketchLoaderStatus $root $state $CheckLoad}
 Assert-StarSketchNoLoaderConflict $root
 $manual=!$state
 if(!$state){$state=Get-StarSketchLegacyState $root $Package}
 if(!$state){
  $hasFolders=(Test-Path -LiteralPath (Join-Path $root 'StarSketch-assets') -PathType Container) -or (Test-Path -LiteralPath (Join-Path $root $script:ManagerName) -PathType Container)
  $message=if($hasFolders){'[SS-LOAD-001] 找到了草稿纸资源或管理目录，但游戏 EXE 同级缺少 dxgi.dll。退出游戏后，可用完整安装包中的「安装 / 更新」补齐。'}else{'游戏目录正确，可以安装草稿纸。'}
  return [pscustomobject]@{root=$root;installed=$false;runtime_files_present=$false;version='';update_version='';installation='none';display_version='';compatibility_target=$null;load_report='';message=$message}
 }
 Assert-StarSketchOwnedFiles $root $state
 $current=if($manual){Get-StarSketchLegacyVersion $state $Package}else{$state.version}
 $label=if($current -eq '0.0.0'){'版本未登记'}else{$current}
 $kind=if($manual){'手动复制'}else{'可视化安装器安装'}
 $missing=@(foreach($file in @('dxgi.dll','StarSketch-assets/NotoSerifSC.ttf')){
  if(!(Test-Path -LiteralPath (Get-StarSketchTarget $root $file) -PathType Leaf)){$file}
 })
 $compatibilityTarget=$null
 $loadReport=''
 if($missing.Count){
  $message="[SS-LOAD-001] 检测到 StarSketch $label 的安装记录，但缺少运行文件 $($missing -join '、')。退出游戏后，用完整安装包中的「安装 / 更新」修复。"
 }else{
  $message="检测到 StarSketch $label（$kind），运行文件已就位。"
  if($CheckLoad){
   $load=Get-StarSketchLoadStatus $root
   $message+="`r`n`r`n"+$load.message
   $compatibilityTarget=$load['target']
   # The system-only DXGI diagnosis is sufficient to offer Copy. Log access
   # is optional, including if path lookup or the whole log reader fails.
   if($compatibilityTarget){
    $dllRecord=@($state.files | Where-Object path -eq 'dxgi.dll')[0]
    $loadReport="$message`r`n普通版 DLL SHA-256 $($dllRecord.sha256)`r`n`r`n$($load.log_report)"
   }
  }else{
   $message+="`r`n更新：在完整安装包窗口中点击「安装 / 更新」安装本包 $($Package.version)，无需先卸载。`r`n卸载：点击「卸载草稿纸」移除当前版本，保留游戏、存档及其他文件。"
   if($manual){$message+="`r`n手动版仅移除已确认归属的 DLL 和原字体；旧说明、许可证及自行添加的文件保留。"}
   if($current -eq '0.1.2'){$message+="`r`n0.1.2 旧管理入口没有在线更新功能，请使用新版完整安装包；更新后管理入口会一并升级。"}
  }
 }
 return [pscustomobject]@{root=$root;installed=$true;runtime_files_present=($missing.Count -eq 0);version=$state.version;update_version=$current;installation=$(if($manual){'manual'}else{'managed'});display_version=$label;compatibility_target=$compatibilityTarget;load_report=$loadReport;message=$message}
}
function Get-StarSketchCompatibilityBundle([string]$Directory){
 if([string]::IsNullOrWhiteSpace($Directory)){return $null}
 $root=[IO.Path]::GetFullPath($Directory)
 $payload=Join-Path $root 'payload\StarSketch-package.json'
 $exe=Join-Path $root 'StarSketch-Compat.exe'
 $checksum=Join-Path $root 'StarSketch-Compat.sha256'
 if(!(Test-Path -LiteralPath $payload -PathType Leaf) -or !(Test-Path -LiteralPath $exe -PathType Leaf) -or
    !(Test-Path -LiteralPath $checksum -PathType Leaf)){return $null}
 return [pscustomobject]@{exe=$exe;checksum=$checksum}
}
function Invoke-StarSketchCompatibility([string]$Path,$Target){
 $start=[Diagnostics.ProcessStartInfo]::new()
 $start.FileName=$Path
 $start.Arguments='{0} {1}' -f [uint32]$Target.processId,[uint64]$Target.created
 $start.WorkingDirectory=[IO.Path]::GetDirectoryName($Path)
 $start.UseShellExecute=$false
 $start.CreateNoWindow=$true
 $process=[Diagnostics.Process]::Start($start)
 if($process){$process.Dispose()}
}
function Start-StarSketchCompatibility([string]$GameDirectory,$Package,[string]$BundleDirectory,$DetectedTarget){
 $compat=Get-StarSketchCompatibilityBundle $BundleDirectory
 if(!$compat){throw '[SS-COMPAT-002] 请从完整的兼容试用包打开安装器。'}
 $status=Get-StarSketchStatus $GameDirectory $Package -CheckLoad
 $target=$status.compatibility_target
 if(!$DetectedTarget -or !$target -or $target.root -ine $DetectedTarget.root -or $target.processId -ne $DetectedTarget.processId -or $target.created -ne $DetectedTarget.created){
  throw '[SS-COMPAT-001] 当前游戏与先前检查结果不同。请让游戏停在主菜单，再点「检查目录」。'
 }
 Assert-StarSketchPlainPath $compat.checksum
 Assert-StarSketchPlainPath $compat.exe
 $expected=if((Get-Item -LiteralPath $compat.checksum).Length -le 128){([IO.File]::ReadAllText($compat.checksum)).Trim()}else{''}
 if($expected -cnotmatch '^[0-9a-f]{64}$' -or (Get-StarSketchHash $compat.exe) -cne $expected){
  throw '[SS-COMPAT-002] 兼容程序缺失或校验失败，请重新完整解压兼容试用包。'
 }
 try{Invoke-StarSketchCompatibility $compat.exe $target}
 catch{throw '[SS-COMPAT-003] 无法启动兼容程序，请重新解压兼容试用包后重试。'}
 return [pscustomobject]@{message='已请求启动兼容模式。切回游戏窗口，按 Ctrl+Shift+E 进入绘画，按 E 返回游戏。'}
}
function New-StarSketchTransaction([string]$Root){
 $path=Join-Path $Root ('.StarSketch-transaction-'+[guid]::NewGuid().ToString('N'))
 Assert-StarSketchPlainPath $path
 [IO.Directory]::CreateDirectory($path) | Out-Null
 return $path
}
function Remove-StarSketchTransaction([string]$Root,[string]$Path){
 $full=[IO.Path]::GetFullPath($Path)
 if([IO.Path]::GetDirectoryName($full) -ne $Root -or [IO.Path]::GetFileName($full) -notmatch '^\.StarSketch-transaction-[0-9a-f]{32}$'){throw '[SS-INSTALL-023] 拒绝清理未验证的临时路径。'}
 Assert-StarSketchPlainPath $full
 foreach($entry in Get-ChildItem -LiteralPath $full -Force -Recurse){if($entry.Attributes -band [IO.FileAttributes]::ReparsePoint){throw '[SS-INSTALL-024] 临时目录出现链接，已保留现场。'}}
 Remove-Item -LiteralPath $full -Recurse -Force
}
function Ensure-StarSketchParent([string]$Root,[string]$Relative,[Collections.Generic.List[string]]$Created){
 $target=Get-StarSketchTarget $Root $Relative
 $parent=[IO.Path]::GetDirectoryName($target)
 $missing=[Collections.Generic.List[string]]::new()
 for($cursor=$parent;$cursor -ne $Root -and !(Test-Path -LiteralPath $cursor);$cursor=[IO.Path]::GetDirectoryName($cursor)){$missing.Add($cursor)}
 for($i=$missing.Count-1;$i -ge 0;$i--){[IO.Directory]::CreateDirectory($missing[$i]) | Out-Null;$Created.Add($missing[$i])}
 return $target
}
function Commit-StarSketchFile([string]$Source,[string]$Target){
 if(Test-Path -LiteralPath $Target){[IO.File]::Replace($Source,$Target,($Source+'.replaced'))}else{[IO.File]::Move($Source,$Target)}
}
function Move-StarSketchFile([string]$Source,[string]$Target){[IO.File]::Move($Source,$Target)}
function Restore-StarSketchChanges($Changes){
 $errors=[Collections.Generic.List[string]]::new()
 for($i=$Changes.Count-1;$i -ge 0;$i--){
  $item=$Changes[$i]
  try{Assert-StarSketchPlainPath $item.target;if((Test-Path -LiteralPath $item.target) -and (Get-StarSketchHash $item.target) -notin @($item.acceptedHashes)){throw '[SS-INSTALL-025] File changed during rollback'};if($item.backup){[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($item.target)) | Out-Null;[IO.File]::Copy($item.backup,$item.target,$true)}elseif(Test-Path -LiteralPath $item.target){[IO.File]::Delete($item.target)}}catch{$errors.Add($item.target)}
 }
 return @($errors.ToArray())
}
function Assert-StarSketchNoLoaderConflict([string]$Root){
 if((Test-Path -LiteralPath (Join-Path $Root 'StarSketch-ML-Backup')) -or
    (Test-Path -LiteralPath (Join-Path $Root $script:PluginPath))){
  throw '[SS-INSTALL-041] 检测到独立测试版或未登记的兼容版。请先用原工具恢复普通版，避免双重加载。'
 }
}
function Get-StarSketchLoaderStatus([string]$Root,$State,[bool]$CheckLoad){
 Assert-StarSketchOwnedFiles $Root $State
 $plugin=Get-StarSketchTarget $Root $script:PluginPath
 $loader=Get-StarSketchTarget $Root 'winmm.dll'
 $ready=$false
 $message="已安装 StarSketch $($State.version) 兼容版（Mod Loader）。"
 if(Test-Path -LiteralPath (Join-Path $Root 'dxgi.dll')){$message+='[SS-INSTALL-041] 发现同目录 dxgi.dll，兼容版将停止加载。请先检查冲突。'}
 elseif(!(Test-Path -LiteralPath $loader) -or (Get-StarSketchHash $loader) -ne $script:LoaderHash){
  $message+='[SS-INSTALL-042] 加载器缺失或不是已验证的版本。请恢复普通版或重新导入加载器。'
 }elseif(!(Test-Path -LiteralPath $plugin) -or !(Test-Path -LiteralPath (Get-StarSketchTarget $Root 'StarSketch-assets/NotoSerifSC.ttf'))){
  $message+='[SS-LOAD-001] 兼容版组件不全，请退出游戏后点击「安装 / 更新」修复。'
 }else{
  $ready=$true
  if($CheckLoad){
   $snap=Get-StarSketchDxgiSnapshot (Join-Path $Root 'sinking_star.exe')
   if($snap.state -eq 'running'){
    $paths=@($snap.modules | ForEach-Object FileName)
    if($plugin -in $paths -and $loader -in $paths){$message+='已确认本次游戏加载了社区加载器和草稿纸插件。'}
    else{$message+='[SS-LOAD-008] 本次游戏未完整加载兼容版，请查看 ssloader.log 和 StarSketch.log。'}
   }elseif($snap.state -eq 'not_running'){$message+='从 Steam 启动，查看左下角「草稿纸 · ML」。'}
   else{$message+='暂时无法确认本次加载状态，请只保留当前目录的一个实例再检查。'}
  }
 }
 [pscustomobject]@{root=$Root;installed=$true;runtime_files_present=$ready;version=$State.version;update_version=$State.version;installation='loader';display_version=$State.version;compatibility_target=$null;load_report='';message=$message}
}
function Get-StarSketchPluginBytes($Package){
 $p=$Package.loader_plugin
 try{
  $stream=[IO.MemoryStream]::new([Convert]::FromBase64String($p.gzip_base64))
  try{
   $gzip=[IO.Compression.GZipStream]::new($stream,[IO.Compression.CompressionMode]::Decompress)
   try{
    $data=[byte[]]::new([int]$p.size)
    $offset=0
    while($offset -lt $data.Length){
     $n=$gzip.Read($data,$offset,$data.Length-$offset)
     if(!$n){throw 'short'}
     $offset+=$n
    }
    if($gzip.ReadByte() -ne -1){throw 'long'}
    return ,$data
   }finally{$gzip.Dispose()}
  }finally{$stream.Dispose()}
 }catch{throw '[SS-INSTALL-043] 无法读取兼容版组件，请重新完整解压安装器。'}
}
function Read-StarSketchLoaderZip([string]$Archive,$Bundled=$null){
 Add-Type -AssemblyName System.IO.Compression
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $memory=$null
 try{
  if($null -ne $Bundled){
   if($Bundled.Value -isnot [string] -or $Bundled.Value.Length -gt 32768){throw 'invalid embedded ZIP'}
   $bytes=[Convert]::FromBase64String($Bundled.Value)
   $sha=[Security.Cryptography.SHA256]::Create()
   try{$digest=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')}finally{$sha.Dispose()}
   if($digest -ne '415c92f4a568d0d2995d988c7c5a783bd11d9291ed1355d7a80a9fa52a717b06'){throw 'wrong ZIP'}
   $memory=[IO.MemoryStream]::new($bytes,$false)
   $zip=[IO.Compression.ZipArchive]::new($memory,[IO.Compression.ZipArchiveMode]::Read)
  }else{
   Assert-StarSketchPlainPath $Archive
   if((Get-Item -LiteralPath $Archive).Length -gt 8MB){throw 'oversized'}
   $zip=[IO.Compression.ZipFile]::OpenRead($Archive)
  }
  try{
   $items=@($zip.Entries | Where-Object FullName -ieq 'winmm.dll')
   if($items.Count -ne 1 -or $items[0].Length -ne 49664){throw 'invalid entry'}
   $reader=[IO.BinaryReader]::new($items[0].Open())
   try{$data=$reader.ReadBytes(49665)}finally{$reader.Dispose()}
   $sha=[Security.Cryptography.SHA256]::Create()
   try{$hash=[BitConverter]::ToString($sha.ComputeHash($data)).Replace('-','').ToLowerInvariant()}finally{$sha.Dispose()}
   if($hash -cne $script:LoaderHash){throw 'wrong loader'}
   return ,$data
  }finally{$zip.Dispose()}
 }catch{
  if($null -ne $Bundled){throw '[SS-INSTALL-042] 内置 Mod Loader 校验失败，请重新解压完整安装包。未修改游戏文件。'}
  throw '[SS-INSTALL-042] 请选择 Nexus Mods 的 DLL Mod Loader v1.0.1 原始 ZIP。加载器校验未通过，未安装。'
 }finally{if($memory){$memory.Dispose()}}
}
function Test-StarSketchOtherMods([string]$Root){
 $folder=Join-Path $Root 'ssmods'
 Assert-StarSketchPlainPath $folder
 if(!(Test-Path -LiteralPath $folder)){return $false}
 foreach($entry in Get-ChildItem -Force -LiteralPath $folder){
  if($entry.Attributes -band [IO.FileAttributes]::ReparsePoint){return $true}
  if($entry.PSIsContainer){
   foreach($child in Get-ChildItem -Force -LiteralPath $entry.FullName){
    if(($child.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $child.Extension -ieq '.dll'){return $true}
   }
  }elseif($entry.Extension -ieq '.dll' -and $entry.Name -ine 'StarSketch.dll'){return $true}
 }
 return $false
}
function Get-StarSketchModeIdentity([string]$Root){
 $fingerprint=foreach($leaf in @('sinking_star.exe',$script:StateName,'dxgi.dll','winmm.dll',$script:PluginPath,'StarSketch-assets/NotoSerifSC.ttf')){
  $path=Join-Path $Root $leaf
  Assert-StarSketchPlainPath $path
  if(Test-Path -LiteralPath $path){Get-StarSketchHash $path}else{'-'}
 }
 return $fingerprint -join '/'
}
function Assert-StarSketchModePlan($Plan,[string]$Root,[string]$PackageHash){
 if($Plan.root -ine $Root -or $Plan.packageHash -cne $PackageHash -or $Plan.identity -cne (Get-StarSketchModeIdentity $Root)){
  throw '[SS-INSTALL-044] 目录、安装包或游戏文件已变化。请重新检查后确认。'
 }
}
function Invoke-StarSketchModeChange([string]$GameDirectory,[string]$Bundle,[scriptblock]$Confirm,[scriptblock]$PickLoader,[string]$InstallerZip){
 # Standalone management uses a matching full bundle for switching. Extract
 # only the existing updater's allowlist. Never execute scripts from the ZIP.
 if($InstallerZip){
  $temp=New-StarSketchTransaction ([IO.Path]::GetTempPath().TrimEnd('\'))
  try{
   Expand-StarSketchUpdate $InstallerZip $temp
   foreach($file in $script:ManagerFiles){
    $relative=if($file -eq 'StarSketch-package.json'){"payload\$file"}else{$file}
    if((Get-StarSketchHash (Join-Path $Bundle $file)) -ne (Get-StarSketchHash (Join-Path $temp $relative))){
     throw '[SS-INSTALL-043] 请提供安装时的同一份完整 ZIP，或直接解压新版并打开安装器。'
    }
   }
   return Invoke-StarSketchModeChange $GameDirectory $temp $Confirm $PickLoader
  }finally{Remove-StarSketchTransaction ([IO.Path]::GetTempPath().TrimEnd('\')) $temp}
 }
 $root=Get-StarSketchGameDirectory $GameDirectory
 $payload=Join-Path $Bundle 'payload'
 $manifest=Join-Path $payload 'StarSketch-package.json'
 $packageHash=Get-StarSketchHash $manifest
 $package=Get-StarSketchPackage $manifest
 if(!$package.PSObject.Properties['loader_plugin']){throw '[SS-INSTALL-043] 请选择支持 Mod Loader 的完整安装包。'}
 $identity=Get-StarSketchModeIdentity $root
 $status=Get-StarSketchStatus $root $package -CheckLoad
 $activate=$status.installation -ne 'loader'
 if(!$status.installed -or ($activate -and !$status.runtime_files_present)){throw '[SS-INSTALL-045] 请先安装或修复普通版，从 Steam 试用后再决定是否切换。'}
 if([version]$status.update_version -gt [version]$package.version){throw '[SS-INSTALL-045] 当前安装比此包新，请使用相同或更新版本的完整包。'}
 $plan=[pscustomobject]@{root=$root;identity=$identity;packageHash=$packageHash;activate=$activate;loaderBytes=$null}
 $cancel=[pscustomobject]@{message='已取消切换，未修改游戏文件。';cancelled=$true}
 $nl=[Environment]::NewLine
 if($activate){
  $why=if($status.compatibility_target){'检测到 SS-LOAD-003，游戏只加载了系统 DXGI。'}else{'没有检测到 SS-LOAD-003。普通版可用时，请选「否」继续使用普通版。'}
  if((& $Confirm '1/3 · 确认普通版故障' "$why$nl${nl}你是否已安装普通版，从 Steam 启动过游戏，并确认草稿纸无法正常使用？") -ne $true){return $cancel}
  if((& $Confirm '2/3 · 确认仍无法使用' "请先保存进度并完全退出游戏。$nl${nl}确认已核对目录、重启游戏后普通版仍然有问题，并愿意改用第三方 Mod Loader 吗？$nl$root$nl${nl}加载器会在启动时加载 ssmods 中的插件，只应使用可信来源的文件。") -ne $true){return $cancel}
  Assert-StarSketchStopped
  $loader=Get-StarSketchTarget $root 'winmm.dll'
  if(Test-Path -LiteralPath $loader){
   if((Get-StarSketchHash $loader) -ne $script:LoaderHash){throw '[SS-INSTALL-042] 当前 winmm.dll 来自其他软件或版本，不能覆盖。'}
   $action='复用已有的 winmm.dll，卸载时保留它。'
  }else{
   if(Test-StarSketchOtherMods $root){throw '[SS-INSTALL-046] ssmods 中已有其他插件或链接。为避免启用未知插件，请先自行检查。'}
   $bundled=$package.PSObject.Properties['local_loader_zip']
   if($bundled){
    $plan.loaderBytes=Read-StarSketchLoaderZip -Bundled $bundled
    $action='自动安装已校验的内置 Mod Loader v1.0.1（winmm.dll）。'
   }else{
    $archive=& $PickLoader
    if(!$archive){return $cancel}
    $plan.loaderBytes=Read-StarSketchLoaderZip $archive
    $action='安装已校验的社区加载器 winmm.dll。'
   }
  }
  if((& $Confirm '3/3 · 删除普通版并启用兼容版' "游戏目录$nl$root$nl${nl}删除普通版 dxgi.dll，安装 ssmods\StarSketch.dll。$nl$action${nl}共用资源和管理器更新至 $($package.version)，保留存档和偏好。以后可恢复普通版。$nl${nl}确认切换吗？") -ne $true){return $cancel}
 }else{
  if((& $Confirm '恢复普通版' "请保存并退出游戏。$nl$root$nl${nl}将移除兼容插件，安装本包的普通版 dxgi.dll。已有或其他 Mod 在用的加载器会保留。确认恢复吗？") -ne $true){return $cancel}
 }
 Invoke-StarSketchInstall $root $payload $Bundle $plan
}
function Install-StarSketch([string]$GameDirectory,[string]$PayloadDirectory,[string]$ManagerDirectory){
 Invoke-StarSketchInstall $GameDirectory $PayloadDirectory $ManagerDirectory
}
function Invoke-StarSketchInstall([string]$GameDirectory,[string]$PayloadDirectory,[string]$ManagerDirectory,$SwitchPlan=$null){
 $root=Get-StarSketchGameDirectory $GameDirectory
 Assert-StarSketchStopped
 $statePath=Get-StarSketchTarget $root $script:StateName
 $originalStateHash=if(Test-Path -LiteralPath $statePath){Get-StarSketchHash $statePath}else{$null}
 $package=Get-StarSketchPackage (Join-Path $PayloadDirectory 'StarSketch-package.json')
 $state=Read-StarSketchState $root $package
 if(!$state){$state=Get-StarSketchLegacyState $root $package}
 $wasLoader=$state -and $state.schema -eq 2
 $useLoader=$wasLoader
 if(!$wasLoader){Assert-StarSketchNoLoaderConflict $root}
 if($SwitchPlan){
  Assert-StarSketchModePlan $SwitchPlan $root (Get-StarSketchHash (Join-Path $PayloadDirectory 'StarSketch-package.json'))
  $useLoader=$SwitchPlan.activate
  if(!$state -or $useLoader -eq $wasLoader){throw '[SS-INSTALL-044] 安装状态已变化，请重新确认。'}
 }
 if($wasLoader -and (Test-Path -LiteralPath (Join-Path $root 'dxgi.dll'))){throw '[SS-INSTALL-041] 存在额外的 dxgi.dll，已停止以免覆盖其他文件。'}
 # Compare against both the receipt and the verified destination below. A
 # cancelled upgrade can leave exact new files beside the previous receipt.
 $registeredHashes=@{}
 if($state){foreach($entry in $state.files){$registeredHashes[$entry.path]=$entry.sha256}}
 # Interrupted installs can leave official assets and manager scripts without a receipt.
 $repairHashes=@{}
 $repairFiles=$package.PSObject.Properties['known_repair_files']
 if(!$originalStateHash -and $repairFiles){
  foreach($entry in $repairFiles.Value.PSObject.Properties){$repairHashes[$entry.Name]=$entry.Value}
 }
 $plan=[Collections.Generic.List[object]]::new()
 foreach($item in @($package.files)){
  $source=Join-Path $PayloadDirectory $item.path
  Assert-StarSketchPlainPath $source
  if(!(Test-Path -LiteralPath $source -PathType Leaf) -or (Get-StarSketchHash $source) -ne $item.sha256){throw "[SS-INSTALL-026] 安装包文件缺失或损坏，请重新完整解压：$($item.path)"}
  if($useLoader -and $item.path -eq 'dxgi.dll'){continue}
  $plan.Add([pscustomobject]@{path=$script:PayloadMap[$item.path];source=$source;sha256=$item.sha256})
 }
 $retire=@()
 $keepLoader=$false
 if($useLoader){
  if(!$package.PSObject.Properties['loader_plugin']){throw '[SS-INSTALL-043] 此包不支持兼容版，已保留原安装。'}
  $loaderPath=Get-StarSketchTarget $root 'winmm.dll'
  Assert-StarSketchPlainPath (Join-Path $root 'ssloader.log')
  $loaderPresent=Test-Path -LiteralPath $loaderPath
  if($loaderPresent -and (Get-StarSketchHash $loaderPath) -ne $script:LoaderHash){throw '[SS-INSTALL-042] 检测到不同的 winmm.dll，不会覆盖。'}
  if(!$wasLoader){$retire=@('dxgi.dll')}
  $plan.Add([pscustomobject]@{path=$script:PluginPath;bytes=(Get-StarSketchPluginBytes $package);sha256=$package.loader_plugin.sha256})
  if(!$loaderPresent){
   $loaderBytes=if($SwitchPlan){,$SwitchPlan.loaderBytes}
   elseif($wasLoader -and $registeredHashes.ContainsKey('winmm.dll') -and $package.PSObject.Properties['local_loader_zip']){
    # Repair only a loader previously installed and owned by this manager.
    ,(Read-StarSketchLoaderZip -Bundled $package.PSObject.Properties['local_loader_zip'])
   }
   if(!$loaderBytes){throw '[SS-INSTALL-042] 缺少加载器，请恢复普通版后重新切换到兼容版。'}
   if(Test-StarSketchOtherMods $root){throw '[SS-INSTALL-046] 发现其他插件或链接，已停止。'}
   $plan.Add([pscustomobject]@{path='winmm.dll';bytes=$loaderBytes;sha256=$script:LoaderHash})
  }elseif($registeredHashes.ContainsKey('winmm.dll')){
   $plan.Add([pscustomobject]@{path='winmm.dll';source=$loaderPath;sha256=$script:LoaderHash})
  }
 }elseif($wasLoader){
  $keepLoader=!$registeredHashes.ContainsKey('winmm.dll') -or (Test-StarSketchOtherMods $root)
  $retire=@($script:PluginPath)
  if(!$keepLoader){$retire+='winmm.dll'}
 }
 foreach($name in $script:ManagerFiles){
  $source=if($name -eq 'StarSketch-package.json'){Join-Path $PayloadDirectory $name}else{Join-Path $ManagerDirectory $name}
  Assert-StarSketchPlainPath $source
  if(!(Test-Path -LiteralPath $source -PathType Leaf)){throw "[SS-INSTALL-027] 缺少安装管理器文件：$name"}
  $plan.Add([pscustomobject]@{path="$script:ManagerName/$name";source=$source;sha256=(Get-StarSketchHash $source)})
 }
 foreach($item in $plan){
  $target=Get-StarSketchTarget $root $item.path
  $item | Add-Member -NotePropertyName previousHash -NotePropertyValue $null
  if(Test-Path -LiteralPath $target){
   $current=Get-StarSketchHash $target
   $item.previousHash=$current
   if($current -eq $item.sha256){continue}
   if($registeredHashes.ContainsKey($item.path)){
    if($current -ne $registeredHashes[$item.path]){throw "[SS-INSTALL-022] 已安装的文件被修改，未改动任何文件：$($item.path)"}
   }elseif($current -notin $repairHashes[$item.path]){throw "[SS-INSTALL-028] 目标位置已有其他内容，未覆盖：$($item.path)"}
  }
 }
 $txn=New-StarSketchTransaction $root
 $changes=[Collections.Generic.List[object]]::new();$created=[Collections.Generic.List[string]]::new();$keep=$false
 try{
  # Keep identical files in both verification passes without replacing them.
  $jobs=[Collections.Generic.List[object]]::new();$number=0
  foreach($item in $plan){
   $staged=Join-Path $txn ('new-'+$number)
   if($item.previousHash -ne $item.sha256){
    if($item.PSObject.Properties['bytes']){[IO.File]::WriteAllBytes($staged,$item.bytes)}
    else{[IO.File]::Copy($item.source,$staged)}
    if((Get-StarSketchHash $staged) -ne $item.sha256){throw '[SS-INSTALL-029] 暂存文件校验失败。'}
   }
   $jobs.Add([pscustomobject]@{path=$item.path;staged=$staged;sha256=$item.sha256;previousHash=$item.previousHash});$number++
  }
  $record=[ordered]@{product=$script:Product;schema=1;version=$package.version;files=@($plan | ForEach-Object{[ordered]@{path=$_.path;sha256=$_.sha256}})}
  if($useLoader){$record.schema=2;$record.mode='loader'}
  $stateStage=Join-Path $txn 'new-state'
  [IO.File]::WriteAllText($stateStage,($record | ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
  $jobs.Add([pscustomobject]@{path=$script:StateName;staged=$stateStage;sha256=(Get-StarSketchHash $stateStage);previousHash=$originalStateHash})
  Assert-StarSketchStopped
  if($SwitchPlan){Assert-StarSketchModePlan $SwitchPlan $root (Get-StarSketchHash (Join-Path $PayloadDirectory 'StarSketch-package.json'))}
  if($useLoader -and !$loaderPresent -and (Test-StarSketchOtherMods $root)){throw '[SS-INSTALL-046] 其他插件发生变化。'}
  foreach($name in $retire){
   $target=Get-StarSketchTarget $root $name
   if(!(Test-Path -LiteralPath $target)){
    if($name -eq 'dxgi.dll'){throw '[SS-INSTALL-030] 普通版在操作期间发生变化。'}
    continue
   }
   if((Get-StarSketchHash $target) -ne $registeredHashes[$name]){throw "[SS-INSTALL-030] 即将移除的文件已变化 $name"}
   if($name -eq 'winmm.dll' -and (Test-StarSketchOtherMods $root)){throw '[SS-INSTALL-046] 已有其他插件使用加载器。'}
   $saved=Join-Path $txn ('retired-'+$changes.Count)
   Move-StarSketchFile $target $saved
   $changes.Add([pscustomobject]@{target=$target;backup=$saved;acceptedHashes=@($registeredHashes[$name])})
  }
  foreach($job in $jobs){
   $target=Ensure-StarSketchParent $root $job.path $created
   $currentHash=if(Test-Path -LiteralPath $target){Get-StarSketchHash $target}else{$null}
   if($currentHash -ne $job.previousHash){throw "[SS-INSTALL-030] 目标文件在操作期间发生变化，已停止：$($job.path)"}
   if($currentHash -eq $job.sha256){continue}
   $backup=$null
   if(Test-Path -LiteralPath $target){$backup=Join-Path $txn ('old-'+$changes.Count);[IO.File]::Copy($target,$backup)}
   $changes.Add([pscustomobject]@{target=$target;backup=$backup;acceptedHashes=@($job.sha256,$job.previousHash)})
   Commit-StarSketchFile $job.staged $target
  }
  if($useLoader){
   if((Test-Path -LiteralPath (Join-Path $root 'dxgi.dll')) -or (Get-StarSketchHash $loaderPath) -ne $script:LoaderHash){throw '[SS-INSTALL-041] 入口检查失败，已取消切换。'}
  }elseif($wasLoader -and (Test-Path -LiteralPath (Join-Path $root $script:PluginPath))){throw '[SS-INSTALL-041] 兼容版入口仍然存在。'}
  foreach($job in $jobs){
   $target=Get-StarSketchTarget $root $job.path
   if(!(Test-Path -LiteralPath $target -PathType Leaf) -or (Get-StarSketchHash $target) -ne $job.sha256){
    throw "[SS-INSTALL-039] 写入后文件缺失或校验不符：$($job.path)"
   }
  }
 }catch{
  $failure=$_.Exception.Message;$restore=@(Restore-StarSketchChanges $changes)
  # Decide backup retention before any optional cleanup can throw. A second
  # failure must never erase the only remaining copy of an installed file.
  $keep=$restore.Count -gt 0
  for($i=$created.Count-1;$i -ge 0;$i--){
   try{Assert-StarSketchPlainPath $created[$i];if((Test-Path -LiteralPath $created[$i]) -and @(Get-ChildItem -LiteralPath $created[$i] -Force).Count -eq 0){[IO.Directory]::Delete($created[$i])}}
   catch{Write-Warning "[SS-INSTALL-038] 回滚后的空目录未能清理，已保留：$($created[$i])。原因：$($_.Exception.Message)"}
  }
  if($restore.Count){throw "[SS-INSTALL-031] 安装未完成，部分文件无法还原。备份已保留在 $txn。请退出游戏后检查。原错误：$failure"}
  throw "[SS-INSTALL-032] 安装未完成，已还原本次改动。原因：$failure"
 }finally{if(!$keep){try{Remove-StarSketchTransaction $root $txn}catch{Write-Warning "[SS-INSTALL-036] 临时备份保留在 $txn。原因：$($_.Exception.Message)"}}}
 if($useLoader){
  return [pscustomobject]@{version=$package.version;root=$root;installation='loader';message="StarSketch $($package.version) 兼容版已安装并校验，普通版 dxgi.dll 已移除。请从 Steam 启动，查看「草稿纸 · ML」，按 E 打开。"}
 }
 if($wasLoader){
  $note=if($keepLoader){'已保留外部或共享加载器。'}else{''}
  return [pscustomobject]@{version=$package.version;root=$root;installation='managed';message="已恢复 StarSketch $($package.version) 普通版，兼容插件已移除。$note"}
 }
 return [pscustomobject]@{version=$package.version;root=$root;message="StarSketch $($package.version) 的文件已安装并通过校验。照常启动游戏，按 E 打开草稿纸。`r`n若左下角没有提示，请保持游戏运行，在这里点击「检查目录」查看加载状态。`r`n以后可从游戏目录的 StarSketch-Manager 文件夹打开管理工具。"}
}
function Uninstall-StarSketch([string]$GameDirectory,$Package){
 $root=Get-StarSketchGameDirectory $GameDirectory
 Assert-StarSketchStopped
 $statePath=Get-StarSketchTarget $root $script:StateName
 $originalStateHash=if(Test-Path -LiteralPath $statePath){Get-StarSketchHash $statePath}else{$null}
 $state=Read-StarSketchState $root $Package
 if(!$state){$state=Get-StarSketchLegacyState $root $Package}
 if(!$state){throw '[SS-INSTALL-033] 该目录没有可确认的 StarSketch 安装。'}
 Assert-StarSketchOwnedFiles $root $state
 $removedVersion=if($state.version -eq 'manual'){Get-StarSketchLegacyVersion $state $Package}else{$state.version}
 $removedLabel=if($removedVersion -eq '0.0.0'){'StarSketch'}else{"StarSketch $removedVersion"}
 $txn=New-StarSketchTransaction $root;$changes=[Collections.Generic.List[object]]::new();$keep=$false
 try{
  Assert-StarSketchStopped
  $paths=@($state.files)
  if($state.schema -eq 2 -and (Test-StarSketchOtherMods $root)){
   $paths=@($paths | Where-Object path -ne 'winmm.dll')
   Write-Warning 'ssmods 中还有其他内容，已保留共享加载器。'
  }
  if($originalStateHash){$paths+= [pscustomobject]@{path=$script:StateName;sha256=$originalStateHash}}
  foreach($item in $paths){
   $target=Get-StarSketchTarget $root $item.path
   if(!(Test-Path -LiteralPath $target)){continue}
   if($item.sha256 -and (Get-StarSketchHash $target) -ne $item.sha256){throw "[SS-INSTALL-030] 文件在操作前发生变化：$($item.path)"}
   $backup=Join-Path $txn ('removed-'+$changes.Count)
   Move-StarSketchFile $target $backup
   $changes.Add([pscustomobject]@{target=$target;backup=$backup;acceptedHashes=@($item.sha256)})
  }
 }catch{
  $failure=$_.Exception.Message;$restore=@(Restore-StarSketchChanges $changes)
  if($restore.Count){$keep=$true;throw "[SS-INSTALL-034] 卸载未完成，部分文件无法还原。备份已保留在 $txn。原错误：$failure"}
  throw "[SS-INSTALL-035] 卸载未完成，已还原本次改动。原因：$failure"
 }finally{if(!$keep){try{Remove-StarSketchTransaction $root $txn}catch{Write-Warning "[SS-INSTALL-036] 临时备份保留在 $txn。原因：$($_.Exception.Message)"}}}
 foreach($relative in @('StarSketch-assets/licenses','StarSketch-assets',$script:ManagerName)){
  $path=[IO.Path]::GetFullPath((Join-Path $root $relative));Assert-StarSketchPlainPath $path
  if((Test-Path -LiteralPath $path -PathType Container) -and @(Get-ChildItem -LiteralPath $path -Force).Count -eq 0){[IO.Directory]::Delete($path)}
 }
 return [pscustomobject]@{root=$root;version=$removedVersion;message="$removedLabel 已卸载。游戏文件、存档及其他文件保留。手动复制的旧说明或许可证可能仍在目录中。"}
}
# Online updates use the same owned-file transaction as local installs. Downloaded
# scripts are installed as data; this running manager never executes their code.
$script:ReleaseApi='https://api.github.com/repos/ResidualNight/order-of-the-sinking-star-sketchpad/releases?per_page=100'
$script:ReleaseRoot='https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases'
$script:ReleaseFeed=$script:ReleaseRoot+'.atom'
function Assert-StarSketchUpdateUri([string]$Address,[switch]$Redirect){
 $uri=$null
 if(![Uri]::TryCreate($Address,[UriKind]::Absolute,[ref]$uri) -or $uri.Scheme -ne 'https' -or $uri.Port -ne 443 -or $uri.UserInfo){throw '[SS-UPDATE-004] 更新地址不属于项目官方 HTTPS 下载源。'}
 $official=$Address -ceq $script:ReleaseApi -or $Address -ceq $script:ReleaseFeed -or $Address -cmatch '^https://github\.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases/download/v[0-9]+\.[0-9]+\.[0-9]+(-test)?/StarSketch-[0-9]+\.[0-9]+\.[0-9]+-installer(\.zip|-manifest\.json)$'
 if(!$official -and !($Redirect -and $uri.Host -in @('release-assets.githubusercontent.com','objects.githubusercontent.com'))){throw '[SS-UPDATE-004] 更新地址不属于项目官方 HTTPS 下载源。'}
}
function Format-StarSketchHttpFailure([string]$Address,[int]$Status,$Headers,[string]$Reason){
 $hostName=([Uri]$Address).Host
 if($Status -eq 429 -or ($Status -eq 403 -and $Headers['X-RateLimit-Remaining'] -eq '0')){
  $wait='请稍后重试。';$reset=0L
  if([long]::TryParse($Headers['X-RateLimit-Reset'],[ref]$reset)){
   try{$time=([datetime]'1970-01-01Z').ToUniversalTime().AddSeconds($reset).ToLocalTime();$wait="请在 $($time.ToString('yyyy-MM-dd HH:mm:ss'))（本机时间）后重试。"}catch{}
  }
  return "[SS-UPDATE-013] GitHub 请求额度已用尽或触发限流（$hostName，HTTP $Status）。$wait 浏览器能打开 GitHub 网页不代表 API 仍有额度；也可从项目发布页完整下载安装包。"
 }
 if($Status -eq 403){return "[SS-UPDATE-014] GitHub 请求被拒绝（$hostName，HTTP 403），未确认是额度耗尽。请检查代理对该域名的规则，或从项目发布页完整下载安装包。"}
 $detail=if($Status){"HTTP $Status"}else{$Reason}
 return "[SS-UPDATE-001] 无法连接 GitHub 或下载更新（$hostName）。请检查网络及代理、稍后重试；也可从项目发布页完整下载安装包。原因：$detail"
}
function New-StarSketchHttpRequest([string]$Address){[Net.HttpWebRequest]::Create($Address)}
function Read-StarSketchHttp([string]$Address,[long]$Limit,[string]$Destination,[switch]$Head){
 Assert-StarSketchUpdateUri $Address
 $response=$null;$input=$null;$output=$null
 try{
  [Net.ServicePointManager]::SecurityProtocol=[Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
  $request=New-StarSketchHttpRequest $Address;$request.UserAgent='StarSketch-Updater/1.0';$request.Accept=if($Address -ceq $script:ReleaseApi){'application/vnd.github+json'}else{'*/*'};$request.Timeout=15000;$request.ReadWriteTimeout=15000;$request.MaximumAutomaticRedirections=5
  if($Head){$request.Method='HEAD'}
  $response=$request.GetResponse();Assert-StarSketchUpdateUri $response.ResponseUri.AbsoluteUri -Redirect
  if($response.ContentLength -gt $Limit){throw '[SS-UPDATE-011] 更新下载大小超过允许范围，已停止。'}
  if($Head){return $response.ContentLength}
  $input=$response.GetResponseStream()
  if($Destination){Assert-StarSketchPlainPath $Destination;$output=[IO.File]::Open($Destination,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)}else{$output=[IO.MemoryStream]::new()}
  $buffer=New-Object byte[] 65536;$total=0L;$deadline=[DateTime]::UtcNow.AddMinutes(2)
  while(($count=$input.Read($buffer,0,$buffer.Length)) -gt 0){
   $total+=$count;if($total -gt $Limit){throw '[SS-UPDATE-011] 更新下载大小超过允许范围，已停止。'}
   if([DateTime]::UtcNow -gt $deadline){throw '[SS-UPDATE-001] GitHub 下载超时，请稍后重试。'}
   $output.Write($buffer,0,$count)
  }
  if(!$Destination){return [Text.Encoding]::UTF8.GetString($output.ToArray())}
 }catch{
  if($_.Exception.Message -match '^\[SS-'){throw}
  $cause=$_.Exception;$status=0;$headers=@{}
  while($cause){
   if($cause -is [Net.WebException] -and $cause.Response){$response=$cause.Response;$status=[int]$response.StatusCode;$headers=$response.Headers;break}
   $cause=$cause.InnerException
  }
  throw (Format-StarSketchHttpFailure $Address $status $headers $_.Exception.Message)
 }finally{if($output){$output.Dispose()};if($input){$input.Dispose()};if($response){$response.Dispose()}}
}
function Get-StarSketchFeedReleases{
 $reader=$null;$text=$null
 try{
  $body=Read-StarSketchHttp $script:ReleaseFeed 4MB
  $settings=[Xml.XmlReaderSettings]::new();$settings.DtdProcessing=[Xml.DtdProcessing]::Prohibit;$settings.XmlResolver=$null
  $text=[IO.StringReader]::new($body);$reader=[Xml.XmlReader]::Create($text,$settings)
  $document=[Xml.XmlDocument]::new();$document.XmlResolver=$null;$document.Load($reader)
  $ns=[Xml.XmlNamespaceManager]::new($document.NameTable);$ns.AddNamespace('a','http://www.w3.org/2005/Atom')
  $entries=$document.SelectNodes('/a:feed/a:entry',$ns)
  if(!$entries.Count){throw '[SS-UPDATE-002] GitHub 发布订阅未包含可识别的版本。'}
  foreach($entry in $entries){
   $links=$entry.SelectNodes('a:link[@rel="alternate"]',$ns)
   if($links.Count -ne 1){throw '[SS-UPDATE-002] GitHub 发布订阅的版本链接无效。'}
   $link=$links[0].GetAttribute('href')
   if(!$link.StartsWith($script:ReleaseRoot+'/tag/',[StringComparison]::Ordinal)){throw '[SS-UPDATE-004] 发布订阅包含非本项目的版本地址。'}
   $tag=$link.Substring(($script:ReleaseRoot+'/tag/').Length)
   if($tag -cnotmatch '^v[0-9]+\.[0-9]+\.[0-9]+(-test)?$'){continue}
   [pscustomobject]@{draft=$false;prerelease=$tag.EndsWith('-test');tag_name=$tag;assets=@()}
  }
 }catch{if($_.Exception.Message -match '^\[SS-'){throw};throw '[SS-UPDATE-002] GitHub 发布订阅无法解析，请稍后重试。'}
 finally{if($reader){$reader.Dispose()};if($text){$text.Dispose()}}
}
function Get-StarSketchReleaseAsset($Release,[string]$Name,[long]$Limit){
 if(!$Release -or !$Release.PSObject.Properties['assets']){throw '[SS-UPDATE-002] GitHub 发布文件信息无效。'}
 $matches=@($Release.assets | Where-Object { $_.name -ceq $Name })
 if($matches.Count -ne 1){throw "[SS-UPDATE-003] 新版缺少唯一的更新文件：$Name。请稍后重试。"}
 $asset=$matches[0];$expected="$script:ReleaseRoot/download/$($Release.tag_name)/$Name"
 foreach($field in @('browser_download_url','state','size')){if(!$asset.PSObject.Properties[$field]){throw '[SS-UPDATE-002] GitHub 发布文件信息不完整。'}}
 if($asset.browser_download_url -cne $expected){throw '[SS-UPDATE-004] 更新文件下载地址与项目发布记录不一致。'}
 Assert-StarSketchUpdateUri $asset.browser_download_url
 if($asset.state -ne 'uploaded' -or $asset.size -lt 1 -or $asset.size -gt $Limit){throw '[SS-UPDATE-011] 更新文件大小或上传状态无效。'}
 $digest=$asset.PSObject.Properties['digest']
 if($digest -and $digest.Value -and $digest.Value -cnotmatch '^sha256:[0-9a-f]{64}$'){throw '[SS-UPDATE-002] GitHub 更新文件校验信息无效。'}
 return $asset
}
function Get-StarSketchUpdate([string]$CurrentVersion){
 if($CurrentVersion -notmatch '^\d+\.\d+\.\d+$'){throw '[SS-UPDATE-002] 当前版本号无效，无法检查更新。'}
 try{$current=[version]$CurrentVersion}catch{throw '[SS-UPDATE-002] 当前版本号无效，无法检查更新。'}
 $fromFeed=$false
 try{$decoded=(Read-StarSketchHttp $script:ReleaseApi 4MB) | ConvertFrom-Json;$releases=@($decoded)}catch{
  if($_.Exception.Message -match '^\[SS-UPDATE-(001|013|014)\]'){
   $apiFailure=$_.Exception.Message
   try{$releases=@(Get-StarSketchFeedReleases);$fromFeed=$true}catch{throw "$($_.Exception.Message)`r`nAPI 检查原因：$apiFailure"}
  }elseif($_.Exception.Message -match '^\[SS-'){throw}else{throw '[SS-UPDATE-002] GitHub 发布信息无法解析，请稍后重试。'}
 }
 $choices=@(foreach($release in $releases){
  foreach($field in @('draft','tag_name','prerelease')){if(!$release -or !$release.PSObject.Properties[$field]){throw '[SS-UPDATE-002] GitHub 发布信息不完整，请稍后重试。'}}
  if($release.draft -or $release.tag_name -cnotmatch '^v(\d+\.\d+\.\d+)(-test)?$'){continue}
  $version=$Matches[1]
  try{$number=[version]$version}catch{continue}
  [pscustomobject]@{number=$number;release=$release;version=$version;stable=!$release.prerelease}
 })
 if(!$choices.Count){throw '[SS-UPDATE-002] GitHub 未返回可识别的发布版本。'}
 $latest=$choices | Sort-Object -Property @{Expression='number';Descending=$true},@{Expression='stable';Descending=$true} | Select-Object -First 1
 if($latest.number -le $current){return [pscustomobject]@{available=$false;current_version=$CurrentVersion;version=$latest.version;message="当前已是最新版本（$CurrentVersion），无需更新。"}}
 if($fromFeed){
  # The public Atom feed includes test releases without consuming REST quota.
  # HEAD confirms official assets and size; the existing receipt, ZIP, DLL and
  # payload checks still run before installation. API digests remain optional.
  $latest.release.assets=@(foreach($item in @(@{name="StarSketch-$($latest.version)-installer.zip";limit=128MB},@{name="StarSketch-$($latest.version)-installer-manifest.json";limit=64KB})){
   $url="$script:ReleaseRoot/download/$($latest.release.tag_name)/$($item.name)"
   $size=Read-StarSketchHttp $url $item.limit -Head
   [pscustomobject]@{name=$item.name;browser_download_url=$url;state='uploaded';size=$size}
  })
 }
 $archive=Get-StarSketchReleaseAsset $latest.release ("StarSketch-$($latest.version)-installer.zip") 128MB
 $receipt=Get-StarSketchReleaseAsset $latest.release ("StarSketch-$($latest.version)-installer-manifest.json") 64KB
 return [pscustomobject]@{available=$true;current_version=$CurrentVersion;version=$latest.version;tag=$latest.release.tag_name;release_url="$script:ReleaseRoot/tag/$($latest.release.tag_name)";archive=$archive;receipt=$receipt;message="发现新版 $($latest.version)（当前 $CurrentVersion）。"}
}
function Expand-StarSketchUpdate([string]$Archive,[string]$Destination){
 Add-Type -AssemblyName System.IO.Compression
 Add-Type -AssemblyName System.IO.Compression.FileSystem
 $expected=@('StarSketch-Setup.ps1','StarSketch.Installer.psm1','StarSketch-安装卸载.cmd','StarSketch-安装卸载.exe','安装说明.txt')+@($script:PayloadMap.Keys | ForEach-Object{"payload/$_"})+@('payload/StarSketch-package.json')
 $zip=[IO.Compression.ZipFile]::OpenRead($Archive)
 try{
  if($zip.Entries.Count -ne $expected.Count){throw '[SS-UPDATE-007] 更新包文件布局无效，未安装。'}
  $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase);$total=0L
  foreach($entry in $zip.Entries){
   $total+=$entry.Length
   if($entry.FullName -cnotin $expected -or !$seen.Add($entry.FullName) -or $entry.Length -gt 50MB -or $total -gt 128MB -or ($entry.ExternalAttributes -band 1024) -or (($entry.ExternalAttributes -shr 16) -band 0xf000) -eq 0xa000){throw '[SS-UPDATE-007] 更新包含未知路径、重复文件、链接或过大文件，未安装。'}
  }
  foreach($entry in $zip.Entries){
   $target=Join-Path $Destination $entry.FullName;Assert-StarSketchPlainPath $target
   [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($target)) | Out-Null
   [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$target,$false)
  }
 }finally{$zip.Dispose()}
}
function Install-StarSketchUpdate([string]$GameDirectory,$Update){
 $root=Get-StarSketchGameDirectory $GameDirectory;Assert-StarSketchStopped
 if(!$Update.available -or $Update.version -notmatch '^\d+\.\d+\.\d+$' -or $Update.tag -cnotmatch ('^v'+[regex]::Escape($Update.version)+'(-test)?$')){throw '[SS-UPDATE-002] 更新版本信息无效，请重新检查更新。'}
 $release=[pscustomobject]@{tag_name=$Update.tag;assets=@($Update.archive,$Update.receipt)}
 $asset=Get-StarSketchReleaseAsset $release ("StarSketch-$($Update.version)-installer.zip") 128MB
 $receiptAsset=Get-StarSketchReleaseAsset $release ("StarSketch-$($Update.version)-installer-manifest.json") 64KB
 $stage=New-StarSketchTransaction $root
 try{
  Write-Progress -Activity '更新草稿纸' -Status '下载并校验更新清单'
  $receiptPath=Join-Path $stage 'receipt.json';Read-StarSketchHttp $receiptAsset.browser_download_url 64KB $receiptPath
  $digest=$receiptAsset.PSObject.Properties['digest'];if($digest -and $digest.Value -and ('sha256:'+(Get-StarSketchHash $receiptPath)) -cne $digest.Value){throw '[SS-UPDATE-005] 更新清单与 GitHub 校验值不一致。'}
  try{$receipt=Get-Content -LiteralPath $receiptPath -Raw -Encoding UTF8 | ConvertFrom-Json}catch{throw '[SS-UPDATE-005] 更新清单无法解析。'}
  foreach($field in @('version','archive','archive_sha256','dll_sha256')){if(!$receipt -or !$receipt.PSObject.Properties[$field]){throw '[SS-UPDATE-005] 更新清单缺少必要信息。'}}
  if($receipt.version -cne $Update.version -or $receipt.archive -cne $asset.name -or $receipt.archive_sha256 -cnotmatch '^[0-9a-f]{64}$' -or $receipt.dll_sha256 -cnotmatch '^[0-9a-f]{64}$'){throw '[SS-UPDATE-005] 更新清单的版本、文件名或校验值无效。'}
  $digest=$asset.PSObject.Properties['digest'];if($digest -and $digest.Value -and $digest.Value -cne ('sha256:'+$receipt.archive_sha256)){throw '[SS-UPDATE-005] 更新清单与 GitHub 安装包校验值不一致。'}
  Write-Progress -Activity '更新草稿纸' -Status '下载安装包并校验完整性'
  $archive=Join-Path $stage 'update.zip';Read-StarSketchHttp $asset.browser_download_url 128MB $archive
  if((Get-StarSketchHash $archive) -cne $receipt.archive_sha256){throw '[SS-UPDATE-006] 更新包 SHA256 校验失败，未改动原安装。'}
  $bundle=Join-Path $stage 'bundle';Expand-StarSketchUpdate $archive $bundle
  $payload=Join-Path $bundle 'payload';$package=Get-StarSketchPackage (Join-Path $payload 'StarSketch-package.json')
  $dll=@($package.files | Where-Object path -eq 'dxgi.dll')[0]
  if($package.version -cne $Update.version -or $dll.sha256 -cne $receipt.dll_sha256){throw '[SS-UPDATE-008] 更新包版本或 DLL 身份与清单不一致。'}
  Write-Progress -Activity '更新草稿纸' -Status '校验安装归属并更新，失败时自动还原'
  # Recheck the selected installation immediately before the transaction. The
  # game might have started, or another manager might already have updated it.
  Assert-StarSketchStopped
  $state=Read-StarSketchState $root $package
  if($state -and [version]$state.version -ge [version]$package.version){Assert-StarSketchOwnedFiles $root $state;return [pscustomobject]@{version=$state.version;root=$root;message="当前已安装 $($state.version)，无需覆盖。"}}
  $result=Install-StarSketch $root $payload $bundle
  if($result.PSObject.Properties['installation'] -and $result.installation -eq 'loader'){return $result}
  return [pscustomobject]@{version=$result.version;root=$root;message="已更新到 StarSketch $($result.version)。照常启动游戏，按 E 打开草稿纸。`r`n若左下角没有提示，请保持游戏运行，在这里点击「检查目录」查看加载状态。`r`n管理入口已同步更新，下次可从游戏目录 StarSketch-Manager 打开。"}
 }catch{if($_.Exception.Message -match '^\[SS-'){throw};throw "[SS-UPDATE-009] 更新未完成。原因：$($_.Exception.Message)"}
 finally{try{Remove-StarSketchTransaction $root $stage}catch{Write-Warning "[SS-UPDATE-012] 下载临时目录保留在 $stage。原因：$($_.Exception.Message)"}}
}
Export-ModuleMember -Function Invoke-StarSketchModeChange,Get-StarSketchPackage,Get-StarSketchStatus,Find-StarSketchRunningGame,Get-StarSketchCompatibilityBundle,Start-StarSketchCompatibility,Install-StarSketch,Uninstall-StarSketch,Format-StarSketchError,Get-StarSketchUpdate,Install-StarSketchUpdate
