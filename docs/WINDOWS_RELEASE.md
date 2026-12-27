# Windows 发行说明

发行流程见 `packaging/windows/README.md`。CI 入口：`.github/workflows/windows-release.yml`（手动触发或推送 `v*` 标签）。

检查清单：版本号与 `client/project.godot` 一致；正式基址注入构建副本；产物经 `verify.ps1` 核查；Release 附件含安装包、`SHA256SUMS.txt` 与发行说明；生产更新清单在安装包验证可下载后单独切换。
