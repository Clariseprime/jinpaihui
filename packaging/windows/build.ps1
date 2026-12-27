# 金牌会 Windows x64 发行构建（Godot 4.7.2 + Inno Setup 6）
# 用法: pwsh packaging/windows/build.ps1 [-ApiBase https://your-server.example.com]
param(
  [string]$ApiBase = $env:JPH_API_BASE,
  [string]$GodotVersion = "4.7.2"
)
$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..\..").Path
$Build = Join-Path $Root "build"
$Stage = Join-Path $Build "stage"
$Output = Join-Path $Build "output"
New-Item -ItemType Directory -Force $Stage, $Output | Out-Null

# 1. 下载官方 Godot 与匹配导出模板，并用官方 SHA512 校验
$Base = "https://github.com/godotengine/godot-builds/releases/download/$GodotVersion-stable"
$EditorZip = "Godot_v$GodotVersion-stable_win64.exe.zip"
$TemplatesTpz = "Godot_v$GodotVersion-stable_export_templates.tpz"
foreach ($f in @($EditorZip, $TemplatesTpz, "SHA512-SUMS.txt")) {
  if (-not (Test-Path "$Build\$f")) { Invoke-WebRequest "$Base/$f" -OutFile "$Build\$f" }
}
$sums = Get-Content "$Build\SHA512-SUMS.txt"
foreach ($f in @($EditorZip, $TemplatesTpz)) {
  $line = $sums | Where-Object { $_ -match [regex]::Escape($f) } | Select-Object -First 1
  $expected = ($line -split '\s+')[0].ToLower()
  $actual = (Get-FileHash "$Build\$f" -Algorithm SHA512).Hash.ToLower()
  if ($expected -ne $actual) { throw "SHA512 校验失败: $f" }
  Write-Host "SHA512 OK: $f"
}
Expand-Archive "$Build\$EditorZip" -DestinationPath "$Build\godot" -Force
$Godot = (Get-ChildItem "$Build\godot" -Filter "Godot*.exe" | Where-Object Name -notmatch "console" | Select-Object -First 1).FullName
$TplDir = "$env:APPDATA\Godot\export_templates\$GodotVersion.stable"
New-Item -ItemType Directory -Force $TplDir | Out-Null
Expand-Archive "$Build\$TemplatesTpz" -DestinationPath "$Build\tpz" -Force
Copy-Item "$Build\tpz\templates\*" $TplDir -Recurse -Force
& $Godot --version

# 2. 构建副本注入正式服务基址（公开源码默认配置不变）
$Client = Join-Path $Build "client"
if (Test-Path $Client) { Remove-Item $Client -Recurse -Force }
Copy-Item "$Root\client" $Client -Recurse
# 私有构建输入：差异补丁与原版资源仅合入构建副本，不进公开历史
$Inputs = Join-Path $Root "build-inputs"
if (Test-Path "$Inputs\client.patch") {
  Push-Location $Build
  git init -q .
  git apply --check "$Inputs\client.patch"
  git apply "$Inputs\client.patch"
  Pop-Location
  Copy-Item "$Inputs\overlay\client\*" $Client -Recurse -Force
  Write-Host "private build inputs applied"
}
if ($ApiBase) {
  $proj = Get-Content "$Client\project.godot" -Raw
  $proj = $proj -replace 'server/base_url="[^"]*"', "server/base_url=`"$ApiBase`"`nserver/official_build=true"
  Set-Content "$Client\project.godot" $proj -NoNewline
  $sc = Get-Content "$Client\scripts\server_client.gd" -Raw
  $sc = $sc.Replace("http://127.0.0.1:18080", $ApiBase)
  Set-Content "$Client\scripts\server_client.gd" $sc -NoNewline
  Write-Host "API base injected: $ApiBase"
}

# 3. Release 导出 Windows x64（内嵌 PCK、无控制台）
& $Godot --headless --path $Client --import 2>&1 | Select-Object -Last 20
& $Godot --headless --verbose --path $Client --export-release "Windows Desktop" "$Stage\JinPaiHui.exe" 2>&1 | Select-Object -Last 60
if (-not (Test-Path "$Stage\JinPaiHui.exe")) { throw "导出失败" }
Copy-Item "$Root\LICENSE" "$Stage\LICENSE.txt"
New-Item -ItemType Directory -Force "$Stage\ThirdPartyLicenses" | Out-Null
Copy-Item "$Root\licenses\*" "$Stage\ThirdPartyLicenses\" -Recurse -Force
Copy-Item "$PSScriptRoot\README-player.txt" "$Stage\README.txt"

# 4. Inno Setup 打包
$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
if (-not (Test-Path $iscc)) { $iscc = "$env:ProgramFiles\Inno Setup 6\ISCC.exe" }
& $iscc "/DStageDir=$Stage" "/DOutputDir=$Output" "$PSScriptRoot\installer.iss"
$setup = Get-ChildItem $Output -Filter "*-Setup.exe" | Select-Object -First 1
$hash = (Get-FileHash $setup.FullName -Algorithm SHA256).Hash.ToLower()
"$hash  $($setup.Name)" | Set-Content "$Output\SHA256SUMS.txt"
Write-Host "Done: $($setup.FullName) SHA256=$hash"
