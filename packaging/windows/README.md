# Windows 发行构建

标准流程（GitHub Actions Windows Runner 或本机 Windows）：

```powershell
$env:JPH_API_BASE = "https://your-server.example.com"
pwsh packaging/windows/build.ps1
pwsh packaging/windows/verify.ps1
```

- 引擎：Godot 4.7.2 官方标准版 + 同版本官方导出模板，构建时用官方 SHA512-SUMS.txt 校验。
- 安装器：Inno Setup 6，简体中文，每用户安装到 `%LOCALAPPDATA%\Programs\JinPaiHui`，固定 AppId 支持覆盖升级。
- 正式服务基址只注入构建副本，公开源码保留本地开发默认配置。
- 产物：`build/output/JinPaiHui-<版本>-Windows-x64-Setup.exe` 与 `SHA256SUMS.txt`。
- 未签名构建会触发 Windows SmartScreen 提示，属正常现象。
