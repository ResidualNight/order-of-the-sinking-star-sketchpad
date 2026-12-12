[CmdletBinding()]
param([Parameter(Mandatory)][string]$WorkRoot,[string]$CommunityLoader)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
. (Join-Path $WorkRoot 'extracted\Test-StarSketchLoader.ps1')
$passed=[Collections.Generic.List[string]]::new()
function Assert-Probe([bool]$Condition,[string]$Case){
 if(!$Condition){throw "Failed: $Case"}
 $passed.Add($Case)
}
function Assert-Rejected([scriptblock]$Action,[string]$Pattern,[string]$Case){
 $failure=''
 try{& $Action | Out-Null}catch{$failure=$_.Exception.Message}
 Assert-Probe ($failure -match $Pattern) "$Case ($failure)"
}
function Start-Fixture([string]$Path,[string]$Mode){
 $info=[Diagnostics.ProcessStartInfo]::new()
 $info.FileName=$Path
 $info.WorkingDirectory=Split-Path -Parent $Path
 $info.Arguments=$Mode
 $info.RedirectStandardInput=$true
 $info.RedirectStandardOutput=$true
 $info.UseShellExecute=$false
 $info.CreateNoWindow=$true
 $process=[Diagnostics.Process]::Start($info)
 $ready=$process.StandardOutput.ReadLineAsync()
 if(!$ready.Wait(10000) -or $ready.Result -ne 'ready'){
  if(!$process.HasExited){$process.Kill()}
  $process.WaitForExit()
  throw "Fixture startup failed ($Mode), code $($process.ExitCode)"
 }
 return $process
}
function Stop-Fixture($Process){
 try{
  $Process.StandardInput.WriteLine()
  if(!$Process.WaitForExit(5000)){$Process.Kill();throw 'Fixture did not exit'}
  if($Process.ExitCode){throw "Fixture exit $($Process.ExitCode)"}
 }finally{$Process.Dispose()}
}
function Get-OrdinaryDigest([string]$Folder){
 $state=Get-Content -LiteralPath (Join-Path $Folder 'StarSketch-install.json') -Encoding UTF8 -Raw | ConvertFrom-Json
 if($state.files.Count -ne 15){throw 'Wrong ownership count'}
 $hashes=foreach($file in $state.files){Get-CheckedHash (Join-Path $Folder $file.path)}
 return (($hashes -join '/')+'/'+(Get-TrialIdentity $Folder))
}
Assert-TrialStopped
$game=Join-Path $WorkRoot '游戏 fixture'
[void][IO.Directory]::CreateDirectory($game)
$exe=Join-Path $game 'sinking_star.exe'
$ordinary=Join-Path $WorkRoot 'ordinary'
$loaderPath=Join-Path $game 'winmm.dll'
$probePath=Get-ProbePath $game
$logPath=Join-Path $game 'ssloader.log'
Copy-Item -LiteralPath (Join-Path $WorkRoot 'host.exe') -Destination $exe
Install-StarSketch $game (Join-Path $ordinary 'payload') $ordinary | Out-Null
$before=Get-OrdinaryDigest $game
Assert-Rejected {Get-TrialTarget $game} '未确认' 'stopped game cannot authorize'
$normal=Start-Fixture $exe normal
try{
 Assert-Rejected {Get-TrialTarget $game} 'SS-LOAD-005|游戏已加载草稿纸' 'real ordinary 0.3.4 module is not eligible'
 Assert-Probe (!(Test-Path -LiteralPath $probePath)) 'normal check left no probe'
}finally{Stop-Fixture $normal}
$running=Start-Fixture $exe plain
try{
 $target=Get-TrialTarget (Find-StarSketchRunningGame)
 Assert-Probe ($target.processId -eq $running.Id) 'live system-only DXGI yields bound target'
 Confirm-TrialTarget $target
 Assert-Rejected {Install-TrialProbe $target} 'SS-INSTALL-019' 'active game cannot be changed'
 $wrong=$target.PSObject.Copy()
 $wrong.created--
 Assert-Rejected {Confirm-TrialTarget $wrong} '发生变化' 'PID reuse rejected'
 $receipt=Join-Path $game 'StarSketch-install.json'
 $previous=[IO.File]::GetLastWriteTimeUtc($receipt)
 [IO.File]::SetLastWriteTimeUtc($receipt,[DateTime]::UtcNow.AddMinutes(1))
 Assert-Rejected {Get-TrialTarget $game} '安装时间' 'late install rejected'
 [IO.File]::SetLastWriteTimeUtc($receipt,$previous)
}finally{Stop-Fixture $running}
Assert-Rejected {Install-TrialProbe $target} '缺少社区' 'no loader no install'
[IO.File]::WriteAllText($loaderPath,'inert test file, not a loader')
$wrong=$target.PSObject.Copy()
$wrong.identity='other'
Assert-Rejected {Install-TrialProbe $wrong} '普通版或游戏' 'changed installation rejected'
Assert-Rejected {Install-TrialProbe $target} '已验证的社区加载器不一致' 'unrelated winmm preserved'
Assert-Probe (!(Test-Path -LiteralPath $probePath)) 'unrecognized loader did not create a probe'
# Accept only the inert file for the synthetic checks. Restore before any external test.
$realHash=$expectedLoaderHash
$expectedLoaderHash=Get-CheckedHash $loaderPath
$trial=Install-TrialProbe $target
Assert-Probe ($trial.newFolder -and (Get-CheckedHash $probePath) -eq $probeHash) 'copy verified, new folder'
Assert-Rejected {Install-TrialProbe $target} '已有文件' 'existing probe never overwritten'
$running=Start-Fixture $exe probe
$attachedPid=$running.Id
try{
 $result=Get-TrialResult $trial
 Assert-Probe ($result.plugin -and $result.signal -and !$result.loader -and !$result.passed) 'actual plugin attaches, missing loader not passed'
 Assert-Rejected {Remove-TrialProbe $game} 'SS-INSTALL-019' 'running cleanup refused'
 $snapshot=& $installer {param($p) Get-StarSketchDxgiSnapshot $p} $exe
 # Enrich only the module list for synthetic loader cases. No dummy winmm code runs.
 $snapshot.modules=@($snapshot.modules)+@([pscustomobject]@{ModuleName='winmm.dll';FileName=$loaderPath})
 & $installer {param($s) $script:fixtureSnapshot=$s;function script:Get-StarSketchDxgiSnapshot {return $script:fixtureSnapshot}} $snapshot
 [IO.File]::WriteAllText($logPath,"StarSketch.LoaderProbe.dll: loaded (0)")
 [IO.File]::SetLastWriteTimeUtc($logPath,[DateTime]::UtcNow.AddDays(-1))
 $stale=Get-TrialResult $trial
 Assert-Probe (!$stale.passed -and $stale.log -eq 'stale') 'stale log cannot pass'
 [IO.File]::WriteAllText($logPath,'StarSketch.LoaderProbe.dll: FAILED (126)')
 $failed=Get-TrialResult $trial
 Assert-Probe (!$failed.passed -and $failed.log -eq 'failed 126') 'loader error captured'
 [IO.File]::WriteAllText($logPath,"other.dll: loaded (0)")
 Assert-Probe (!(Get-TrialResult $trial).passed) 'other plugin not accepted'
 [IO.File]::WriteAllLines($logPath,@('StarSketch.LoaderProbe.dll: loaded (0)','1 mod(s)'))
 Assert-Probe ((Get-TrialResult $trial).passed) 'synthetic loader evidence + real probe accepted'
 $copy=$trial.PSObject.Copy()
 $copy.since=$snapshot.started.ToFileTimeUtc()
 Assert-Rejected {Get-TrialResult $copy} '重新启动' 'pre-install process rejected'
 [IO.File]::WriteAllText($logPath,('x'*65537))
 Assert-Probe (!(Get-TrialResult $trial).passed) 'oversized log ignored'
 $snapshot.dxgi=@((Join-Path $game 'dxgi.dll'))
 Assert-Rejected {Get-TrialTarget $game} '未确认' 'normal DXGI cannot authorize'
 $snapshot.dxgi=@((Join-Path $game 'other\dxgi.dll'))
 Assert-Rejected {Get-TrialTarget $game} '未确认' 'other DXGI cannot authorize'
}finally{Stop-Fixture $running}
$installer=Import-Module (Join-Path $WorkRoot 'extracted\StarSketch.Installer.psm1') -PassThru -Force -DisableNameChecking
Assert-Probe (!(Test-ProbeSignal $attachedPid)) 'probe event gone after process exit'
Remove-TrialProbe $game $trial.newFolder
Assert-Probe (!(Test-Path -LiteralPath (Split-Path -Parent $probePath))) 'created empty folder removed'
[void][IO.Directory]::CreateDirectory((Split-Path -Parent $probePath))
[IO.File]::WriteAllText($probePath,'different')
Assert-Rejected {Remove-TrialProbe $game} '已保留' 'unknown plugin protected'
Assert-Probe ([IO.File]::ReadAllText($probePath) -eq 'different') 'same-name content preserved'
Assert-Probe ((Get-OrdinaryDigest $game) -eq $before) '15 owned files, receipt and EXE unchanged'
$expectedLoaderHash=$realHash
if($CommunityLoader){
 # Separate directory, never mix synthetic evidence with the real loader.
 $real=Join-Path $WorkRoot 'community'
 [void][IO.Directory]::CreateDirectory($real)
 $realExe=Join-Path $real 'sinking_star.exe'
 Copy-Item -LiteralPath (Join-Path $WorkRoot 'community-host.exe') -Destination $realExe
 Install-StarSketch $real (Join-Path $ordinary 'payload') $ordinary | Out-Null
 $digestBefore=Get-OrdinaryDigest $real
 $initial=Start-Fixture $realExe community
 try{$bound=Get-TrialTarget $real;Confirm-TrialTarget $bound}finally{Stop-Fixture $initial}
 Copy-Item -LiteralPath $CommunityLoader -Destination (Join-Path $real 'winmm.dll')
 $localLoader=Join-Path $real 'winmm.dll'
 Assert-Probe ((Get-CheckedHash $localLoader) -ceq $expectedLoaderHash) 'community DLL identity before startup'
 $realTrial=Install-TrialProbe $bound
 try{
  $active=Start-Fixture $realExe community
  try{
   $live=Get-TrialResult $realTrial
   Write-Host $live.message
   Assert-Probe $live.passed 'external community loader loads actual plugin in isolated host'
  }finally{Stop-Fixture $active}
 }finally{Remove-TrialProbe $real $realTrial.newFolder}
 Assert-Probe (!(Test-Path -LiteralPath $realTrial.path)) 'real probe removed after exit'
 Assert-Probe ((Get-CheckedHash $localLoader) -ceq $expectedLoaderHash) 'community DLL unchanged'
 $control=Start-Fixture $realExe normal
 try{
  $snap=& $installer {param($p) Get-StarSketchDxgiSnapshot $p} $realExe
  $paths=@($snap.modules | ForEach-Object FileName)
  Assert-Probe (($localLoader -in $paths) -and ($realTrial.path -notin $paths) -and !(Test-ProbeSignal $control.Id)) 'community loader present, probe inactive after cleanup'
  Assert-Rejected {Get-TrialTarget $real} 'SS-LOAD-005|游戏已加载草稿纸' 'local DXGI with community loader does not authorize'
 }finally{Stop-Fixture $control}
 Assert-Probe ((Get-OrdinaryDigest $real) -eq $digestBefore) 'real loader preserved 15 ordinary files, receipt and host EXE'
}
$passed | Set-Content -LiteralPath (Join-Path $WorkRoot 'test-results.txt') -Encoding UTF8
Write-Host "$($passed.Count) assertions passed. External loader tested: $([bool]$CommunityLoader)"
