[CmdletBinding()]
param()
Set-StrictMode -Version 2
$ErrorActionPreference='Stop'
if(![Environment]::Is64BitProcess){throw '请从 64 位 Windows PowerShell 启动。'}
$installer=Import-Module (Join-Path $PSScriptRoot 'StarSketch.Installer.psm1') -PassThru -Force -DisableNameChecking
$package=Get-StarSketchPackage (Join-Path $PSScriptRoot 'StarSketch-package.json')
$probeName='StarSketch.LoaderProbe.dll'
$probeHash='@PROBE_HASH@'
# Identify this exact community build; other mods also use the same filename.
$expectedLoaderHash='6ba0ce7b05d800fd67cdcf3d2187a959e217cbefff445250ab9e988fb93cc7ab'
$source=Join-Path $PSScriptRoot $probeName

function Get-CheckedHash([string]$Path){
 & $installer {param($p) Assert-StarSketchPlainPath $p; Get-StarSketchHash $p} $Path
}
function Get-TrialIdentity([string]$Root){
 $paths=@('sinking_star.exe','dxgi.dll','StarSketch-assets\NotoSerifSC.ttf','StarSketch-install.json')
 $values=foreach($name in $paths){
  $path=Join-Path $Root $name
  if($name -eq 'StarSketch-install.json' -and !(Test-Path -LiteralPath $path)){'manual'}
  else{Get-CheckedHash $path}
 }
 return $values -join '/'
}
function Get-TrialTarget([string]$Root){
 $status=Get-StarSketchStatus $Root $package -CheckLoad
 $t=$status.compatibility_target
 if(!$t -or !$status.runtime_files_present){throw "未确认 SS-LOAD-003，停止测试。$($status.message)"}
 $receipt=Join-Path $t.root 'StarSketch-install.json'
 if((Test-Path -LiteralPath $receipt) -and (Get-Item -LiteralPath $receipt).LastWriteTimeUtc.ToFileTimeUtc() -gt $t.created){
  throw '安装时间晚于游戏启动，请完全退出游戏后从 Steam 重启，再检查。'
 }
 [pscustomobject]@{root=$t.root;processId=$t.processId;created=$t.created;identity=(Get-TrialIdentity $t.root)}
}
function Confirm-TrialTarget($Target){
 $now=Get-TrialTarget $Target.root
 if($now.root -ine $Target.root -or $now.processId -ne $Target.processId -or
    $now.created -ne $Target.created -or $now.identity -ne $Target.identity){
  throw '游戏进程或文件发生变化，请重新检测。'
 }
}
function Assert-TrialStopped {
 & $installer {Assert-StarSketchStopped}
}
function Get-ProbePath([string]$Root){
 $path=Join-Path $Root "ssmods\$probeName"
 & $installer {param($p) Assert-StarSketchPlainPath $p} $path
 return $path
}
function Install-TrialProbe($Target){
 Assert-TrialStopped
 $root=$Target.root
 $status=Get-StarSketchStatus $root $package
 if(!$status.runtime_files_present -or (Get-TrialIdentity $root) -ne $Target.identity){
  throw '普通版或游戏文件发生变化，请重查 SS-LOAD-003。'
 }
 $loader=Join-Path $root 'winmm.dll'
 if(!(Test-Path -LiteralPath $loader -PathType Leaf)){throw '缺少社区加载器，请查看验证说明。'}
 $loaderHash=Get-CheckedHash $loader
 if($loaderHash -cne $expectedLoaderHash){throw 'winmm.dll 与已验证的社区加载器不一致，已停止。不要覆盖其他 Mod。'}
 $path=Get-ProbePath $root
 if(Test-Path -LiteralPath $path){throw '测试插件位置已有文件，不会覆盖。请先检查或清理旧测试。'}
 if((Get-CheckedHash $source) -cne $probeHash){throw '验证包的测试 DLL 校验失败。'}
 $folder=Split-Path -Parent $path
 $newFolder=!(Test-Path -LiteralPath $folder)
 $stage=Join-Path $root ('.StarSketch-probe-'+[guid]::NewGuid().ToString('N')+'.tmp')
 $staged=$false
 try{
  [IO.File]::Copy($source,$stage,$false)
  $staged=$true
  if((Get-CheckedHash $stage) -cne $probeHash){throw '临时文件校验失败。'}
  [void][IO.Directory]::CreateDirectory($folder)
  $path=Get-ProbePath $root
  Assert-TrialStopped
  [IO.File]::Move($stage,$path)
  $staged=$false
 }finally{
  if($staged){[IO.File]::Delete($stage)}
 }
 [pscustomobject]@{root=$root;identity=$Target.identity;loader=$loader;loaderHash=$loaderHash
  path=$path;newFolder=$newFolder;since=[DateTime]::UtcNow.ToFileTimeUtc()}
}
function Remove-TrialProbe([string]$Root,[bool]$NewFolder=$false){
 Assert-TrialStopped
 $root=& $installer {param($p) Get-StarSketchGameDirectory $p} $Root
 $path=Get-ProbePath $root
 if(!(Test-Path -LiteralPath $path)){return}
 if((Get-CheckedHash $path) -cne $probeHash){throw '同名文件校验不符，已保留。'}
 Assert-TrialStopped
 [IO.File]::Delete($path)
 if($NewFolder){
  $parent=Split-Path -Parent $path
  if(![IO.Directory]::GetFileSystemEntries($parent).Length){[IO.Directory]::Delete($parent,$false)}
 }
}
function Get-ProbeLog($Trial,$Snapshot){
 $log=Join-Path $Trial.root 'ssloader.log'
 try{
  & $installer {param($p) Assert-StarSketchPlainPath $p} $log
  $file=Get-Item -LiteralPath $log -ErrorAction Stop
  if($file.LastWriteTimeUtc -lt $Snapshot.started -or $file.Length -gt 64KB){return 'stale'}
  $stream=[IO.File]::Open($log,'Open','Read','ReadWrite')
  try{
   $buffer=[byte[]]::new(65537)
   $n=$stream.Read($buffer,0,$buffer.Length)
   if($n -gt 64KB -or $n -ne $stream.Length){return 'unknown'}
   $contents=[Text.Encoding]::UTF8.GetString($buffer,0,$n).TrimStart([char]0xfeff)
  }finally{$stream.Dispose()}
  $lines=@($contents -split '\r?\n' | Where-Object {$_ -match '^\s*StarSketch\.LoaderProbe\.dll\s*:'})
  if($lines.Count -eq 1){
   if($lines[0] -match ':\s*loaded\s*\(0\)\s*$'){return 'loaded'}
   if($lines[0] -match ':\s*FAILED\s*\((\d{1,10})\)\s*$'){return "failed $($Matches[1])"}
  }
 }catch{}
 return 'unknown'
}
function Test-ProbeSignal([int]$ProcessId){
 try{
  $event=[Threading.EventWaitHandle]::OpenExisting("Local\StarSketch.LoaderProbe.v1.$ProcessId")
  try{return $event.WaitOne(0)}finally{$event.Dispose()}
 }catch{return $false}
}
function Get-TrialResult($Trial){
 $t=Get-TrialTarget $Trial.root
 if($t.created -le $Trial.since -or $t.identity -ne $Trial.identity){throw '请保持同一安装，重新启动游戏后检查。'}
 $snap=& $installer {param($root) Get-StarSketchDxgiSnapshot (Join-Path $root 'sinking_star.exe')} $Trial.root
 if($snap.state -ne 'running' -or $snap.processId -ne $t.processId -or $snap.started.ToFileTimeUtc() -ne $t.created){
  throw '检查期间进程发生变化，无法判定。'
 }
 if((Get-CheckedHash $Trial.loader) -ne $Trial.loaderHash -or (Get-CheckedHash (Get-ProbePath $Trial.root)) -cne $probeHash){
  throw '加载器或测试插件已经变更，无法判定。'
 }
 $paths=@($snap.modules | ForEach-Object FileName)
 $local=$Trial.loader -in $paths
 $plugin=$Trial.path -in $paths
 $signal=Test-ProbeSignal $t.processId
 $log=Get-ProbeLog $Trial $snap
 $passed=$local -and $plugin -and $signal -and $log -eq 'loaded'
 $message=if($passed){'通过。加载器已调用测试插件，尚未测试绘画功能。'}
 elseif(!$local){'未检测到游戏目录的 winmm.dll。'}
 elseif(!$plugin){'游戏目录的 winmm.dll 已加载，未检测到测试插件。'}
 elseif(!$signal){'测试插件已映射，但未收到初始化信号。'}
 else{'插件已启动，但 ssloader.log 未提供本次加载成功的记录。'}
 [pscustomobject]@{passed=$passed;loader=$local;plugin=$plugin;signal=$signal;log=$log
  message="$message PID $($t.processId) / winmm $local / DLL $plugin / 初始化 $signal / ssloader.log $log"}
}
function Invoke-LoaderTrial {
 Write-Host 'StarSketch · Mod Loader 加载验证（不提供绘画功能）'
 if((Read-Host '游戏在主菜单时回车检测。中断后若只需清理，输入 CLEAN') -eq 'CLEAN'){
  Remove-TrialProbe (Read-Host '请输入已退出游戏的安装目录')
  Write-Host '清理检查完成。'
  return
 }
 $target=Get-TrialTarget (Find-StarSketchRunningGame)
 Write-Host "确认 SS-LOAD-003。游戏目录 $($target.root)"
 Write-Host '仅测试 Nexus Mods 的 DLL Mod Loader 1.0.1。工具只添加并清理自己的测试 DLL。'
 if((Read-Host '同意测试请在游戏仍运行时输入 YES，其他输入取消') -ne 'YES'){return}
 Confirm-TrialTarget $target
 Write-Host '现在请保存并完全退出游戏。请勿覆盖任何现有 winmm.dll。'
 Write-Host '需要已确认来自社区加载器的 winmm.dll。来源不明请取消。'
 Write-Host 'https://www.nexusmods.com/orderofthesinkingstar/mods/3?tab=files'
 if((Read-Host '游戏已退出且加载器已就位，请输入 READY 继续') -ne 'READY'){return}
 $trial=Install-TrialProbe $target
 try{
  [void](Read-Host '用 Steam 重开游戏，停在主菜单后按回车检查')
  $result=Get-TrialResult $trial
  Write-Host $result.message
 }finally{
  [void](Read-Host '请保存并完全退出游戏，再回车清理测试插件。若中断可重开工具输入 CLEAN')
  Remove-TrialProbe $trial.root $trial.newFolder
  Write-Host '测试插件已清理。社区加载器由你自行管理。'
 }
}
if($MyInvocation.InvocationName -ne '.'){Invoke-LoaderTrial}
