[CmdletBinding()]
param([string]$WorkRoot)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
$root=Split-Path -Parent $PSScriptRoot
if(!$WorkRoot){$WorkRoot=Join-Path $root 'work\installer-tests'}
$run=Join-Path $WorkRoot ([guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($run) | Out-Null
$module=Import-Module (Join-Path $root 'installer\StarSketch.Installer.psm1') -Force -PassThru -DisableNameChecking
& $module {
 $script:RunningGameProbe={ $false }
 function script:Get-FileHash {throw 'fixture native host does not expose the hash cmdlet'}
}
function Assert([bool]$Condition,[string]$Message){if(!$Condition){throw "FAIL: $Message"}}
function Expect-Failure([scriptblock]$Action,[string]$Message,[string]$Code){
 $failure=$null;try{& $Action | Out-Null}catch{$failure=$_.Exception.Message}
 Assert ($null -ne $failure) $Message
 Assert ($failure -match '^\[SS-INSTALL-\d{3}\] ') ('missing error code: '+$Message)
 if($Code){Assert ($failure.StartsWith(('['+$Code+'] '))) ('wrong error code: '+$Message)}
}
function Put([string]$Path,[string]$Value){[IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($Path)) | Out-Null;[IO.File]::WriteAllText($Path,$Value,[Text.UTF8Encoding]::new($false))}
function Hash([string]$Path){(Get-FileHash -LiteralPath $Path).Hash.ToLower()}
$payload=Join-Path $run 'package\payload';$manager=Join-Path $run 'package'
$map=& $module { $script:PayloadMap }
$files=@()
foreach($name in $map.Keys){$path=Join-Path $payload $name;Put $path ('fixture-v1:'+ $name);$files+=[ordered]@{path=$name;sha256=(Hash $path)}}
$known=@(@($files | Where-Object path -eq 'dxgi.dll')[0].sha256)
$packageData=[ordered]@{product='StarSketch';schema=1;version='0.1.2';known_dll_sha256=$known;files=$files}
Put (Join-Path $payload 'StarSketch-package.json') ($packageData | ConvertTo-Json -Depth 6)
foreach($name in @('StarSketch-Setup.ps1','StarSketch.Installer.psm1','StarSketch-安装卸载.cmd')){Copy-Item -LiteralPath (Join-Path $root ('installer\'+$name)) -Destination (Join-Path $manager $name)}
$package=Get-StarSketchPackage (Join-Path $payload 'StarSketch-package.json')
function Game([string]$Name){$path=Join-Path $run $Name;Put (Join-Path $path 'sinking_star.exe') 'MZ-fixture-not-a-real-game';Put (Join-Path $path 'saves\keep.txt') 'keep';return $path}
function Snapshot([string]$Directory){$values=@{};foreach($f in Get-ChildItem -LiteralPath $Directory -Recurse -File){$values[$f.FullName.Substring($Directory.Length)]=Hash $f.FullName};return ($values.GetEnumerator() | Sort-Object Key | ConvertTo-Json -Compress)}
$passed=[Collections.Generic.List[string]]::new()
$bad=Join-Path $run 'not-game';[IO.Directory]::CreateDirectory($bad) | Out-Null
Expect-Failure {Install-StarSketch $bad $payload $manager} 'wrong folder rejected' 'SS-INSTALL-005'
$passed.Add('wrong folder rejected')
Assert ((Format-StarSketchError 'disk denied') -eq '[SS-INSTALL-099] disk denied') 'system errors get fallback identifier'
Assert ((Format-StarSketchError '[SS-INSTALL-020] existing error') -eq '[SS-INSTALL-020] existing error') 'existing identifier retained'
Assert ((Format-StarSketchError '') -eq '[SS-INSTALL-099] ') 'empty errors still identified'
$passed.Add('uncategorized errors receive identifier without duplicating existing codes')
$game=Game 'fresh install with 空格'
Install-StarSketch $game $payload $manager | Out-Null
Assert ((Hash (Join-Path $game 'dxgi.dll')) -eq $known[0]) 'fresh DLL'
Assert (Test-Path -LiteralPath (Join-Path $game 'StarSketch-Manager\StarSketch-安装卸载.cmd')) 'installed manager entry'
$state=Get-Content -LiteralPath (Join-Path $game 'StarSketch-install.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert (@($state.files).Count -eq 15) 'exact ownership list'
Install-StarSketch $game $payload $manager | Out-Null
Assert (Test-Path -LiteralPath (Join-Path $game 'saves\keep.txt')) 'save preserved'
Put (Join-Path $game 'StarSketch-assets\user-note.txt') 'keep-extra'
Uninstall-StarSketch $game $package | Out-Null
Assert (!(Test-Path -LiteralPath (Join-Path $game 'dxgi.dll'))) 'DLL removed'
Assert (!(Test-Path -LiteralPath (Join-Path $game 'StarSketch-install.json'))) 'state removed'
Assert (!(Test-Path -LiteralPath (Join-Path $game 'StarSketch-Manager'))) 'manager removed'
Assert (Test-Path -LiteralPath (Join-Path $game 'StarSketch-assets\user-note.txt')) 'extra asset preserved'
Assert (Test-Path -LiteralPath (Join-Path $game 'sinking_star.exe')) 'game executable preserved'
$passed.Add('fresh install / repeated update / uninstall with unrelated files preserved')

$incomplete=Game 'missing-runtime'
Install-StarSketch $incomplete $payload $manager | Out-Null
foreach($file in @('dxgi.dll','StarSketch-assets/NotoSerifSC.ttf')){
 [IO.File]::Delete((Join-Path $incomplete $file))
 $status=Get-StarSketchStatus $incomplete $package -CheckLoad
 Assert ($status.installed -and !$status.runtime_files_present -and $status.message.Contains('[SS-LOAD-001]') -and $status.message.Contains($file)) 'missing runtime reported despite receipt'
 Install-StarSketch $incomplete $payload $manager | Out-Null
 Assert ((Get-StarSketchStatus $incomplete $package).runtime_files_present) 'same-version installer repairs missing runtime'
}
[IO.File]::Delete((Join-Path $incomplete 'StarSketch-install.json'))
[IO.File]::Delete((Join-Path $incomplete 'dxgi.dll'))
$status=Get-StarSketchStatus $incomplete $package -CheckLoad
Assert (!$status.installed -and !$status.runtime_files_present -and $status.message.Contains('[SS-LOAD-001]')) 'folders alone do not establish installation'
$passed.Add('missing DLL or font is reported and same-version installation repairs a registered copy')

$loadGame=Game 'load-state'
Install-StarSketch $loadGame $payload $manager | Out-Null
$originalDxgiProbe=& $module {(Get-Item Function:Get-StarSketchDxgiSnapshot).ScriptBlock}
$originalEnvironment=& $module {(Get-Item Function:Get-StarSketchLoadEnvironment).ScriptBlock}
& $module {
 param($original)
 $script:ReadEnvironment=$original
 $script:EnvironmentCalls=0
 function script:Get-StarSketchLoadEnvironment($GameExecutable,$Snapshot){
  $script:EnvironmentCalls++
  & $script:ReadEnvironment $GameExecutable $Snapshot
 }
} $originalEnvironment
& $module {function script:Get-StarSketchDxgiSnapshot([string]$GameExecutable){return $script:FixtureSnapshot}}
$originalAppData=$env:LOCALAPPDATA
try{
 $env:LOCALAPPDATA=Join-Path $run 'load-fixture-appdata'
 $localDxgi=Join-Path $loadGame 'dxgi.dll'
 $systemDxgi=Join-Path ([Environment]::SystemDirectory) 'dxgi.dll'
 $logPath=Join-Path $loadGame 'StarSketch.log'
 $started=[datetime]::UtcNow.AddMinutes(-1)
 $cases=@(
  @{state='not_running';dxgi=@();text='进入主菜单后保持游戏运行'},
  @{state='different_directory';dxgi=@();text='[SS-LOAD-002]'},
  @{state='multiple_instances';dxgi=@();text='[SS-LOAD-006]'},
  @{state='unavailable';dxgi=@();text='暂时无法读取游戏进程的模块'},
  @{state='unknown';dxgi=@($systemDxgi);text='暂时无法确认游戏加载状态'},
  @{state='running';dxgi=@();text='游戏尚未加载 DXGI'},
  @{state='running';dxgi=@($systemDxgi);text='[SS-LOAD-003]'},
  @{state='running';dxgi=@((Join-Path $run 'other\dxgi.dll'));text='[SS-LOAD-004]'},
  @{state='running';dxgi=@($localDxgi,$systemDxgi);text='[SS-LOAD-005]'}
 )
 Put $logPath 'old log from a previous launch'
 [IO.File]::SetLastWriteTimeUtc($logPath,$started.AddMinutes(-1))
 $beforeLoad=Snapshot $loadGame
 & $module {param($exe)$script:FixtureSnapshot=[pscustomobject]@{state='located';executable=$exe}} (Join-Path $loadGame 'sinking_star.exe')
 Assert ((Find-StarSketchRunningGame) -eq $loadGame) 'locator uses the running executable directory'
 foreach($state in @('not_running','multiple_instances','unavailable')){
  & $module {param($value)$script:FixtureSnapshot=[pscustomobject]@{state=$value}} $state
  $errorText=''
  try{Find-StarSketchRunningGame | Out-Null}catch{$errorText=Format-StarSketchError $_.Exception}
  $code=if($state -eq 'multiple_instances'){'SS-LOAD-006'}else{'SS-LOAD-007'}
  Assert ($errorText.StartsWith("[$code] ")) ('locator refuses '+$state)
 }
 $passed.Add('running game picker does not guess when no unique accessible game is present')
 Assert ((& $module {$script:EnvironmentCalls}) -eq 0) 'locator never reads the environment'
 foreach($case in $cases){
  $callsBefore=& $module {$script:EnvironmentCalls}
  & $module { param($value) $script:FixtureSnapshot=$value } ([pscustomobject]@{state=$case.state;processId=9999999;started=$started;dxgi=$case.dxgi})
  $status=Get-StarSketchStatus $loadGame $package -CheckLoad
  Assert ((& $module {$script:EnvironmentCalls}) -eq ($callsBefore+[int]($case.text -eq '[SS-LOAD-003]'))) 'only SS-LOAD-003 runs the extra checks'
  Assert ($status.runtime_files_present -and $status.message.Contains($case.text)) ('diagnostic classification: '+$case.text)
  Assert (($null -ne $status.compatibility_target) -eq ($case.text -eq '[SS-LOAD-003]')) 'only system-only DXGI offers compatibility'
  Assert (([bool]$status.load_report) -eq ($case.text -eq '[SS-LOAD-003]')) 'only SS-LOAD-003 supplies this report'
  if($case.text -eq '[SS-LOAD-003]'){
   Assert ($status.message.Contains('游戏 EXE SHA-256 '+(Hash (Join-Path $loadGame 'sinking_star.exe')))) 'diagnosis identifies the executable revision'
   Assert ($status.load_report.Contains('[SS-LOAD-003]') -and $status.load_report.Contains($systemDxgi) -and $status.load_report.Contains('普通版 DLL SHA-256 '+$known[0])) 'copyable report identifies both DXGI files'
   Assert ($status.load_report.Contains('未找到本次启动的可用 StarSketch 日志') -and !$status.load_report.Contains('old log from a previous launch')) 'report remains copyable without a current log'
   Assert ($status.load_report.Contains('安装记录晚于本次游戏启动')) 'suggest a restart when the receipt was written after launch'
   foreach($label in @('Windows 内部版本','运行时 \KnownDlls\dxgi.dll','注册表 KnownDLLs','系统 DXGI 文件版本','游戏内常见覆盖层')){
    Assert ($status.load_report.Contains($label)) ('no-log report includes '+$label)
   }
   & $module {$script:FixtureSnapshot.started=[datetime]::UtcNow.AddMinutes(1)}
   Assert (!(Get-StarSketchStatus $loadGame $package -CheckLoad).load_report.Contains('安装记录晚于本次游戏启动')) 'do not suggest a stale process on a fresh boot'
  }
 }
 Assert ((Snapshot $loadGame) -eq $beforeLoad) 'load checks write nothing to game directory'
 Put $logPath 'log from the current launch'
 $callsBefore=& $module {$script:EnvironmentCalls}
 Assert ((Get-StarSketchStatus $loadGame $package -CheckLoad).message.Contains('找到本次启动后写入的日志')) 'local DLL plus current log reported as initialized'
 Assert ((& $module {$script:EnvironmentCalls}) -eq $callsBefore) 'working game does not trigger environment checks'

 $systemSnapshot=[pscustomobject]@{state='running';processId=9999999;started=$started;dxgi=@($systemDxgi);modules=@(
  [pscustomobject]@{ModuleName='GAMEOVERLAYRENDERER64.DLL';FileName='C:\Users\private\gameoverlayrenderer64.dll'}
  [pscustomobject]@{ModuleName='graphics-hook64.dll'}
  [pscustomobject]@{ModuleName='private-module.dll'}
 )}
 & $module {param($value)$script:FixtureSnapshot=$value} $systemSnapshot
 $runtimeProbe=& $module {(Get-Item Function:Get-StarSketchKnownDxgiStatus).ScriptBlock}
 $registryProbe=& $module {(Get-Item Function:Get-StarSketchKnownDxgiRegistration).ScriptBlock}
 try{
  & $module {
   function script:Get-StarSketchKnownDxgiStatus{'存在'}
   function script:Get-StarSketchKnownDxgiRegistration{'无'}
  }
  $report=(Get-StarSketchStatus $loadGame $package -CheckLoad).load_report
  Assert ($report.Contains('运行时 \KnownDlls\dxgi.dll 存在') -and $report.Contains('直接列出 dxgi.dll 无')) 'runtime presence is independent of registry entries'
  Assert ($report.Contains('Steam、OBS') -and !$report.Contains('private') -and !$report.Contains($loadGame)) 'overlay checks share only allowlisted labels'
  & $module {
   function script:Get-StarSketchKnownDxgiStatus{throw 'private error'}
   function script:Get-StarSketchKnownDxgiRegistration{throw 'private error'}
  }
  $report=(Get-StarSketchStatus $loadGame $package -CheckLoad).load_report
  Assert ($report.Contains('运行时 \KnownDlls\dxgi.dll 无法判断') -and $report.Contains('直接列出 dxgi.dll 无法读取') -and !$report.Contains('private')) 'denied reads do not imply absence or expose errors'
  Assert ($report.Contains('Steam、OBS') -and $report.Contains('普通版 DLL SHA-256 '+$known[0])) 'unavailable probes do not block independent results'
  & $module {function script:Get-StarSketchLoadEnvironment{throw 'private error'}}
  $failedStatus=Get-StarSketchStatus $loadGame $package -CheckLoad
  Assert ($failedStatus.load_report.Contains('环境检测未能完成') -and $failedStatus.compatibility_target -and !$failedStatus.load_report.Contains('private')) 'optional environment failure preserves the report and manual opt-in'
 }finally{
  & $module {
   param($a,$b,$c)
   Set-Item Function:script:Get-StarSketchKnownDxgiStatus -Value $a
   Set-Item Function:script:Get-StarSketchKnownDxgiRegistration -Value $b
   Set-Item Function:script:Get-StarSketchLoadEnvironment -Value $c
  } $runtimeProbe $registryProbe $originalEnvironment
 }
 $passed.Add('SS-LOAD-003 environment is isolated, bounded to known labels, and tolerates unavailable probes')
 $localProfile=$env:LOCALAPPDATA
 $logReader=& $module {(Get-Item Function:Get-StarSketchStartupLogReport).ScriptBlock}
 try{
  $env:LOCALAPPDATA='MissingStarSketchTestDrive:\profile'
  [IO.File]::Delete($logPath)
  foreach($mode in @('disconnected','throws','empty')){
   if($mode -eq 'throws'){& $module {function script:Get-StarSketchStartupLogReport{throw 'private error'}}}
   if($mode -eq 'empty'){& $module {function script:Get-StarSketchStartupLogReport{return ''}}}
   $result=Get-StarSketchStatus $loadGame $package -CheckLoad
   foreach($field in @('[SS-LOAD-003]','游戏进程 PID 9999999','Windows 内部版本','运行时 \KnownDlls\dxgi.dll','注册表 KnownDLLs','系统 DXGI 文件版本','Steam、OBS','游戏 EXE SHA-256','普通版 DLL SHA-256','未找到本次启动的可用')){
    Assert ($result.load_report.Contains($field)) ("$mode report includes "+$field)
   }
   Assert ($result.compatibility_target -and !$result.load_report.Contains('private error')) "$mode preserves the verified process and omits private error text"
  }
 }finally{
  & $module {param($body)Set-Item Function:script:Get-StarSketchStartupLogReport -Value $body} $logReader
  $env:LOCALAPPDATA=$localProfile
 }
 Put $logPath "before`0after"
 [IO.File]::SetCreationTimeUtc($logPath,[datetime]::UtcNow)
 $text=(Get-StarSketchStatus $loadGame $package -CheckLoad).load_report
 Assert ($text.Contains('after') -and !$text.Contains([string][char]0)) 'damaged log cannot terminate clipboard text early'
 $passed.Add('disconnected profile, failing, empty or damaged log keeps the complete diagnostic copy available')
 $fallbackLog=Join-Path $env:LOCALAPPDATA 'StarSketch\StarSketch-9999999.log'
 Put $fallbackLog "不要复制这个开头`r`n"
 [IO.File]::AppendAllText($fallbackLog,(('filler line'+[Environment]::NewLine)*1200)+"[SS-DX12-001] 诊断样例`r`n")
 Put (Join-Path $env:LOCALAPPDATA 'StarSketch\StarSketch-9999998.log') 'unrelated process log'
 Put $logPath 'older session with a recent append'
 [IO.File]::SetCreationTimeUtc($logPath,$started.AddMinutes(-1))
 $report=(Get-StarSketchStatus $loadGame $package -CheckLoad).load_report
 Assert ($report.Contains('StarSketch-9999999.log') -and $report.Contains('[SS-DX12-001] 诊断样例')) 'current log tail retains the error in UTF-8'
 Assert (!$report.Contains('不要复制这个开头') -and !$report.Contains('unrelated process log') -and !$report.Contains('older session with a recent append')) 'report excludes old log contents and other processes'
 Assert ($report.Length -lt 10KB -and $report.Contains('早于本次启动') -and $report.Contains('运行时 \KnownDlls\dxgi.dll')) 'report bounds log content and includes environment alongside a current log'

 $locked=[IO.File]::Open($fallbackLog,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
 try{
  $report=(Get-StarSketchStatus $loadGame $package -CheckLoad).load_report
  Assert ($report.Contains('[SS-LOAD-003]') -and $report.Contains('未找到本次启动的可用 StarSketch 日志') -and $report.Contains('有日志无法读取')) 'unreadable log does not prevent copying diagnostics'
 }finally{$locked.Dispose()}
 Put $logPath '[SS-DX12-002] 游戏目录日志样例'
 [IO.File]::SetCreationTimeUtc($logPath,[datetime]::UtcNow)
 $report=(Get-StarSketchStatus $loadGame $package -CheckLoad).load_report
 Assert ($report.Contains('StarSketch.log（本次启动后新建') -and $report.Contains('[SS-DX12-002] 游戏目录日志样例')) 'newly created game-directory log is included'
 Assert (!(Get-StarSketchStatus $loadGame $package).load_report) 'ordinary status neither reads nor advertises a report'
}finally{
 $env:LOCALAPPDATA=$originalAppData
 & $module {param($body)Set-Item Function:script:Get-StarSketchDxgiSnapshot -Value $body} $originalDxgiProbe
}
$passed.Add('read-only load diagnostics distinguish paths, access errors and current or stale logs')
$passed.Add('SS-LOAD-003 report copies diagnostics with a bounded current-session log or an explanation when unavailable')

$ordinaryManager=Join-Path $run 'ordinary-bundle'
Copy-Item -LiteralPath $manager -Destination $ordinaryManager -Recurse
$ordinaryPayload=Join-Path $ordinaryManager 'payload'
$ordinaryManifest=Join-Path $ordinaryPayload 'StarSketch-package.json'
$previousVersion=Get-Content -LiteralPath $ordinaryManifest -Raw -Encoding UTF8|ConvertFrom-Json
$previousVersion.version='0.1.1'
Put $ordinaryManifest ($previousVersion|ConvertTo-Json -Depth 6)
$compatibilityPath=Join-Path $manager 'StarSketch-Compat.exe'
$compatibilityChecksum=Join-Path $manager 'StarSketch-Compat.sha256'
Put $compatibilityPath 'non-executable compatibility fixture'
$expectedCompatibilityHash=Hash $compatibilityPath
Put $compatibilityChecksum $expectedCompatibilityHash
$originalInvoke=& $module {(Get-Item Function:Invoke-StarSketchCompatibility).ScriptBlock}
& $module {
 $script:CompatibilityStarts=0
 $script:LoadProbeCalls=0
 function script:Get-StarSketchDxgiSnapshot([string]$GameExecutable){$script:LoadProbeCalls++;return $script:FixtureSnapshot}
 function script:Invoke-StarSketchCompatibility([string]$Path,$Target){$script:CompatibilityStarts++;$script:CompatibilityStartedTarget=$Target}
}
function CompatibilityFailure([scriptblock]$Action,[string]$Code){
 $failure='';try{& $Action|Out-Null}catch{$failure=$_.Exception.Message}
 Assert ($failure.StartsWith("[$Code] ")) "compatibility rejection $Code"
}
try{
 $systemPath=Join-Path ([Environment]::SystemDirectory) 'dxgi.dll'
 $snapshot=[pscustomobject]@{state='running';processId=123;started=[datetime]::UtcNow;dxgi=@($systemPath)}
 & $module {param($value)$script:FixtureSnapshot=$value} $snapshot
 $target=(Get-StarSketchStatus $loadGame $package -CheckLoad).compatibility_target
 Assert ($target.processId -eq 123 -and $target.root -eq $loadGame) 'detected process identity preserved'
 Assert ($null -eq (Get-StarSketchStatus $loadGame $package).compatibility_target) 'ordinary directory status does not request compatibility'
 CompatibilityFailure {Start-StarSketchCompatibility $loadGame $package $ordinaryManager $target} 'SS-COMPAT-002'
 CompatibilityFailure {Start-StarSketchCompatibility $loadGame $package $manager $null} 'SS-COMPAT-001'
 $snapshot.started=$snapshot.started.AddSeconds(1)
 CompatibilityFailure {Start-StarSketchCompatibility $loadGame $package $manager $target} 'SS-COMPAT-001'
 $snapshot.started=[datetime]::FromFileTimeUtc($target.created)
 $snapshot.dxgi=@($systemPath,(Join-Path $loadGame 'dxgi.dll'))
 CompatibilityFailure {Start-StarSketchCompatibility $loadGame $package $manager $target} 'SS-COMPAT-001'
 $snapshot.state='multiple_instances'
 CompatibilityFailure {Start-StarSketchCompatibility $loadGame $package $manager $target} 'SS-COMPAT-001'
 $snapshot.state='not_running'
 CompatibilityFailure {Start-StarSketchCompatibility $loadGame $package $manager $target} 'SS-COMPAT-001'
 $snapshot.state='running'
 $snapshot.dxgi=@($systemPath)
 Put $compatibilityPath 'changed executable'
 CompatibilityFailure {Start-StarSketchCompatibility $loadGame $package $manager $target} 'SS-COMPAT-002'
 Put $compatibilityPath 'non-executable compatibility fixture'
 Put $compatibilityChecksum ('0'*300)
 CompatibilityFailure {Start-StarSketchCompatibility $loadGame $package $manager $target} 'SS-COMPAT-002'
 Put $compatibilityChecksum $expectedCompatibilityHash
 $before=Snapshot $loadGame
 Assert ((& $module {$script:CompatibilityStarts}) -eq 0) 'inspection and refusals never launch compatibility'
 $null=Start-StarSketchCompatibility $loadGame $package $manager $target
 Assert ((& $module {$script:CompatibilityStarts}) -eq 1) 'confirmed opt-in starts exactly one companion'
 Assert ((& $module {$script:CompatibilityStartedTarget.created}) -eq $target.created) 'launch uses the verified instance'
 Assert ((Snapshot $loadGame) -eq $before) 'compatibility launch does not change game files'
 $normal=Game 'ordinary-first-install'
 $upgraded=Game 'compatibility-bundle-upgrade'
 $fromCompatibility=Game 'compatibility-bundle-first-install'
 $probeCount=& $module {$script:LoadProbeCalls}
 Install-StarSketch $normal $ordinaryPayload $ordinaryManager|Out-Null
 Install-StarSketch $upgraded $ordinaryPayload $ordinaryManager|Out-Null
 Install-StarSketch $upgraded $payload $manager|Out-Null
 Install-StarSketch $fromCompatibility $payload $manager|Out-Null
 Assert ((& $module {$script:LoadProbeCalls}) -eq $probeCount) 'neither installation nor upgrade runs the compatibility inspection'
 Assert ((& $module {$script:CompatibilityStarts}) -eq 1) 'no installation or upgrade starts compatibility'
 foreach($gameRoot in @($normal,$upgraded,$fromCompatibility)){
  Assert (@(Get-ChildItem -LiteralPath $gameRoot -Recurse -File -Filter 'StarSketch-Compat.*').Count -eq 0) 'no compatibility files in installed games'
  Assert (!(Get-StarSketchCompatibilityBundle (Join-Path $gameRoot 'StarSketch-Manager'))) 'installed manager cannot offer the bundled companion'
 }
}finally{
 & $module {param($probe,$invoke)Set-Item Function:script:Get-StarSketchDxgiSnapshot -Value $probe;Set-Item Function:script:Invoke-StarSketchCompatibility -Value $invoke} $originalDxgiProbe $originalInvoke
}
$passed.Add('compatibility requires explicit launch, the same system-only process and a verified companion')
$foreign=Game 'foreign';Put (Join-Path $foreign 'dxgi.dll') 'other-mod'
$before=Snapshot $foreign
Expect-Failure {Install-StarSketch $foreign $payload $manager} 'foreign install refused' 'SS-INSTALL-020'
Expect-Failure {Uninstall-StarSketch $foreign $package} 'foreign uninstall refused' 'SS-INSTALL-020'
Assert ((Snapshot $foreign) -eq $before) 'foreign mod unchanged'
$passed.Add('foreign DXGI protected')
$modified=Game 'modified';Install-StarSketch $modified $payload $manager | Out-Null
Put (Join-Path $modified 'dxgi.dll') 'changed-after-install';$before=Snapshot $modified
Expect-Failure {Install-StarSketch $modified $payload $manager} 'modified install refused'
Expect-Failure {Uninstall-StarSketch $modified $package} 'modified uninstall refused'
Assert ((Snapshot $modified) -eq $before) 'modified state unchanged'
$passed.Add('modified installed file protected')
$legacy=Game 'manual';Copy-Item -LiteralPath (Join-Path $payload 'dxgi.dll') -Destination (Join-Path $legacy 'dxgi.dll')
Put (Join-Path $legacy 'StarSketch-assets\NotoSerifSC.ttf') 'fixture-v1:StarSketch-assets/NotoSerifSC.ttf'
Assert ((Get-StarSketchStatus $legacy $package).installed) 'manual recognized'
Uninstall-StarSketch $legacy $package | Out-Null
Assert (!(Test-Path -LiteralPath (Join-Path $legacy 'dxgi.dll'))) 'manual removed'
$passed.Add('known manual installation recognized and uninstalled')
$malicious=Game 'bad-state';Install-StarSketch $malicious $payload $manager | Out-Null
$statePath=Join-Path $malicious 'StarSketch-install.json';$saved=[IO.File]::ReadAllText($statePath)
$state=$saved | ConvertFrom-Json;$state.files[1].path='../outside.txt';Put $statePath ($state | ConvertTo-Json -Depth 6)
$before=Snapshot $malicious
Expect-Failure {Uninstall-StarSketch $malicious $package} 'traversal state refused'
Assert ((Snapshot $malicious) -eq $before) 'bad state unchanged'
$passed.Add('manifest path traversal rejected')
$corrupt=Game 'bad-payload';$payloadFile=Join-Path $payload 'dxgi.dll';$savedDll=[IO.File]::ReadAllText($payloadFile);Put $payloadFile 'corrupted'
Expect-Failure {Install-StarSketch $corrupt $payload $manager} 'bad payload rejected' 'SS-INSTALL-026'
Assert (!(Test-Path -LiteralPath (Join-Path $corrupt 'dxgi.dll'))) 'bad payload not installed'
Put $payloadFile $savedDll
$passed.Add('corrupted package rejected before changes')
$running=Game 'running';$before=Snapshot $running
& $module {$script:RunningGameProbe={$true}}
Expect-Failure {Install-StarSketch $running $payload $manager} 'running game blocks install' 'SS-INSTALL-019'
Expect-Failure {Uninstall-StarSketch $running $package} 'running game blocks uninstall' 'SS-INSTALL-019'
& $module {$script:RunningGameProbe={$false}}
Assert ((Snapshot $running) -eq $before) 'running fixture unchanged'
$passed.Add('running game blocks mutation')
$manager2=Join-Path $run 'package-v2';Copy-Item -LiteralPath $manager -Destination $manager2 -Recurse
$payload2=Join-Path $manager2 'payload';$metadataPath=Join-Path $payload2 'StarSketch-package.json'
$upgradeInfo=Get-Content -Raw -LiteralPath $metadataPath -Encoding UTF8 | ConvertFrom-Json
$upgradeInfo.version='0.1.3';Put (Join-Path $payload2 'dxgi.dll') 'fixture-v2-dll'
$newDllHash=Hash (Join-Path $payload2 'dxgi.dll');$upgradeInfo.known_dll_sha256=@($known[0],$newDllHash)
@($upgradeInfo.files | Where-Object path -eq 'dxgi.dll')[0].sha256=$newDllHash
$setupPath='StarSketch-Manager/StarSketch-Setup.ps1'
[IO.File]::AppendAllText((Join-Path $manager2 'StarSketch-Setup.ps1'),"`r`n# Fixture v2")
$repairHashes=@{
 'StarSketch-Manager/StarSketch-Setup.ps1'=@((Hash (Join-Path $manager 'StarSketch-Setup.ps1')))
 'StarSketch-Manager/StarSketch-package.json'=@((Hash (Join-Path $payload 'StarSketch-package.json')))
}
$upgradeInfo | Add-Member -NotePropertyName known_repair_files -NotePropertyValue $repairHashes
Put $metadataPath ($upgradeInfo | ConvertTo-Json -Depth 6)
# Inject a failure after some atomic writes to exercise real rollback paths.
$rollback=Game 'install-rollback';Install-StarSketch $rollback $payload $manager | Out-Null;$before=Snapshot $rollback
$original=& $module {(Get-Item Function:Commit-StarSketchFile).ScriptBlock}
& $module {param($body)$script:OriginalCommit=$body;$script:CommitCount=0;function script:Commit-StarSketchFile([string]$Source,[string]$Target){$script:CommitCount++;if($script:CommitCount -eq 3){throw 'fixture install failure'};& $script:OriginalCommit $Source $Target}} $original
Expect-Failure {Install-StarSketch $rollback $payload2 $manager2} 'injected install fails' 'SS-INSTALL-032'
& $module {param($body)Set-Item Function:script:Commit-StarSketchFile -Value $body} $original
Assert ((Snapshot $rollback) -eq $before) 'install rollback exact'
$passed.Add('partial install failure restores prior files and manifest')

$removedAfterWrite=Game 'removed-after-install-write'
Install-StarSketch $removedAfterWrite $payload $manager | Out-Null
$before=Snapshot $removedAfterWrite
& $module {
 param($body)
 $script:OriginalCommit=$body
 function script:Commit-StarSketchFile([string]$Source,[string]$Target){
  & $script:OriginalCommit $Source $Target
  if([IO.Path]::GetFileName($Target) -eq 'StarSketch-install.json'){
   [IO.File]::Delete((Join-Path ([IO.Path]::GetDirectoryName($Target)) 'dxgi.dll'))
  }
 }
} $original
try{Expect-Failure {Install-StarSketch $removedAfterWrite $payload2 $manager2} 'removed DLL detected after commit' 'SS-INSTALL-032'}
finally{& $module {param($body)Set-Item Function:script:Commit-StarSketchFile -Value $body} $original}
Assert ((Snapshot $removedAfterWrite) -eq $before) 'post-write verification restores the previous managed install'
$passed.Add('installer detects files removed after writing and restores the previous copy')
$originalMove=& $module {(Get-Item Function:Move-StarSketchFile).ScriptBlock}
& $module {param($body)$script:OriginalMove=$body;$script:MoveCount=0;function script:Move-StarSketchFile([string]$Source,[string]$Target){$script:MoveCount++;if($script:MoveCount -eq 2){throw 'fixture uninstall failure'};& $script:OriginalMove $Source $Target}} $originalMove
Expect-Failure {Uninstall-StarSketch $rollback $package} 'injected uninstall fails' 'SS-INSTALL-035'
& $module {param($body)Set-Item Function:script:Move-StarSketchFile -Value $body} $originalMove
Assert ((Snapshot $rollback) -eq $before) 'uninstall rollback exact'
$passed.Add('partial uninstall failure restores files')
# An actual content/version upgrade preserves ownership and remains uninstallable.
$upgrade=Game 'upgrade';Install-StarSketch $upgrade $payload $manager | Out-Null
Install-StarSketch $upgrade $payload2 $manager2 | Out-Null
$newPackage=Get-StarSketchPackage $metadataPath
Assert ((Get-StarSketchStatus $upgrade $newPackage).version -eq '0.1.3') 'version updated'
Assert ((Hash (Join-Path $upgrade 'dxgi.dll')) -eq $newDllHash) 'new DLL installed'
Uninstall-StarSketch $upgrade $newPackage | Out-Null
Assert (Test-Path -LiteralPath (Join-Path $upgrade 'saves\keep.txt')) 'upgrade save retained'
$passed.Add('changed DLL/version upgrade remains uninstallable')

$partial=Game 'interrupted update with old receipt'
Install-StarSketch $partial $payload $manager | Out-Null
Copy-Item -LiteralPath (Join-Path $payload2 'dxgi.dll') -Destination $partial -Force
Copy-Item -LiteralPath (Join-Path $manager2 'StarSketch-Setup.ps1') -Destination (Join-Path $partial $setupPath) -Force
$before=Snapshot $partial
Expect-Failure {Uninstall-StarSketch $partial $newPackage} 'old receipt cannot remove mismatched files' 'SS-INSTALL-022'
Assert ((Snapshot $partial) -eq $before) 'uninstall preserves interrupted installation'
Install-StarSketch $partial $payload2 $manager2 | Out-Null
Assert ((Get-StarSketchStatus $partial $newPackage).version -eq '0.1.3') 'finish upgrade without overwriting already current files'
$passed.Add('interrupted upgrade can finish with exact destination hashes despite a stale receipt')

$lockedGame=Game 'repair while matching font is held open'
Install-StarSketch $lockedGame $payload $manager | Out-Null
[IO.File]::Delete((Join-Path $lockedGame 'dxgi.dll'))
$heldFont=[IO.File]::Open((Join-Path $lockedGame 'StarSketch-assets/NotoSerifSC.ttf'),'Open','Read','Read')
try{
 Install-StarSketch $lockedGame $payload2 $manager2 | Out-Null
 Assert ((Hash (Join-Path $lockedGame 'dxgi.dll')) -eq $newDllHash) 'missing runtime restored despite font lock'
}finally{$heldFont.Dispose()}
$passed.Add('a read lock on an unchanged font does not prevent DLL repair')

$interrupted=Game 'missing dll and receipt with old manager'
Install-StarSketch $interrupted $payload $manager | Out-Null
[IO.File]::Delete((Join-Path $interrupted 'dxgi.dll'))
[IO.File]::Delete((Join-Path $interrupted 'StarSketch-install.json'))
Put (Join-Path $interrupted 'StarSketch-assets\user-note.txt') 'keep-extra'
Install-StarSketch $interrupted $payload2 $manager2 | Out-Null
$repairedState=Get-Content -LiteralPath (Join-Path $interrupted 'StarSketch-install.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Assert (@($repairedState.files).Count -eq 15 -and $repairedState.version -eq '0.1.3') 'repair creates a complete new receipt'
foreach($file in $repairedState.files){Assert ((Hash (Join-Path $interrupted $file.path)) -eq $file.sha256) ('repaired file '+$file.path)}
Assert ((Hash (Join-Path $interrupted 'dxgi.dll')) -eq $newDllHash) 'repair restores the regular runtime'
Uninstall-StarSketch $interrupted $newPackage | Out-Null
Assert (Test-Path -LiteralPath (Join-Path $interrupted 'StarSketch-assets\user-note.txt')) 'repair and uninstall preserve unrelated files'
$passed.Add('repair without DLL or receipt adopts exact older installer files and restores the standard runtime')

$unknownRemnant=Game 'unknown manager remnant'
# A hash approved for a different path must not give ownership of this file.
[IO.Directory]::CreateDirectory((Join-Path $unknownRemnant 'StarSketch-Manager')) | Out-Null
Copy-Item -LiteralPath (Join-Path $payload 'StarSketch-package.json') -Destination (Join-Path $unknownRemnant $setupPath)
$before=Snapshot $unknownRemnant
Expect-Failure {Install-StarSketch $unknownRemnant $payload2 $manager2} 'unknown manager remnant refused' 'SS-INSTALL-028'
Assert ((Snapshot $unknownRemnant) -eq $before) 'unknown manager remnant left intact'
$managedModified=Game 'registered manager changed to a known older hash'
Install-StarSketch $managedModified $payload2 $manager2 | Out-Null
Copy-Item -LiteralPath (Join-Path $manager 'StarSketch-Setup.ps1') -Destination (Join-Path $managedModified $setupPath) -Force
Expect-Failure {Install-StarSketch $managedModified $payload2 $manager2} 'registered change still detected' 'SS-INSTALL-022'
$passed.Add('repair hashes are path-specific and do not override registered ownership')

# A file appearing between staging and its commit must be preserved, not overwritten.
$concurrent=Game 'concurrent';Install-StarSketch $concurrent $payload $manager | Out-Null
$original=& $module {(Get-Item Function:Commit-StarSketchFile).ScriptBlock}
$fontTarget=Join-Path $concurrent 'StarSketch-assets\NotoSerifSC.ttf'
& $module {param($body,$changedPath)$script:OriginalCommit=$body;$script:CommitCount=0;$script:ConcurrentPath=$changedPath;function script:Commit-StarSketchFile([string]$Source,[string]$Target){& $script:OriginalCommit $Source $Target;$script:CommitCount++;if($script:CommitCount -eq 1){[IO.File]::WriteAllText($script:ConcurrentPath,'concurrent-change')}}} $original $fontTarget
Expect-Failure {Install-StarSketch $concurrent $payload2 $manager2} 'concurrent content rejected'
& $module {param($body)Set-Item Function:script:Commit-StarSketchFile -Value $body} $original
Assert ([IO.File]::ReadAllText($fontTarget) -eq 'concurrent-change') 'concurrent file preserved'
Assert ((Hash (Join-Path $concurrent 'dxgi.dll')) -eq $known[0]) 'other installed DLL restored'
$passed.Add('concurrent file modification preserved')
# A second failure during directory cleanup must not mask rollback status or
# discard the backups needed when another process changed an installed file.
$original=& $module {(Get-Item Function:Commit-StarSketchFile).ScriptBlock}
foreach($externalChange in @($false,$true)){
 $cleanupGame=Game ('rollback-cleanup-'+$externalChange)
 Copy-Item -LiteralPath (Join-Path $payload 'dxgi.dll') -Destination (Join-Path $cleanupGame 'dxgi.dll')
 $before=Snapshot $cleanupGame
 & $module {param($body,$game,$external)
  $script:OriginalCommit=$body;$script:CleanupGame=$game;$script:ExternalChange=$external;$script:CommitCount=0;$script:FailCleanup=$false
  function script:Commit-StarSketchFile([string]$Source,[string]$Target){
   $script:CommitCount++
   if($script:CommitCount -eq 3){$script:FailCleanup=$true;if($script:ExternalChange){[IO.File]::WriteAllText((Join-Path $script:CleanupGame 'dxgi.dll'),'concurrent rollback change')};throw 'fixture commit failure before cleanup'}
   & $script:OriginalCommit $Source $Target
  }
  function script:Get-ChildItem([string]$LiteralPath,[switch]$Force,[switch]$Recurse){
   if($script:FailCleanup -and $LiteralPath -eq (Join-Path $script:CleanupGame 'StarSketch-assets')){throw [UnauthorizedAccessException]::new('fixture directory cleanup denied')}
   Microsoft.PowerShell.Management\Get-ChildItem -LiteralPath $LiteralPath -Force:$Force -Recurse:$Recurse
  }
 } $original $cleanupGame $externalChange
 $warnings=@();$failure=$null
 try{Invoke-Command -ScriptBlock {Install-StarSketch $cleanupGame $payload2 $manager2} -WarningVariable warnings | Out-Null}catch{$failure=$_.Exception.Message}finally{
  & $module {param($body)Set-Item Function:script:Commit-StarSketchFile -Value $body;Remove-Item Function:script:Get-ChildItem} $original
 }
 $code=if($externalChange){'SS-INSTALL-031'}else{'SS-INSTALL-032'}
 Assert ($failure -and $failure.StartsWith("[$code] ")) 'cleanup exception preserves rollback error identifier'
 Assert (@($warnings | Where-Object {[string]$_ -like '[[]SS-INSTALL-038[]] *'}).Count -eq 1) 'cleanup warning captured for graphical result'
 $backups=@(Get-ChildItem -LiteralPath $cleanupGame -Force -Filter '.StarSketch-transaction-*')
 if($externalChange){
  Assert ([IO.File]::ReadAllText((Join-Path $cleanupGame 'dxgi.dll')) -eq 'concurrent rollback change') 'rollback does not overwrite concurrent change'
  Assert ($backups.Count -eq 1) 'failed rollback retains transaction despite cleanup exception'
  Assert ((Hash (Join-Path $backups[0].FullName 'old-0')) -eq $known[0]) 'original DLL backup retained intact'
 }else{Assert ($backups.Count -eq 0 -and (Snapshot $cleanupGame) -eq $before) 'successful rollback cleans backup despite empty-directory failure'}
}
$passed.Add('cleanup exception preserves rollback identifiers, warnings and recovery backups')
# Refuse an asset directory junction rather than writing outside the selected game.
$linkGame=Game 'junction';$outside=Join-Path $run 'outside-target';Put (Join-Path $outside 'keep.txt') 'outside-keep'
New-Item -ItemType Junction -Path (Join-Path $linkGame 'StarSketch-assets') -Target $outside | Out-Null
Expect-Failure {Install-StarSketch $linkGame $payload $manager} 'junction rejected' 'SS-INSTALL-001'
Assert (!(Test-Path -LiteralPath (Join-Path $linkGame 'dxgi.dll'))) 'junction case had no DLL writes'
Assert ([IO.File]::ReadAllText((Join-Path $outside 'keep.txt')) -eq 'outside-keep') 'junction target preserved'
$passed.Add('directory junction rejected without following it')

# A running copy of the installed module must be able to remove its own managed scripts.
$installedModulePath=Join-Path $rollback 'StarSketch-Manager\StarSketch.Installer.psm1'
Remove-Module $module
$installed=Import-Module $installedModulePath -Force -PassThru -DisableNameChecking
& $installed {$script:RunningGameProbe={$false}}
$installedPackage=Get-StarSketchPackage (Join-Path $rollback 'StarSketch-Manager\StarSketch-package.json')
Uninstall-StarSketch $rollback $installedPackage | Out-Null
Assert (!(Test-Path -LiteralPath (Join-Path $rollback 'StarSketch-Manager'))) 'self manager removed'
Remove-Module $installed
$passed.Add('installed manager uninstalls without original package')
[ordered]@{date='2026-10-24';tests=$passed.ToArray();result='pass';fixtures=$run} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $run 'results.json') -Encoding UTF8
Write-Output ('PASS: '+$passed.Count+' installer regression groups')
$passed | ForEach-Object{Write-Output ('  '+$_)}
Write-Output ('Fixtures and result: '+$run)
