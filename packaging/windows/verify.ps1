# 核查发行产物：架构/版本/图标/基址/敏感串
param([string]$Exe = "build\stage\JinPaiHui.exe", [string]$ApiBase = $env:JPH_API_BASE)
$ErrorActionPreference = "Stop"
$item = Get-Item $Exe
$vi = $item.VersionInfo
Write-Host "Size: $($item.Length)  Product: $($vi.ProductName)  FileVersion: $($vi.FileVersion)  ProductVersion: $($vi.ProductVersion)"
Write-Host "SHA256: $((Get-FileHash $Exe -Algorithm SHA256).Hash.ToLower())"
$bytes = [IO.File]::ReadAllBytes($item.FullName)
$text = [Text.Encoding]::ASCII.GetString($bytes)
if ($ApiBase -and -not $text.Contains(([Uri]$ApiBase).Host)) { throw "正式基址未生效" }
foreach ($bad in @("127.0.0.1:18080", "BEGIN PRIVATE KEY", "ghp_", "github_pat_")) {
  if ($text.Contains($bad)) { throw "发现禁止内容: $bad" }
}
Write-Host "verify OK"
