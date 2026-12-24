[CmdletBinding()]
param([ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+$')][string]$Version='0.4.0',[string]$RuntimeArchive,[string]$OutputDirectory,[string]$CompatibilityBinaryPath,[string]$LoaderBinaryPath,[string]$LocalLoaderArchive,[string]$GitHubLoaderArchive)
$ErrorActionPreference='Stop'
$root=$PSScriptRoot
if(!$OutputDirectory){$OutputDirectory=Join-Path $root 'dist'}
if(!$RuntimeArchive){$RuntimeArchive=Join-Path $root ('dist\StarSketch-'+$Version+'-r67271-test.zip')}
$manifestPath=Join-Path ([IO.Path]::GetDirectoryName($RuntimeArchive)) ('StarSketch-'+$Version+'-manifest.json')
$runtime=Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
if($runtime.version -ne $Version -or (Get-FileHash -LiteralPath $RuntimeArchive).Hash.ToLower() -ne $runtime.archive_sha256){throw 'Runtime package version / SHA256 mismatch.'}
$stage=Join-Path $root ('.local\installer-packages\'+[guid]::NewGuid().ToString('N'))
$payload=Join-Path $stage 'payload'
[IO.Directory]::CreateDirectory($payload) | Out-Null
[IO.Directory]::CreateDirectory($OutputDirectory) | Out-Null
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
$expected=@('dxgi.dll','StarSketch-assets/NotoSerifSC.ttf','使用说明.txt','licenses/Dear-ImGui-MIT.txt','licenses/LLVM.txt','licenses/MinGW-COPYING','licenses/MinGW-COPYING.MinGW-w64.txt','licenses/MinGW-COPYING.MinGW-w64-runtime.txt','licenses/MinGW-COPYING.winpthreads.txt','licenses/OFL-NotoSerifSC.txt','licenses/StarSketch-MIT.txt')
$source=[IO.Compression.ZipFile]::OpenRead($RuntimeArchive)
$files=@()
try{
 if($source.Entries.Count -ne $expected.Count){throw 'Unexpected runtime ZIP contents.'}
 $seen=[Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
 foreach($entry in $source.Entries){
  if($entry.FullName -notin $expected -or !$seen.Add($entry.FullName) -or $entry.Length -gt 50MB){throw 'Unsafe or duplicated runtime ZIP entry.'}
  $path=Join-Path $payload $entry.FullName
  [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path)) | Out-Null
  [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$path,$false)
  $files+=[ordered]@{path=$entry.FullName;sha256=(Get-FileHash -LiteralPath $path).Hash.ToLower()}
 }
}finally{$source.Dispose()}
if((Get-FileHash -LiteralPath (Join-Path $payload 'dxgi.dll')).Hash.ToLower() -ne $runtime.dll_sha256){throw 'Runtime DLL hash mismatch.'}
# Retain released runtimes and the local diagnostics so future packages can update their owned installs.
$known=@($runtime.dll_sha256,'07e47279700465d5c49ea1e611c0bad8a36b711d348716f44f115d33e215af66','4a9d1d5234c37530f9711bd742de91f885525e824399d2a3da3a305abf8d88c3','f6e36facd9a7c6a886e2fa98c20ee45b6062c035e023bdd3ceaaa5080670c0fe','b4c38ace8aa35a6a0bb018b0406ffb3144ce157dde8cec6114d2345af40e44aa','7eda306e0d09619e1287c1f620819ab24cace8121e29b2ddebec724362e967bd','746801158d52be7b83fa7b7f6a82de56af0c5edffc3cec1b54ca0793a0d789bd','e074bbc046d69c9dd5b91dc6ca824790f483204a5c06b8bbbcf7c1d8f8e22cfa','00f9ca07e0f43c349e20e3d8b5546916d2ad00e9945f1a1a897554d6f04e07da','599bd87bd167b0a1c3f3c1b8b1ec7b04c605915e5a7a3891e573a240324e0b37','5651b7b95db5e5e5bf1f9e98affc4fc02bf4fa6d0eec3a02901b52e0dd73397d','7364192d535919c3f2bcefbb7647eed305efd32bb7b8925f7cc6461d4ef59e69','3cc03bb6b8ca22134e6f6e46c28e0bce4acd92a089e728d1adbf9c3024be5b92','fb767808a0389e543af41d3f9496e849ddeda0a1b8b7c8dbc3fb50fa16828617','d8b4cd185bcb01f37bc9477bedcff5370928d1ad95430df33b279086199c8c29','9f7bab48c931d01152a328cea80e3f12537750708c4aae5e1f222066505ad575','4a05fdb377c3c1428431e35cf6e1edec3f55b20e799e49ff4c8ccc185aa292d2','436d902bf0a40873d48ed2baf6c1d0704bf5a7610eb8bfc301b253243b610d7e','7dcdf15b2a6c981e3a692de7d996553ebdfd7c3274afdd1564a6237ec750a278','652291e3b9f2aaf7702a329bf09ed2b37a48f4082511e392e013d1e5ac462d05','6cbe3465f9f84c57b610ce3593f229b8a153fd4baa0cfec7f5095c0b54734711','04a754086178d8521abad4733744e370fc7309bd86846d555a3a7e0c91e82640','cb953493ed4d4c5d8f71f488d5e77f79cb302accdc3a1baa6a9d8cbcfea065da') | Sort-Object -Unique
# Preserve immutable public and earlier local 0.2.1 runtimes for owned upgrades.
$known=@(($known+'f71886e7d4ebc2df4b9ec0bedb047d384d8e1d166fa3621870a6be6b2b96f255'+'c3e3c38ca037fc876a6b2d2a8150207d038a2759a4c251ff3babf30359a19030'+'394766fee125dea644bf4c7de61b7f7a7d7a51bd36ef8b09078205c4e7161c48'+'557a0df9a05ba7bd971889fc55f265110408e986c9a58ae76b90f237e2b571c2') | Sort-Object -Unique)
# Retain the preceding local background-sampling package for owned upgrades.
$known=@(($known+'0890a59fb74379716cb6f7688f152d35b62f61427f0c733f6afbba63db5948b0') | Sort-Object -Unique)
$known=@(($known+'a3b7b0cbac5c51327c1605e9380763d116b7111c6224e898e21eecd5a8cce4be') | Sort-Object -Unique)
$known=@(($known+'82590a876da45f1b574a2870cffd2ee975ccbd8f50397046940136937636fbbf') | Sort-Object -Unique)
$known=@(($known+'aa97a8327860696941f94b6b94429d0d46f0fb34ba64774a6fd762828329a779') | Sort-Object -Unique)
$known=@(($known+'994e464f5a3c47019f20d18d4d6ec58d8a0a3c700f49e8cec0e0ea653c167ccb'+'88b7f6f3b7d3a70e32fdb632297e281ff379fd05ab702a5d2ebbdae03cc2b6a9'+'71526c053d733cea4a91551764dca80b931abe135f204ca229442a486e145828'+'e281f321105650efca5776f11619b3b9adb0a8283d8207048a1682d3b9cc767b') | Sort-Object -Unique)
$known=@(($known+'c6e1c0e9a5d2326a166a5e22c3992c73eab16acc7e6152d37b2f59b690e03d4c'+'8d27d19df9324d34cf1a3646115cfbe58dff7c09d08403b6bf8b146d673c575f') | Sort-Object -Unique)
$known=@(($known+'83281a635a7c53058949f615d72d7c60200da12c99d977d27d2005659adc3b1a') | Sort-Object -Unique)
$known=@(($known+'82d322336c110b1cc8492f45ddd139d35060d3f726735c222c5d15a6deb9448c') | Sort-Object -Unique)
$known=@(($known+'bc6d6fb6a8d3b2a560971aaf683647d3d765683d3fce25a2aa01195e2f716430') | Sort-Object -Unique)
$known=@(($known+'9b193fabc49e819ebb06f700b9c419f2141729b5a3040306e21b8b53a8b67a33') | Sort-Object -Unique)
$known=@(($known+'34e868d12145a154c978d679a1d0cafb8f7a55d4ed103a50cf57e8ad35970312') | Sort-Object -Unique)
$known=@(($known+'e4ba72758e1794c21c26771ff0ba3f67394b1cc5233299ee7d0e840f20416f9c') | Sort-Object -Unique)
$known=@(($known+'c18e356a1e44a21ff573a0d0316a52f0f00d526cb66750af757b38038577c529') | Sort-Object -Unique)
# Retain the verified Preview 6 and ordinary patch builds for owned upgrades.
$known=@(($known+'c18e356a1e44a21ff573a0d0316a52f0f00d526cb66750af757b38038577c529'+'3c6de153310992c1bc1c9f193d68a210dff6d3fa1d616546222f9ee50d0743e5') | Sort-Object -Unique)
$known=@(($known+'af0eb90888d19b41dcb0913ddba8d2ef7ee8128500eafeca2a5d3edf26dc31cb') | Sort-Object -Unique)
$known=@(($known+'4830c6b1f77aeb4171b9156cb29c2f89af43d53036e01167d9132c6674ed6d95') | Sort-Object -Unique)
$known=@(($known+'90f1c4360e624a6ddf09f22134b1ebc98b0d5194da763d6e227ba4536e7a24b6') | Sort-Object -Unique)
$known=@(($known+'e904d71514b340d026a530799051d3eafe5b502c31bc9c782694541103a10dd0') | Sort-Object -Unique)
$known=@(($known+'74409d5cc6f0e0e44bb839adfdb1e9c5d80b1eadda45e6ca3a5c05eaa87d4d5f') | Sort-Object -Unique)
$known=@(($known+'f60178573aca63d04abcf37cd2412c6f60e30beb1feb9acbf0c0d91ad9be1302') | Sort-Object -Unique)
$known=@(($known+'19ddca5a00d4b8d40e59134bfee90f15748d73df42feb1848bbd17aaa62a695c') | Sort-Object -Unique)
$known=@(($known+'bb0417af75097d430a47c24657e479862820b9ee2b74a178f83db556b9675a12') | Sort-Object -Unique)
$known=@(($known+'3ee5b06cc39ebee6374028a149397ed4a910e9652d9fd14f23bccd35722ed590') | Sort-Object -Unique)
$known=@(($known+'d6e5e733596f766c681eeabfd45339b3a26aaa870449040ae87567d991c4b84c') | Sort-Object -Unique)
$known=@(($known+'45e0627ee78c3d280242f1ec211db17bd9b4b5b963715fc6a5ec6d5bd5b35c17') | Sort-Object -Unique)
$known=@(($known+'cdacc866c4a27293bd4b8d7853519fde0180ad642923a7cc2d77ff208d102b94') | Sort-Object -Unique)
$known=@(($known+'3cc23cd34a59aff2d0c82fc5893cbdb757804ab171ced7b014f781bbd883df68') | Sort-Object -Unique)
# Retain local builds for future managed upgrades.
$known=@(($known+'64ed669f9f472c2148af489226a079be6d458e121baeb0c3ddb03bfe7dead2ee') | Sort-Object -Unique)
$known=@(($known+'dccad46258ba5c70e4ed3b49aa6537b10317bcc5a963a7703a7d722f468f57e2') | Sort-Object -Unique)
$known=@(($known+'d2194d230a419a4baeab143ea7d2434d28adf7abb55bc872afe8c9c34c08e10f') | Sort-Object -Unique)
$known=@(($known+'69ae9037d474041e757777303370a586a1e8470e5c763effae05f9419b26113b') | Sort-Object -Unique)
$known=@(($known+'fea939365890a5947158631685eeafb83a350d8f5111341fbafeef1f9ce29f90') | Sort-Object -Unique)
# StarSketch 0.3.4
$known=@(($known+'419dd695679bcd0a195e824c84d736eea216fc0da52b8165460b32ee30e39a06') | Sort-Object -Unique)
# StarSketch 0.3.5
$known=@(($known+'0944a9b459517aa1fe8967331885b16db7b9f1c6e88037f36d0b85b4f890a0bc') | Sort-Object -Unique)
# Local Steam 27423988 compatibility build
$known=@(($known+'dbf2f9f156d1cabc0b72db664cab756f4bc4f22264f65473eff534656b26886f') | Sort-Object -Unique)
# StarSketch 0.3.6
$known=@(($known+'b6407eb90dece1c20c24bfeff5274851f0c909120869efff42da61a4d04d3f0f') | Sort-Object -Unique)
# Local 0.4.0 pen and co-op test build
$known=@(($known+'6bd4b17f04f61861271a194dfaa440de3bafa11b002fe5e82fe5534df8741bcd') | Sort-Object -Unique)
# These path-specific hashes come from verified older installers and identify remnants without a receipt.
$knownRepairFiles=Get-Content -LiteralPath (Join-Path $root 'installer\known-repair-files.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$package=[ordered]@{product='StarSketch';schema=1;version=$Version;known_dll_sha256=@($known);game_exe_sha256=$runtime.game_exe_sha256;files=$files;known_repair_files=$knownRepairFiles}
# Keep the outer ZIP layout compatible with the 0.1.2+ updater. Only our
# plugin is included by default. Bundling requires the original ZIP and an explicit target.
if(!$LoaderBinaryPath){$LoaderBinaryPath=Join-Path $root 'build\StarSketch.dll'}
if(!(Test-Path -LiteralPath $LoaderBinaryPath -PathType Leaf)){throw 'Build the matching StarSketch.dll with ./build.ps1 -LoaderTrial first.'}
$plugin=[IO.File]::ReadAllBytes($LoaderBinaryPath)
$hash=(Get-FileHash -LiteralPath $LoaderBinaryPath).Hash.ToLowerInvariant()
if($plugin.Length -lt 1MB -or $plugin.Length -gt 8MB -or ![Text.Encoding]::ASCII.GetString($plugin).Contains('StarSketch ML | ssloader | CreateDXGIFactory2')){throw 'Not a StarSketch loader build.'}
$buffer=[IO.MemoryStream]::new()
try{
 $gzip=[IO.Compression.GZipStream]::new($buffer,[IO.Compression.CompressionMode]::Compress,$true)
 try{$gzip.Write($plugin,0,$plugin.Length)}finally{$gzip.Dispose()}
 $package.loader_plugin=[ordered]@{sha256=$hash;size=$plugin.Length;gzip_base64=[Convert]::ToBase64String($buffer.ToArray())}
 $package.known_loader_plugins=@('4fcf4133a7efbb2995ec93c2e946baf553af7efd9fd0456dc8fca86768e1f2c1','f14ec6335ae69e2b338127a14e803662b7e98292e1f28242ed0125c0fc36ccc8','deeb558b0522d1566772cb384c20d51c4a40881bdb3750591ebfecc01099d933','df67efa5afa98802cbda777e20bbb321cc085c67ea3ec04298d34f7a2c2dca2e','e7e4a1471297afa7a3395c0b654405f42b3d92e0fbbefb0806a1197e5778b81a',$hash | Sort-Object -Unique)
}finally{$buffer.Dispose()}
$archiveStem='StarSketch-'+$Version+'-installer'
if($CompatibilityBinaryPath){
 if(!(Test-Path -LiteralPath $CompatibilityBinaryPath -PathType Leaf)){throw 'Compatibility executable missing. Run ./build-compatibility.ps1 first.'}
 $compatibility=Join-Path $stage 'StarSketch-Compat.exe'
 Copy-Item -LiteralPath $CompatibilityBinaryPath -Destination $compatibility
 $checksum=(Get-FileHash -LiteralPath $compatibility).Hash.ToLowerInvariant()
 [IO.File]::WriteAllText((Join-Path $stage 'StarSketch-Compat.sha256'),$checksum+[Environment]::NewLine,[Text.Encoding]::ASCII)
 $archiveStem='StarSketch-'+$Version+'-compat-installer'
}
if($LocalLoaderArchive -or $GitHubLoaderArchive){
 # See THIRD_PARTY_NOTICES.md. The specific grant covers StarSketch on GitHub.
 if($LocalLoaderArchive -and $GitHubLoaderArchive){throw 'Choose one archive target.'}
 if($CompatibilityBinaryPath){throw 'Cannot combine the legacy overlay and a bundled loader.'}
 $path=if($GitHubLoaderArchive){$GitHubLoaderArchive}else{$LocalLoaderArchive}
 $sourceZip=Get-Item -LiteralPath $path
 if($sourceZip.Length -ne 24118){throw 'Expected DLL Mod Loader v1.0.1 ZIP.'}
 $bytes=[IO.File]::ReadAllBytes($sourceZip.FullName)
 $sha=[Security.Cryptography.SHA256]::Create()
 try{$digest=[BitConverter]::ToString($sha.ComputeHash($bytes)).Replace('-','')}finally{$sha.Dispose()}
 if($digest -ne '415c92f4a568d0d2995d988c7c5a783bd11d9291ed1355d7a80a9fa52a717b06'){
  throw 'Expected the verified original DLL Mod Loader v1.0.1 ZIP.'
 }
 $package.local_loader_zip=[Convert]::ToBase64String($bytes)
 if($LocalLoaderArchive){$archiveStem='StarSketch-'+$Version+'-local-installer'}
}
[IO.File]::WriteAllText((Join-Path $payload 'StarSketch-package.json'),($package | ConvertTo-Json -Depth 6),[Text.UTF8Encoding]::new($false))
foreach($name in @('StarSketch-Setup.ps1','StarSketch.Installer.psm1','StarSketch-安装卸载.cmd')){Copy-Item -LiteralPath (Join-Path $root ('installer\'+$name)) -Destination (Join-Path $stage $name)}
Copy-Item -LiteralPath (Join-Path $root 'docs\安装工具说明.md') -Destination (Join-Path $stage '安装说明.txt')
# Build a small windowed launcher using the .NET compiler already included with Windows.
$windowsPS=Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$automation=& $windowsPS -NoProfile -Command '[psobject].Assembly.Location'
if($LASTEXITCODE -ne 0 -or !(Test-Path -LiteralPath $automation)){throw 'Windows PowerShell 5.1 assembly missing.'}
$csc=Join-Path $env:SystemRoot 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if(!(Test-Path -LiteralPath $csc)){throw '.NET Framework C# compiler missing.'}
& $csc /nologo /target:winexe /platform:x64 /optimize+ ('/out:'+(Join-Path $stage 'StarSketch-安装卸载.exe')) ('/reference:'+$automation) /reference:System.Windows.Forms.dll (Join-Path $root 'installer\SetupHost.cs')
if($LASTEXITCODE -ne 0){throw 'Graphical launcher compilation failed.'}
$archive=Join-Path $OutputDirectory ($archiveStem+'.zip')
if(Test-Path -LiteralPath $archive){throw 'Installer archive already exists; choose another output directory to preserve it.'}
$stream=[IO.File]::Open($archive,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write,[IO.FileShare]::None)
$zip=[IO.Compression.ZipArchive]::new($stream,[IO.Compression.ZipArchiveMode]::Create,$false,[Text.Encoding]::UTF8)
try{
 foreach($file in Get-ChildItem -LiteralPath $stage -Recurse -File){
  $entryName=$file.FullName.Substring($stage.Length+1).Replace('\','/')
  [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$file.FullName,$entryName,[IO.Compression.CompressionLevel]::Optimal) | Out-Null
 }
}finally{$zip.Dispose();$stream.Dispose()}
$receipt=[ordered]@{version=$Version;archive=[IO.Path]::GetFileName($archive);archive_sha256=(Get-FileHash -LiteralPath $archive).Hash.ToLower();dll_sha256=$runtime.dll_sha256;runtime_archive_sha256=$runtime.archive_sha256}
$receipt | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $OutputDirectory ($archiveStem+'-manifest.json')) -Encoding UTF8
Write-Output $archive
