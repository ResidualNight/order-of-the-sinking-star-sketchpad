[CmdletBinding()]
param([string]$GameDirectory)
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
try{
 Import-Module (Join-Path $PSScriptRoot 'StarSketch.Installer.psm1') -Force -DisableNameChecking
 $payload=Join-Path $PSScriptRoot 'payload'
 $packagePath=Join-Path $payload 'StarSketch-package.json'
 $script:hasPayload=Test-Path -LiteralPath $packagePath
 $script:bundleRoot=$PSScriptRoot
 if(!$script:hasPayload){$packagePath=Join-Path $PSScriptRoot 'StarSketch-package.json'}
 $script:package=Get-StarSketchPackage $packagePath
 $script:hasCompatibility=$script:hasPayload -and [bool](Get-StarSketchCompatibilityBundle $PSScriptRoot)
 $script:compatibilityTarget=$null
 $script:loadReport=''
 if(!$GameDirectory -and !$script:hasPayload){$GameDirectory=Split-Path -Parent $PSScriptRoot}
 $bg=[Drawing.Color]::FromArgb(16,24,37);$panelColor=[Drawing.Color]::FromArgb(24,35,51);$gold=[Drawing.Color]::FromArgb(230,195,115);$textColor=[Drawing.Color]::FromArgb(234,232,222)
 $form=[Windows.Forms.Form]::new();$form.Text='沉星草稿 · 安装、更新与卸载';$form.StartPosition='CenterScreen';$form.ClientSize=[Drawing.Size]::new(900,624);$form.MinimumSize=[Drawing.Size]::new(840,594);$form.BackColor=$bg;$form.ForeColor=$textColor;$form.Font=[Drawing.Font]::new('Microsoft YaHei UI',10);$form.AutoScaleMode='Dpi'
 $layout=[Windows.Forms.TableLayoutPanel]::new();$layout.Dock='Fill';$layout.Padding=[Windows.Forms.Padding]::new(28);$layout.ColumnCount=1;$layout.RowCount=9
 foreach($h in @(54,40,32,46,55,70,0,50,40)){$row=[Windows.Forms.RowStyle]::new();if($h){$row.SizeType='Absolute';$row.Height=$h}else{$row.SizeType='Percent';$row.Height=100};$layout.RowStyles.Add($row) | Out-Null}
 $form.Controls.Add($layout)
 function Add-Label([string]$Value,[int]$Row){$label=[Windows.Forms.Label]::new();$label.Text=$Value;$label.Dock='Fill';$label.TextAlign='MiddleLeft';$layout.Controls.Add($label,0,$Row);return $label}
 $title=Add-Label '沉星草稿  StarSketch' 0;$title.Font=[Drawing.Font]::new('Microsoft YaHei UI',22,[Drawing.FontStyle]::Bold);$title.ForeColor=$gold
 $subtitle=Add-Label ("《沉星之序》游戏内草稿纸 · $($script:package.version)") 1
 $hint=Add-Label '选择包含 sinking_star.exe 的游戏安装文件夹' 2
 $picker=[Windows.Forms.TableLayoutPanel]::new();$picker.Dock='Fill';$picker.ColumnCount=3;$picker.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent,100)) | Out-Null;$picker.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Absolute,110)) | Out-Null
 [void]$picker.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Absolute,180))
 $pathBox=[Windows.Forms.TextBox]::new();$pathBox.Dock='Fill';$pathBox.Margin=[Windows.Forms.Padding]::new(0,6,12,6);$pathBox.AccessibleName='游戏安装文件夹';$pathBox.BackColor=$panelColor;$pathBox.ForeColor=$textColor;$pathBox.BorderStyle='FixedSingle';$pathBox.Text=$GameDirectory
 $browse=[Windows.Forms.Button]::new();$browse.Text='浏览…';$browse.Dock='Fill';$browse.Margin=[Windows.Forms.Padding]::new(0,3,0,3);$picker.Controls.Add($pathBox,0,0);$picker.Controls.Add($browse,1,0);$layout.Controls.Add($picker,0,3)
 $locate=[Windows.Forms.Button]::new();$locate.Text='定位运行中的游戏';$locate.Dock='Fill';$locate.Margin=[Windows.Forms.Padding]::new(8,3,0,3);$picker.Controls.Add($locate,2,0)
 $buttons=[Windows.Forms.FlowLayoutPanel]::new();$buttons.Dock='Fill';$buttons.WrapContents=$false;$buttons.Padding=[Windows.Forms.Padding]::new(0,8,0,0)
 function New-Action([string]$Caption,[int]$Width){$b=[Windows.Forms.Button]::new();$b.Text=$Caption;$b.Width=$Width;$b.Height=38;$b.FlatStyle='Flat';$b.FlatAppearance.BorderColor=$gold;$b.ForeColor=$gold;$b.BackColor=$panelColor;$b.Margin=[Windows.Forms.Padding]::new(0,0,12,0);return $b}
 $install=New-Action '安装 / 更新' 165;$uninstall=New-Action '卸载草稿纸' 150;$inspect=New-Action '检查目录' 115;$update=New-Action '检查插件更新' 195
 $buttons.Controls.AddRange(@($install,$uninstall,$inspect,$update));$layout.Controls.Add($buttons,0,4)
 $help=[Windows.Forms.TableLayoutPanel]::new();$help.Dock='Fill';$help.ColumnCount=3
 [void]$help.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent,100))
 [void]$help.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::AutoSize))
 [void]$help.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::AutoSize))
 $defaultHelp='首次安装默认使用普通版。启动后没有草稿纸提示？先点「检查目录」，重启游戏仍无法使用时，再点下方「普通版无法使用？」。'
 $description=[Windows.Forms.Label]::new();$description.Dock='Fill';$description.TextAlign='MiddleLeft';$description.Text=$defaultHelp;$description.ForeColor=[Drawing.Color]::FromArgb(180,187,194);$help.Controls.Add($description,0,0)
 $copyReport=New-Action '复制诊断信息' 155;$copyReport.Anchor=[Windows.Forms.AnchorStyles]::Right;$copyReport.Visible=$false;$copyReport.Enabled=$false;$help.Controls.Add($copyReport,1,0)
 $compatibility=New-Action '启动兼容模式' 155;$compatibility.Anchor=[Windows.Forms.AnchorStyles]::Right;$compatibility.Visible=$false;$help.Controls.Add($compatibility,2,0);$layout.Controls.Add($help,0,5)
 $status=[Windows.Forms.TextBox]::new();$status.Multiline=$true;$status.ReadOnly=$true;$status.ScrollBars='Vertical';$status.Dock='Fill';$status.BackColor=$panelColor;$status.ForeColor=$textColor;$status.BorderStyle='FixedSingle';$status.AccessibleName='操作结果';$status.Text='请选择游戏文件夹并点击「检查目录」。游戏运行时，这里也能查看草稿纸的加载状态。';$layout.Controls.Add($status,0,6)
 $script:releasesUrl='https://github.com/ResidualNight/order-of-the-sinking-star-sketchpad/releases'
 $github=[Windows.Forms.LinkLabel]::new();$github.Text='无法自动更新？打开 GitHub 发布页手动下载';$github.Dock='Fill';$github.TextAlign='MiddleLeft';$github.LinkColor=$gold;$github.ActiveLinkColor=$textColor;$github.VisitedLinkColor=$gold;$github.LinkBehavior='HoverUnderline';$github.AccessibleName='GitHub 发布页，手动下载安装包';$tools=[Windows.Forms.TableLayoutPanel]::new();$tools.ColumnCount=3;$tools.Dock='Fill'
 [void]$tools.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::Percent,100))
 [void]$tools.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::AutoSize))
 [void]$tools.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new([Windows.Forms.SizeType]::AutoSize))
 $tools.Controls.Add($github,0,0);$layout.Controls.Add($tools,0,7)
 $hasLoader=[bool]$script:package.PSObject.Properties['loader_plugin']
 $loaderLink=[Windows.Forms.LinkLabel]::new();$loaderLink.Text='下载 Mod Loader';$loaderLink.LinkColor=$gold;$loaderLink.VisitedLinkColor=$gold;$loaderLink.AutoSize=$true;$loaderLink.Anchor='Right';$loaderLink.Margin=[Windows.Forms.Padding]::new(4,0,20,0);$loaderLink.Visible=$hasLoader
 $bundledLoader=[bool]$script:package.PSObject.Properties['local_loader_zip']
 if($bundledLoader){$loaderLink.Text='已内置 Mod Loader';$loaderLink.AccessibleName='已内置 Mod Loader v1.0.1，查看作者页面'}
 $mode=New-Action '普通版无法使用？' 195;$mode.Anchor='Right';$mode.Visible=$hasLoader
 $tools.Controls.Add($loaderLink,1,0);$tools.Controls.Add($mode,2,0)
 function Set-ModeLabel($Result){
  $mode.Text='普通版无法使用？'
  if($Result -and $Result.PSObject.Properties['installation'] -and $Result.installation -eq 'loader'){$description.Text='已启用 Mod Loader 兼容版。安装和更新会保留当前模式，退出游戏后可以恢复普通版。'}
  if($Result -and $Result.PSObject.Properties['installation'] -and $Result.installation -eq 'loader'){$mode.Text='恢复普通版'}
  elseif($Result -and $Result.PSObject.Properties['compatibility_target'] -and $Result.compatibility_target){$mode.Text='切换到兼容版…'}
 }
 function Select-InstallZip([string]$Title){
  $pickerDialog=[Windows.Forms.OpenFileDialog]::new()
  try{
   $pickerDialog.Title=$Title;$pickerDialog.Filter='ZIP 压缩包 (*.zip)|*.zip';$pickerDialog.CheckFileExists=$true
   if($pickerDialog.ShowDialog($form) -eq [Windows.Forms.DialogResult]::OK){return $pickerDialog.FileName}
  }finally{$pickerDialog.Dispose()}
 }
 $footer=Add-Label '安装后可从游戏目录 StarSketch-Manager 再次打开；删除原下载包后仍可在线更新和卸载。' 8;$footer.Font=[Drawing.Font]::new('Microsoft YaHei UI',9);$footer.ForeColor=[Drawing.Color]::FromArgb(153,164,178)
 foreach($b in @($browse,$locate)){$b.FlatStyle='Flat';$b.FlatAppearance.BorderColor=$gold;$b.ForeColor=$gold;$b.BackColor=$panelColor}
 if(!$script:hasPayload){$install.Enabled=$false;$subtitle.Text+=' · 已安装管理';$status.Text='可检查目录和加载状态、检查插件更新或卸载，无需原安装包。'}
 $script:busy=$false;$script:worker=$null
 $timer=[Windows.Forms.Timer]::new();$timer.Interval=150
 function Set-Busy([bool]$Busy){
  $script:busy=$Busy;$mode.Enabled=!$Busy;$loaderLink.Enabled=!$Busy;$form.UseWaitCursor=$Busy;$pathBox.Enabled=!$Busy
  foreach($b in @($uninstall,$browse,$locate,$inspect,$update)){$b.Enabled=!$Busy};$install.Enabled=!$Busy -and $script:hasPayload
  $compatibility.Enabled=!$Busy -and $null -ne $script:compatibilityTarget
  $copyReport.Enabled=!$Busy -and [bool]$script:loadReport
 }
 function Set-CompatibilityTarget($Target){
  $script:compatibilityTarget=if($script:hasCompatibility){$Target}else{$null}
  $compatibility.Visible=$null -ne $script:compatibilityTarget
  $compatibility.Enabled=!$script:busy -and $null -ne $script:compatibilityTarget
 }
 function Set-LoadReport([string]$Report){
  $script:loadReport=$Report
  $copyReport.Visible=[bool]$Report
  $copyReport.Enabled=!$script:busy -and [bool]$Report
  $description.Text=if($Report){'点「复制诊断信息」，将报错、环境检测和可用日志粘贴发给作者。没有日志也可以复制。'}else{$defaultHelp}
 }
 function Show-Failure($ErrorValue,[switch]$Online){
  Set-LoadReport ''
  $status.Text=Format-StarSketchError $ErrorValue;$status.ForeColor=[Drawing.Color]::FromArgb(255,173,160)
  if($Online){$status.AppendText("`r`n`r`n可点击下方「GitHub 发布页」手动下载完整安装包，解压后退出游戏，再运行新安装器更新。")}
 }
 function Run-Action([scriptblock]$Action,[switch]$LoadCheck){
  if($script:busy){return};Set-CompatibilityTarget $null;Set-LoadReport '';Set-Busy $true
  $status.Text='正在检查和处理，请稍候…';$status.ForeColor=$textColor;[Windows.Forms.Application]::DoEvents()
  $warnings=@()
  try{
   $result=Invoke-Command -ScriptBlock $Action -WarningVariable warnings
   $status.Text=$result.message
   if(!$result.PSObject.Properties['cancelled']){Set-ModeLabel $result}
   if($LoadCheck -and $result.load_report){$status.Text=$result.load_report;Set-LoadReport $result.load_report}
   if($LoadCheck -and $result.compatibility_target){
    Set-CompatibilityTarget $result.compatibility_target
    if($hasLoader){$description.Text='已检测到 SS-LOAD-003。普通版重启后仍不可用，可点下方「切换到兼容版…」。'}
    if($script:hasCompatibility){$status.AppendText("`r`n可选择启动独立兼容窗口。使用游戏的窗口化或无边框模式。")}
   }
   $status.ForeColor=if($result.message -match '\[SS-LOAD-\d{3}\]'){[Drawing.Color]::FromArgb(255,210,141)}else{[Drawing.Color]::FromArgb(150,222,172)}
  }catch{Show-Failure $_.Exception}
  finally{
   if($warnings.Count){$status.AppendText("`r`n"+($warnings -join "`r`n"))}
   if($script:loadReport){$status.SelectionStart=0;$status.SelectionLength=0;$status.ScrollToCaret()}
   Set-Busy $false
  }
 }
 function Pick-GameDirectory{
  $dialog=[Windows.Forms.FolderBrowserDialog]::new();$dialog.Description='选择沉星之序的安装文件夹（包含 sinking_star.exe）';$dialog.ShowNewFolderButton=$false
  if(![string]::IsNullOrWhiteSpace($pathBox.Text) -and (Test-Path -LiteralPath $pathBox.Text -PathType Container)){$dialog.SelectedPath=$pathBox.Text}
  try{if($dialog.ShowDialog($form) -eq [Windows.Forms.DialogResult]::OK){$pathBox.Text=$dialog.SelectedPath;return $true};return $false}finally{$dialog.Dispose()}
 }
 function Start-OnlineWork([string]$Operation,[string]$CurrentVersion,$Offer){
  if($script:busy){return};Set-CompatibilityTarget $null;Set-LoadReport '';Set-Busy $true;$status.ForeColor=$textColor
  $status.Text=if($Operation -eq 'check'){'正在连接 GitHub 检查插件更新…'}else{'正在下载、校验并更新草稿纸，请稍候…'}
  $script:workerKind=$Operation;$script:workerDirectory=$pathBox.Text
  $script:worker=[PowerShell]::Create()
  [void]$script:worker.AddScript({
   param($ModulePath,$Operation,$Directory,$CurrentVersion,$Offer)
   $ErrorActionPreference='Stop';Import-Module $ModulePath -Force -DisableNameChecking
   if($Operation -eq 'check'){Get-StarSketchUpdate $CurrentVersion}else{Install-StarSketchUpdate $Directory $Offer}
  }).AddArgument((Join-Path $PSScriptRoot 'StarSketch.Installer.psm1')).AddArgument($Operation).AddArgument($script:workerDirectory).AddArgument($CurrentVersion).AddArgument($Offer)
  try{$script:pending=$script:worker.BeginInvoke();$timer.Start()}catch{$script:worker.Dispose();$script:worker=$null;Set-Busy $false;Show-Failure $_.Exception -Online}
 }
 function Check-Updates{
  if($script:busy){return}
  try{
   $current=$script:package.version
   if(![string]::IsNullOrWhiteSpace($pathBox.Text)){$local=Get-StarSketchStatus $pathBox.Text $script:package;Set-ModeLabel $local;if($local.installed){if($local.version -eq 'manual'){$current=$local.update_version}else{$current=$local.version}}}
   Start-OnlineWork 'check' $current $null
  }catch{Show-Failure $_.Exception}
 }
 function Confirm-Update($Offer){
  $status.Text=$Offer.message;$status.ForeColor=[Drawing.Color]::FromArgb(150,222,172)
  if(!$Offer.available){return}
  $currentLabel=if($Offer.current_version -eq '0.0.0'){'手动安装（版本未登记）'}else{$Offer.current_version}
  $question="发现 StarSketch $($Offer.version)，当前版本 $currentLabel。`r`n`r`n是否从项目官方 GitHub 下载并更新？请先保存进度并退出游戏。"
  $answer=[Windows.Forms.MessageBox]::Show($form,$question,'发现插件更新',[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Question,[Windows.Forms.MessageBoxDefaultButton]::Button2)
  if($answer -ne [Windows.Forms.DialogResult]::Yes){$status.Text+=' 已取消更新，安装文件未改动。';return}
  if([string]::IsNullOrWhiteSpace($pathBox.Text) -and !(Pick-GameDirectory)){$status.Text='已取消选择目录，安装文件未改动。';return}
  Start-OnlineWork 'update' $Offer.current_version $Offer
 }
 $timer.Add_Tick({
  if(!$script:worker){$timer.Stop();return}
  if(!$script:pending.IsCompleted){if($script:worker.Streams.Progress.Count){$status.Text=$script:worker.Streams.Progress[$script:worker.Streams.Progress.Count-1].StatusDescription};return}
  $timer.Stop();$kind=$script:workerKind;$directory=$script:workerDirectory;$failure=$null;$result=$null;$warnings=@()
  try{$items=@($script:worker.EndInvoke($script:pending));if($script:worker.HadErrors){throw $script:worker.Streams.Error[0].Exception.Message};$result=$items[-1]}
  catch{$failure=if($script:worker.Streams.Error.Count){$script:worker.Streams.Error[0].Exception}else{$_.Exception}}
  finally{$warnings=@($script:worker.Streams.Warning | ForEach-Object{$_.Message});$script:worker.Dispose();$script:worker=$null;Set-Busy $false}
  if($failure){Show-Failure $failure -Online;if($warnings.Count){$status.AppendText("`r`n"+($warnings -join "`r`n"))};return}
  if($kind -eq 'check'){Confirm-Update $result;return}
  try{
   $script:bundleRoot=Join-Path $directory 'StarSketch-Manager'
   $script:package=Get-StarSketchPackage (Join-Path $directory 'StarSketch-Manager\StarSketch-package.json');$script:hasPayload=$false;$script:hasCompatibility=$false;$install.Enabled=$false
   Set-ModeLabel $result
   $subtitle.Text="《沉星之序》游戏内草稿纸 · $($script:package.version) · 已安装管理"
   $status.Text=$result.message;if($warnings.Count){$status.AppendText("`r`n"+($warnings -join "`r`n"))};$status.ForeColor=[Drawing.Color]::FromArgb(150,222,172)
  }catch{Show-Failure $_.Exception}
 })
 $browse.Add_Click({if(Pick-GameDirectory){Run-Action {Get-StarSketchStatus $pathBox.Text $script:package}}})
 $locate.Add_Click({
  Run-Action {
   $pathBox.Text=Find-StarSketchRunningGame
   $local=Get-StarSketchStatus $pathBox.Text $script:package -CheckLoad
   if(!$local.runtime_files_present -and $local.installation -ne 'loader'){$local.message+="`r`n已选中正在运行的游戏目录。保存并退出游戏后，用完整安装包点击「安装 / 更新」。"}
   $local
  } -LoadCheck
 })
 $pathBox.Add_TextChanged({
  Set-ModeLabel $null
  if($script:loadReport){$status.Text='游戏目录已变更，请点击「检查目录」。';$status.ForeColor=$textColor}
  Set-CompatibilityTarget $null;Set-LoadReport ''
 })
 $inspect.Add_Click({Run-Action {Get-StarSketchStatus $pathBox.Text $script:package -CheckLoad} -LoadCheck})
 $copyReport.Add_Click({
  if($script:busy -or !$script:loadReport){return}
  try{
   [Windows.Forms.Clipboard]::SetText($script:loadReport,[Windows.Forms.TextDataFormat]::UnicodeText)
   $description.Text='已复制诊断信息。请粘贴给作者。'
  }catch{
   $status.Text=$script:loadReport;[void]$status.Focus();$status.SelectAll()
   $description.Text='剪贴板暂不可用。可按 Ctrl+C 复制已选中的诊断信息，或再试一次。'
  }
 })
 $compatibility.Add_Click({
  if($script:busy -or !$script:compatibilityTarget){return}
  $target=$script:compatibilityTarget
  Run-Action {Start-StarSketchCompatibility $pathBox.Text $script:package $PSScriptRoot $target}
 })
 $loaderUrl='https://www.nexusmods.com/orderofthesinkingstar/mods/3?tab=files'
 $loaderLink.Add_LinkClicked({
  try{$start=[Diagnostics.ProcessStartInfo]::new();$start.FileName=$loaderUrl;$start.UseShellExecute=$true;[void][Diagnostics.Process]::Start($start)}
  catch{$status.Text="Mod Loader v1.0.1 作者页面 $loaderUrl"}
 })
 $mode.Add_Click({
  if($script:busy){return}
  if([string]::IsNullOrWhiteSpace($pathBox.Text) -and !(Pick-GameDirectory)){return}
  $selected=$pathBox.Text
  $bundlePath=$script:bundleRoot
  $zipPath=''
  if(!$script:hasPayload){
   $zipPath=Select-InstallZip '请选择安装时的完整 StarSketch 安装器 ZIP（非社区加载器）'
   if(!$zipPath){return}
  }
  $ask={
   param($Heading,$Question)
   $form.UseWaitCursor=$false
   try{
    return [Windows.Forms.MessageBox]::Show($form,$Question,$Heading,[Windows.Forms.MessageBoxButtons]::YesNo,[Windows.Forms.MessageBoxIcon]::Warning,[Windows.Forms.MessageBoxDefaultButton]::Button2) -eq [Windows.Forms.DialogResult]::Yes
   }finally{$form.UseWaitCursor=$true}
  }
  $pick={
   $form.UseWaitCursor=$false
   try{Select-InstallZip '请选择 DLL Mod Loader v1.0.1 原始 ZIP（可取消，点「下载 Mod Loader」获取）'}
   finally{$form.UseWaitCursor=$true}
  }
  Run-Action {Invoke-StarSketchModeChange $selected $bundlePath $ask $pick $zipPath}
 })
 $install.Add_Click({Run-Action {Install-StarSketch -GameDirectory $pathBox.Text -PayloadDirectory $payload -ManagerDirectory $PSScriptRoot}})
 $uninstall.Add_Click({Run-Action {Uninstall-StarSketch -GameDirectory $pathBox.Text -Package $script:package}})
 $update.Add_Click({Check-Updates})
 $github.Add_LinkClicked({
  try{$start=[Diagnostics.ProcessStartInfo]::new();$start.FileName=$script:releasesUrl;$start.UseShellExecute=$true;[void][Diagnostics.Process]::Start($start)}
  catch{Show-Failure "[SS-UPDATE-015] 无法打开默认浏览器，请复制以下地址到浏览器手动下载：`r`n$script:releasesUrl"}
 })
 $form.Add_FormClosing({param($sender,$eventArgs)if($script:busy){$eventArgs.Cancel=$true}})
 $form.Add_Shown({Check-Updates})
 [void]$form.ShowDialog();$timer.Dispose();$form.Dispose()
}catch{$message=if(Get-Command Format-StarSketchError -ErrorAction SilentlyContinue){Format-StarSketchError $_.Exception}else{"[SS-INSTALL-098] $($_.Exception.Message)"};[void][Windows.Forms.MessageBox]::Show($message,'StarSketch 安装工具',[Windows.Forms.MessageBoxButtons]::OK,[Windows.Forms.MessageBoxIcon]::Error);exit 1}
