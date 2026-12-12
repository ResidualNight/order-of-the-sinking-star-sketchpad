[CmdletBinding()]
param([Parameter(Mandatory)][string]$InstallerArchive,[string]$LoaderArchive,[string]$UpdateArchive,[string]$WorkRoot=$env:TEMP)
Set-StrictMode -Version 2
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$run=Join-Path $WorkRoot ('mli-'+[guid]::NewGuid().ToString('N').Substring(0,7))
$bundle=Join-Path $run 'setup'
$payload=Join-Path $bundle 'payload'
[IO.Compression.ZipFile]::ExtractToDirectory($InstallerArchive,$bundle)
$module=Import-Module (Join-Path $bundle 'StarSketch.Installer.psm1') -DisableNameChecking -Force -PassThru
$package=Get-StarSketchPackage (Join-Path $payload 'StarSketch-package.json')
$script:cases=[Collections.Generic.List[string]]::new()
function Check([bool]$Ok,[string]$Name){if(!$Ok){throw "FAIL $Name"};$script:cases.Add($Name)}
function Refuse([scriptblock]$What,[string]$Code){
 $problem=''
 try{& $What|Out-Null}catch{$problem=$_.Exception.Message}
 Check ($problem.Contains($Code)) "expected $Code, got $problem"
}
function Digest([string]$Dir){
 $items=foreach($item in Get-ChildItem -LiteralPath $Dir -Recurse -Force -File){
  $item.FullName.Substring($Dir.Length)+' '+(Get-FileHash -LiteralPath $item.FullName).Hash
 }
 return ($items -join '|')
}
function FileAt([string]$Relative){Join-Path $game $Relative}
function Exists([string]$Relative){Test-Path -LiteralPath (FileAt $Relative)}
function New-Game([string]$Name){
 $dir=Join-Path $run $Name
 [void][IO.Directory]::CreateDirectory($dir)
 [IO.File]::WriteAllText((Join-Path $dir 'sinking_star.exe'),'inert game fixture')
 [IO.File]::WriteAllText((Join-Path $dir 'saved game.txt'),'preserve')
 return $dir
}
function Check-Receipt([int]$Count){
 $receipt=Get-Content -Raw -Encoding UTF8 -LiteralPath (FileAt 'StarSketch-install.json')|ConvertFrom-Json
 Check ($receipt.files.Count -eq $Count) "receipt $Count"
 foreach($entry in $receipt.files){if((Get-FileHash -LiteralPath (FileAt $entry.path)).Hash -ne $entry.sha256){throw "Bad hash $($entry.path)"}}
 Check (Exists 'saved game.txt') 'saved game preserved'
}
function Ordinary {Install-StarSketch $game $payload $bundle|Out-Null}
function Change {Invoke-StarSketchModeChange $game $bundle $answer $selectZip}
$script:reject=0;$script:questions=[Collections.Generic.List[string]]::new()
$answer={param($caption,$text)$script:questions.Add("$caption $text");return $script:questions.Count -ne $script:reject}
$embedded=[bool]$package.PSObject.Properties['local_loader_zip']
if(!$embedded -and !$LoaderArchive){throw 'This installer needs -LoaderArchive for tests.'}
$selectZip={if($embedded){throw 'Bundled installer unexpectedly requested a loader ZIP'};return $LoaderArchive}
& $module {
 $script:RunningGameProbe={$false}
 $script:systemOnly=$false
 function script:Get-StarSketchDxgiSnapshot($exe){
  if(!$script:systemOnly){return [pscustomobject]@{state='not_running'}}
  return [pscustomobject]@{state='running';processId=245;started=[datetime]::UtcNow;dxgi=@((Join-Path ([Environment]::SystemDirectory) 'dxgi.dll'));modules=@()}
 }
}
$game=New-Game '中文 目录'
Refuse {Change} 'SS-INSTALL-045'
Ordinary
Check-Receipt 15
Check ((Exists 'dxgi.dll') -and !(Exists 'ssmods') -and !(Exists 'winmm.dll')) 'ordinary first install'
$before=Digest $game
foreach($i in 1..3){
 $script:reject=$i;$script:questions.Clear()
 $result=Change
 Check ($result.cancelled -and $questions.Count -eq $i -and (Digest $game) -eq $before) "cancel at $i untouched"
}
$script:reject=0
Check ($questions[0].Contains('没有检测到') -and $questions[2].Contains('删除普通版 dxgi.dll')) 'manual path explains removal'
if($embedded){
 Check ($questions[2].Contains('自动安装已校验的内置 Mod Loader')) 'bundled final prompt'
 $meta=Join-Path $payload 'StarSketch-package.json'
 $originalMeta=[IO.File]::ReadAllBytes($meta)
 try{
  $bad=[IO.File]::ReadAllText($meta).Replace($package.local_loader_zip,'QUJD')
  [IO.File]::WriteAllText($meta,$bad,[Text.UTF8Encoding]::new($false))
  Refuse {Change} 'SS-INSTALL-042'
  Check ((Digest $game) -eq $before) 'corrupt bundle leaves ordinary installation intact'
 }finally{[IO.File]::WriteAllBytes($meta,$originalMeta)}
}else{
 Check ((Invoke-StarSketchModeChange $game $bundle $answer {return $null}).cancelled) 'cancel file choice'
 Refuse {Invoke-StarSketchModeChange $game $bundle $answer {$InstallerArchive}} 'SS-INSTALL-042'
}
& $module {$script:RunningGameProbe={$true}}
Refuse {Change} 'SS-INSTALL-019'
& $module {$script:RunningGameProbe={$false}}
[IO.File]::WriteAllText((FileAt 'winmm.dll'),'another mod')
Refuse {Change} 'SS-INSTALL-042'
Check ([IO.File]::ReadAllText((FileAt 'winmm.dll')) -eq 'another mod') 'foreign loader preserved'
[IO.File]::Move((FileAt 'winmm.dll'),(Join-Path $run 'foreign.tmp'))
[void][IO.Directory]::CreateDirectory((FileAt 'ssmods\sub'))
[IO.File]::WriteAllText((FileAt 'ssmods\sub\other.dll'),'unknown')
Refuse {Change} 'SS-INSTALL-046'
[IO.File]::Move((FileAt 'ssmods\sub\other.dll'),(Join-Path $run 'other.tmp'))
$stale={param($heading,$msg)if($heading.StartsWith('3/3')){[IO.File]::AppendAllText((FileAt 'sinking_star.exe'),'changed')};return $true}
Refuse {Invoke-StarSketchModeChange $game $bundle $stale $selectZip} 'SS-INSTALL-044'
[IO.File]::WriteAllText((FileAt 'sinking_star.exe'),'inert game fixture')
Check ((Digest $game) -eq $before) 'no writes after refusals'
function Test-Rollback{
 $prior=Digest $game
 & $module {
  $script:saveCommit=(Get-Item Function:Commit-StarSketchFile).ScriptBlock
  function script:Commit-StarSketchFile($Source,$Target){
   if([IO.Path]::GetFileName($Target) -eq 'StarSketch-install.json'){throw 'simulated receipt failure'}
   & $script:saveCommit $Source $Target
  }
 }
 try{Refuse {Change} 'SS-INSTALL-032'}finally{& $module {Set-Item Function:script:Commit-StarSketchFile $script:saveCommit}}
 Check ((Digest $game) -eq $prior) 'rollback restored exact previous mode'
}
Test-Rollback
# A third-party replacement must never be removed by the manual entry.
$normal=FileAt 'dxgi.dll'
$original=[IO.File]::ReadAllBytes($normal)
[IO.File]::WriteAllText($normal,'not StarSketch')
$replaced=Digest $game
$refusedForeign=$false
try{Change|Out-Null}catch{$refusedForeign=$_.Exception.Message -match '\[SS-INSTALL-\d+\]'}
Check ($refusedForeign -and (Digest $game) -eq $replaced) 'manual switch protects another dxgi.dll'
[IO.File]::WriteAllBytes($normal,$original)
& $module {$script:systemOnly=$true}
$questions.Clear()
& $module {
 $script:pluginOrderVerified=$false
 $script:originalCommit=(Get-Item Function:Commit-StarSketchFile).ScriptBlock
 function script:Commit-StarSketchFile($Source,$Target){
  if([IO.Path]::GetFileName($Target) -eq 'StarSketch.dll'){
   $dir=[IO.Path]::GetDirectoryName([IO.Path]::GetDirectoryName($Target))
   if([IO.File]::Exists((Join-Path $dir 'dxgi.dll'))){throw 'both entries active'}
   $script:pluginOrderVerified=$true
  }
  & $script:originalCommit $Source $Target
 }
}
try{$changed=Change}finally{& $module {Set-Item Function:script:Commit-StarSketchFile $script:originalCommit}}
Check (& $module {$script:pluginOrderVerified}) 'ordinary DLL removed before plugin commit'
Check ($questions.Count -eq 3 -and $questions[0].Contains('检测到 SS-LOAD-003，')) 'SS-LOAD-003 still requires every confirmation'
& $module {$script:systemOnly=$false}
Check ($changed.installation -eq 'loader' -and !(Exists 'dxgi.dll') -and (Exists 'winmm.dll') -and (Exists 'ssmods\StarSketch.dll')) 'exactly one active entry'
Check-Receipt 16
Check ((Get-StarSketchStatus $game $package -CheckLoad).installation -eq 'loader') 'detect loader'
if($embedded){
 Check ((Get-FileHash -LiteralPath (FileAt 'winmm.dll')).Hash -eq '6ba0ce7b05d800fd67cdcf3d2187a959e217cbefff445250ab9e988fb93cc7ab') 'verified community loader identity'
 [IO.File]::Move((FileAt 'winmm.dll'),(Join-Path $run 'missing-loader.bin'))
 Ordinary
 Check-Receipt 16
 Check ((Exists 'winmm.dll') -and !(Exists 'dxgi.dll')) 'offline repair restores owned loader only'
}
$existing=Join-Path $run 'existing.bin'
Copy-Item -LiteralPath (FileAt 'winmm.dll') -Destination $existing
Test-Rollback
# Exercise the actual update transaction against a simulated earlier loader
# receipt. Use the final packaged ZIP and its manifest, with no network access.
$receiptPath=FileAt 'StarSketch-install.json'
$old=Get-Content -Raw -Encoding UTF8 -LiteralPath $receiptPath|ConvertFrom-Json
$old.version='0.3.3'
$old|ConvertTo-Json -Depth 10|Set-Content -Encoding UTF8 -LiteralPath $receiptPath
$tag='v'+$package.version
$downloadRoot=(& $module {$script:ReleaseRoot})+'/download/'+$tag+'/'
$downloads=@{}
function Mock-Asset([string]$Path){
 $asset=Get-Item -LiteralPath $Path
 $address=$downloadRoot+$asset.Name
 $downloads[$address]=$asset.FullName
 return [pscustomobject]@{name=$asset.Name;size=$asset.Length;state='uploaded';browser_download_url=$address;digest='sha256:'+(Get-FileHash -LiteralPath $Path).Hash.ToLowerInvariant()}
}
if(!$UpdateArchive){$UpdateArchive=$InstallerArchive}
$offer=[pscustomobject]@{available=$true;tag=$tag;version=$package.version;archive=Mock-Asset $UpdateArchive;receipt=Mock-Asset (Join-Path (Split-Path -Parent $UpdateArchive) ([IO.Path]::GetFileNameWithoutExtension($UpdateArchive)+'-manifest.json'))}
& $module {
 param($files)
 $script:downloads=$files
 function script:Read-StarSketchHttp([string]$Address,[long]$Limit,[string]$Destination){
  [IO.File]::Copy($script:downloads[$Address],$Destination,$false)
 }
} $downloads
$updated=Install-StarSketchUpdate $game $offer
Check ($updated.installation -eq 'loader' -and $updated.version -eq $package.version -and !(Exists 'dxgi.dll') -and (Exists 'ssmods\StarSketch.dll')) 'downloaded update preserves loader'
Check-Receipt 16
Ordinary
Check (!(Exists 'dxgi.dll') -and (Exists 'ssmods\StarSketch.dll')) 'ordinary upgrade keeps loader'
[IO.File]::Move((FileAt 'ssmods\StarSketch.dll'),(Join-Path $run 'missing.bin'))
Ordinary
Check-Receipt 16
$manager=FileAt 'StarSketch-Manager'
$refused=Invoke-StarSketchModeChange $game $manager {return $false} $selectZip $InstallerArchive
Check ($refused.cancelled -and !(Exists 'dxgi.dll')) 'cancel restore in standalone manager'
$restored=Invoke-StarSketchModeChange $game $manager $answer $selectZip $InstallerArchive
Check ((Exists 'dxgi.dll') -and !(Exists 'winmm.dll') -and !(Exists 'ssmods\StarSketch.dll')) 'restore standalone'
Check-Receipt 15
Copy-Item -LiteralPath $existing -Destination (FileAt 'winmm.dll')
$changed=Invoke-StarSketchModeChange $game $bundle $answer {throw 'do not ask for a second loader'}
Check-Receipt 15
Uninstall-StarSketch $game $package|Out-Null
Check ((Exists 'winmm.dll') -and !(Exists 'ssmods\StarSketch.dll') -and !(Exists 'dxgi.dll')) 'uninstall preserves shared loader'
$game=New-Game 'clean'
Ordinary
$changed=Change
Check ($changed.installation -eq 'loader' -and !(Exists 'dxgi.dll')) 'manual confirmed activation'
Uninstall-StarSketch $game $package|Out-Null
Check (!(Exists 'winmm.dll') -and !(Exists 'ssmods\StarSketch.dll') -and !(Exists 'dxgi.dll')) 'uninstall both owned files'
Ordinary
$changed=Change
[IO.File]::WriteAllText((FileAt 'ssmods\independent.dll'),'other')
$restored=Change
Check ((Exists 'dxgi.dll') -and (Exists 'winmm.dll') -and (Exists 'ssmods\independent.dll') -and !(Exists 'ssmods\StarSketch.dll')) 'later shared loader and independent mod retained'
$script:cases|Set-Content -LiteralPath (Join-Path $run 'results.txt') -Encoding UTF8
Write-Host "PASS $($cases.Count) loader checks $run"
