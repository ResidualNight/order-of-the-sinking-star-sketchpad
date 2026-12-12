[CmdletBinding()]
param(
 [Parameter(Mandatory)][string]$InstallerArchive,
 [string]$ToolchainPath=(Join-Path $PSScriptRoot 'tools\llvm-mingw-20251021-ucrt-x86_64'),
 [string]$CommunityLoader
)
Set-StrictMode -Version 2
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
$compiler=Join-Path $ToolchainPath 'bin\clang++.exe'
$archive=(Get-Item -LiteralPath $InstallerArchive).FullName
if((Get-FileHash -LiteralPath $archive).Hash -ne '5ecfeaadb408036129210fc3db256b4bc6874f01cf2adea28bb71963f331bb1c'){
 throw 'Expected the unmodified StarSketch 0.3.4 installer ZIP.'
}
$run=Join-Path $root ('work\loader-probe-'+[guid]::NewGuid().ToString('N'))
$bundle=Join-Path $run 'bundle'
[void][IO.Directory]::CreateDirectory($bundle)
$flags=@('-std=c++17','-Os','-Wall','-Wextra','-Werror','-Wl,--no-insert-timestamp')
$probe=Join-Path $bundle 'StarSketch.LoaderProbe.dll'
& $compiler @flags -shared -nostdlib '-Wl,--entry,DllMain' (Join-Path $root 'src\loader_probe.cpp') -lkernel32 -o $probe
if($LASTEXITCODE){throw 'Probe build failed'}
$digest=(Get-FileHash -LiteralPath $probe).Hash.ToLowerInvariant()
$hostSource=Join-Path $root 'tests\loader_probe_host.cpp'
& $compiler @flags -static -municode $hostSource -o (Join-Path $run 'host.exe')
if($LASTEXITCODE){throw 'Test host build failed'}
if($CommunityLoader){
 & $compiler @flags -static -municode -DCOMMUNITY_LOADER $hostSource -lwinmm -o (Join-Path $run 'community-host.exe')
 if($LASTEXITCODE){throw 'Community test host build failed'}
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::ExtractToDirectory($archive,(Join-Path $run 'ordinary'))
Copy-Item -LiteralPath (Join-Path $run 'ordinary\payload\StarSketch-package.json') -Destination $bundle
foreach($name in 'StarSketch.Installer.psm1','StarSketch-LoaderProbe.cmd'){
 Copy-Item -LiteralPath (Join-Path $root "installer\$name") -Destination $bundle
}
$scriptPath='Test-StarSketchLoader.ps1'
$scriptText=[IO.File]::ReadAllText((Join-Path $root "installer\$scriptPath")).Replace('@PROBE_HASH@',$digest)
[IO.File]::WriteAllText((Join-Path $bundle $scriptPath),$scriptText,[Text.UTF8Encoding]::new($true))
Copy-Item -LiteralPath (Join-Path $root 'LICENSE') -Destination $bundle
Copy-Item -LiteralPath (Join-Path $root 'docs\ModLoader验证.md') -Destination (Join-Path $bundle 'README.txt')
$dist=Join-Path $root ('dist\'+[IO.Path]::GetFileName($run))
$zip=Join-Path $run 'StarSketch-0.3.4-loader-probe.zip'
[IO.Compression.ZipFile]::CreateFromDirectory($bundle,$zip)
[IO.Compression.ZipFile]::ExtractToDirectory($zip,(Join-Path $run 'extracted'))
& (Join-Path $root 'tests\loader_probe_tests.ps1') -WorkRoot $run -CommunityLoader $CommunityLoader
if(!$?){throw 'Probe tests failed'}
[void][IO.Directory]::CreateDirectory($dist)
$final=Join-Path $dist ([IO.Path]::GetFileName($zip))
[IO.File]::Move($zip,$final)
Get-FileHash -LiteralPath $final | Format-List
Write-Host "Evidence: $run"
