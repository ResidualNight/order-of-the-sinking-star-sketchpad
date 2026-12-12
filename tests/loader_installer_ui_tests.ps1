[CmdletBinding()]
param([Parameter(Mandatory)][string]$InstallerArchive,[string]$LoaderArchive,[string]$WorkRoot=$env:TEMP)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
$root=Join-Path $WorkRoot ('ml-ui-'+[guid]::NewGuid().ToString('N').Substring(0,8))
$fixture=Join-Path $root 'fixture'
[void][IO.Directory]::CreateDirectory($fixture)
[IO.File]::WriteAllText((Join-Path $fixture 'sinking_star.exe'),'not executable')
[IO.Compression.ZipFile]::ExtractToDirectory($InstallerArchive,$root)
$setup=Join-Path $root 'StarSketch-Setup.ps1'
$ui=[IO.File]::ReadAllText($setup)
# Use the shipped WinForms controls and event handlers. Stub the two OS dialogs
# and automatic network check only in this disposable copy of the UI.
$dialog='return [Windows.Forms.MessageBox]::Show($form,$Question,$Heading,[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Warning,[Windows.Forms.MessageBoxDefaultButton]::Button2) -eq [Windows.Forms.DialogResult]::Yes'
if(!$ui.Contains($dialog)){throw 'Missing default-No confirmation dialog'}
$ui=$ui.Replace($dialog,'$script:steps.Add($Heading);return $script:steps.Count -ne $script:stopAt')
$ui=$ui.Replace("try{Select-InstallZip '请选择 DLL Mod Loader v1.0.1 原始 ZIP（可取消，点「下载 Mod Loader」获取）'}",'try{return $env:STARSKE_TST_ZIP}')
if(!$ui.Contains('return $env:STARSKE_TST_ZIP')){throw 'Expected loader file dialog'}
$test=@'
 $form.ShowInTaskbar=$false;$form.Opacity=0
 $form.Add_Shown({
  try{
   $script:steps=[Collections.Generic.List[string]]::new()
   $script:stopAt=0
   $form.Size=$form.MinimumSize
   $form.PerformLayout()
   $install.PerformClick()
   if(!(Test-Path -LiteralPath (Join-Path $pathBox.Text 'dxgi.dll'))){throw $status.Text}
   if(!$mode.Visible -or !$mode.Enabled -or $mode.Text -ne '普通版无法使用？' -or $mode.Right -gt $tools.ClientSize.Width -or $mode.Left -lt $loaderLink.Right){throw 'Manual control unavailable or clipped'}
   if($bundledLoader -and $loaderLink.Text -ne '已内置 Mod Loader'){throw 'Missing bundled label'}
   $snapshot=[Drawing.Bitmap]::new($form.Width,$form.Height)
   $form.DrawToBitmap($snapshot,$form.ClientRectangle)
   $snapshot.Save((Join-Path $PSScriptRoot 'ui.png'),[Drawing.Imaging.ImageFormat]::Png)
   $snapshot.Dispose()
   $script:stopAt=2
   $mode.PerformClick()
   if($steps.Count -ne 2 -or $status.Text -notlike '*已取消*'){throw "cancel $($status.Text)"}
   $script:stopAt=0;$steps.Clear()
   $mod=Get-Module StarSketch.Installer
   & $mod {
    $script:RunningGameProbe={$false}
    function script:Get-StarSketchDxgiSnapshot($path){[pscustomobject]@{state='running';processId=12345;started=[datetime]::UtcNow;dxgi=@((Join-Path ([Environment]::SystemDirectory) 'dxgi.dll'));modules=@()}}
   }
   $inspect.PerformClick()
   if($mode.Text -ne '切换到兼容版…' -or !$copyReport.Visible){throw "SS-LOAD-003 $($status.Text)"}
   $mode.PerformClick()
   if($steps.Count -ne 3 -or $mode.Text -ne '恢复普通版' -or (Test-Path -LiteralPath (Join-Path $pathBox.Text 'dxgi.dll'))){throw "activate $($status.Text)"}
   $mode.PerformClick()
   if($mode.Text -ne '普通版无法使用？' -or !(Test-Path -LiteralPath (Join-Path $pathBox.Text 'dxgi.dll'))){throw "restore $($status.Text)"}
   $uninstall.PerformClick()
   if(Test-Path -LiteralPath (Join-Path $pathBox.Text 'dxgi.dll')){throw "uninstall $($status.Text)"}
   [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'ui-result.txt'),'PASS')
  }catch{[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'ui-result.txt'),($_ | Out-String))}
  finally{$form.Close()}
 })
'@
$ui=$ui.Replace('$form.Add_Shown({Check-Updates})',$test)
$ui=$ui.Substring(0,$ui.IndexOf('}catch{$message=if(Get-Command Format-StarSketchError'))+'}catch{[IO.File]::WriteAllText((Join-Path $PSScriptRoot "ui-result.txt"),($_ | Out-String))}'
[IO.File]::WriteAllText($setup,$ui,[Text.UTF8Encoding]::new($true))
$env:STARSKE_TST_ZIP=$LoaderArchive
& $setup -GameDirectory $fixture
$report=[IO.File]::ReadAllText((Join-Path $root 'ui-result.txt'))
if($report -ne 'PASS'){throw $report}
Write-Host "WinForms events PASS $root"
