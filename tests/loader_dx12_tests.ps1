[CmdletBinding()]
param([Parameter(Mandatory)][string]$LoaderArchive,[Parameter(Mandatory)][string]$OrdinaryArchive,[Parameter(Mandatory)][string]$ToolchainPath)
Set-StrictMode -Version 2
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
$trial=Join-Path $env:TEMP ('ml-'+[guid]::NewGuid().ToString('N').Substring(0,10))
[void][IO.Directory]::CreateDirectory((Join-Path $trial 'ssmods'))
[void][IO.Directory]::CreateDirectory((Join-Path $trial 'StarSketch-assets'))
$exe=Join-Path $trial 'sinking_star.exe'
& (Join-Path $ToolchainPath 'bin\clang++.exe') -std=c++17 -static -O2 -fms-extensions (Join-Path $PSScriptRoot 'loader_dx12_host.cpp') -lwinmm -ldxgi -ld3d12 -luser32 -o $exe
if($LASTEXITCODE){throw 'Host compilation failed'}
$loader=Join-Path $trial 'winmm.dll'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip=[IO.Compression.ZipFile]::OpenRead($LoaderArchive)
try{[IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry('winmm.dll'),$loader,$false)}finally{$zip.Dispose()}
if((Get-FileHash -LiteralPath $loader).Hash -ne '6BA0CE7B05D800FD67CDCF3D2187A959E217CBEFFF445250AB9E988FB93CC7AB'){throw 'Unexpected loader'}
Copy-Item -LiteralPath (Join-Path $root 'build\StarSketch.dll') -Destination (Join-Path $trial 'ssmods\StarSketch.dll')
Copy-Item -LiteralPath (Join-Path $root 'assets\NotoSerifSC.ttf') -Destination (Join-Path $trial 'StarSketch-assets\NotoSerifSC.ttf')
function Invoke-Fixture([string]$Mode){
 $info=[Diagnostics.ProcessStartInfo]::new($exe,$Mode)
 $info.WorkingDirectory=$trial
 $info.CreateNoWindow=$true
 $info.UseShellExecute=$false
 $info.RedirectStandardOutput=$true
 $info.EnvironmentVariables['LOCALAPPDATA']=$trial
 $proc=[Diagnostics.Process]::Start($info)
 try{
  if(!$proc.WaitForExit(35000)){$proc.Kill();throw 'DX12 host timed out'}
  $proc.StandardOutput.ReadToEnd()
  Get-Content -LiteralPath (Join-Path $trial 'ssloader.log') -Encoding UTF8
  if(Test-Path -LiteralPath (Join-Path $trial 'StarSketch.log')){Get-Content -LiteralPath (Join-Path $trial 'StarSketch.log') -Encoding UTF8 -Tail 14}
  if($proc.ExitCode){throw "Fixture $Mode failed: $($proc.ExitCode)"}
 }finally{$proc.Dispose()}
}
Invoke-Fixture 'render'
Get-Content -LiteralPath (Join-Path $trial 'frame-check.txt') -Encoding ASCII
$log=[IO.File]::ReadAllText((Join-Path $trial 'StarSketch.log'))
foreach($marker in 'StarSketch ML | ssloader','D3D12 swapchain attached','UI initialized','Render initialized: 800x450','Render initialized: 640x360'){
 if(!$log.Contains($marker)){throw "Missing $marker"}
}
if($log -match '\[SS-(DX12|HOOK)-'){throw 'Overlay failed'}
if(!([IO.File]::ReadAllText((Join-Path $trial 'ssloader.log')) -match 'StarSketch\.dll: loaded \(0\)')){throw 'Loader did not confirm'}
# Conflict test uses the real ordinary DLL, no simulated game or desktop input.
$zip=[IO.Compression.ZipFile]::OpenRead($OrdinaryArchive)
$ordinary=Join-Path $trial 'dxgi.dll'
try{[IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry('payload/dxgi.dll'),$ordinary,$false)}finally{$zip.Dispose()}
if((Get-FileHash -LiteralPath $ordinary).Hash -ne (Get-FileHash -LiteralPath (Join-Path $root 'build\dxgi.dll')).Hash){throw 'Unexpected ordinary DLL'}
Invoke-Fixture 'conflict'
if(!([IO.File]::ReadAllText((Join-Path $trial 'ssloader.log')) -match 'StarSketch\.dll: FAILED \(1114\)')){throw 'Conflict refusal missing'}
if([IO.File]::ReadAllText((Join-Path $trial 'StarSketch.log')) -ne $log){throw 'Both paths started'}
Write-Host 'PASS: community loader, DX12 UI, resize and ordinary-DLL conflict guard'
