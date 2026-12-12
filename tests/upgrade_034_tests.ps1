[CmdletBinding()]
param([Parameter(Mandatory)][string]$Previous,[Parameter(Mandatory)][string]$Release)
$ErrorActionPreference='Stop'
Set-StrictMode -Version 2
Add-Type -AssemblyName System.IO.Compression.FileSystem
$run=Join-Path (Get-Location) ('work\upgrade035-'+[guid]::NewGuid().ToString("N").Substring(0,8))
$game=Join-Path $run '测试 游戏'
$old=Join-Path $run 'old'
$manager=Join-Path $game 'StarSketch-Manager'
$zip=Join-Path $Previous 'StarSketch-0.3.4-installer.zip'
if((Get-FileHash -LiteralPath $zip).Hash -ne '5ecfeaadb408036129210fc3db256b4bc6874f01cf2adea28bb71963f331bb1c'){throw 'wrong public build'}
[IO.Compression.ZipFile]::ExtractToDirectory($zip,$old)
[void][IO.Directory]::CreateDirectory($game)
[IO.File]::WriteAllText((Join-Path $game 'sinking_star.exe'),'fixture')
[IO.File]::WriteAllText((Join-Path $game 'keep.txt'),'preserve')
function Check-State($version,$count){
 $r=Get-Content (Join-Path $game 'StarSketch-install.json') -Raw -Encoding UTF8 | ConvertFrom-Json
 if($r.version -ne $version -or $r.files.Count -ne $count){throw "receipt $version $count"}
 foreach($entry in $r.files){if((Get-FileHash -LiteralPath (Join-Path $game $entry.path)).Hash -ne $entry.sha256){throw $entry.path}}
 $ordinary=Test-Path -LiteralPath (Join-Path $game 'dxgi.dll')
 $compatible=Test-Path -LiteralPath (Join-Path $game 'ssmods\StarSketch.dll')
 $loader=Test-Path -LiteralPath (Join-Path $game 'winmm.dll')
 if($ordinary -eq $compatible -or $loader -ne $compatible -or $compatible -ne ($count -eq 16)){throw 'entry conflict'}
 Write-Host "Verified $version with $count hashes"
}
function Use-Installer($where){
 $mod=Import-Module (Join-Path $where 'StarSketch.Installer.psm1') -Force -DisableNameChecking -PassThru -Global
 & $mod {$script:RunningGameProbe={$false}}
 return $mod
}
$m=Use-Installer $old
Install-StarSketch $game (Join-Path $old 'payload') $old | Out-Null
Check-State '0.3.4' 15
Remove-Module $m
$m=Use-Installer $manager
$downloads=@{}
$assets=foreach($name in 'StarSketch-0.3.5-installer.zip','StarSketch-0.3.5-installer-manifest.json'){
 $asset=Get-Item (Join-Path $Release $name)
 $url='https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases/download/v0.3.5/'+$name
 $downloads[$url]=$asset.FullName
 [pscustomobject]@{name=$name;size=$asset.Length;browser_download_url=$url;state='uploaded';digest='sha256:'+(Get-FileHash $asset.FullName).Hash.ToLowerInvariant()}
}
$json=ConvertTo-Json -InputObject @([pscustomobject]@{draft=$false;tag_name='v0.3.5';prerelease=$false;assets=$assets}) -Depth 8
function Mock-Release($mod){
 & $mod {param($files,$meta)
  $script:Downloads=$files;$script:MockApi=$meta
  function script:Read-StarSketchHttp([string]$Address,[long]$Limit,[string]$Destination,[switch]$Head){
   if($Address -eq $script:ReleaseApi){return $script:MockApi}
   [IO.File]::Copy($script:Downloads[$Address],$Destination,$false)
  }
 } $downloads $json
}
Mock-Release $m
$offer=Get-StarSketchUpdate '0.3.4'
if(!$offer.available -or $offer.version -ne '0.3.5'){throw 'no update'}
Install-StarSketchUpdate $game $offer | Out-Null
Check-State '0.3.5' 15
Remove-Module $m
$m=Use-Installer $manager
Mock-Release $m
if((Get-StarSketchUpdate '0.3.5').available){throw 'same version offered'}
$script:prompts=0
$ask={param($heading,$message)$script:prompts++;return $true}
$pick={throw 'unexpected external download'}
$full=$downloads[$offer.archive.browser_download_url]
Invoke-StarSketchModeChange $game $manager $ask $pick $full | Out-Null
if($script:prompts -ne 3){throw 'expected 3 prompts'}
Check-State '0.3.5' 16
$pkg=Get-StarSketchPackage (Join-Path $manager 'StarSketch-package.json')
Uninstall-StarSketch $game $pkg | Out-Null
if((Get-ChildItem -LiteralPath $game -Force -Recurse -File | Sort-Object Name | ForEach-Object Name) -join ',' -ne 'keep.txt,sinking_star.exe'){throw 'uninstall residue'}
Write-Host "PASS 0.3.4 manager -> mocked 0.3.5 upgrade -> standalone switch -> uninstall $run"
