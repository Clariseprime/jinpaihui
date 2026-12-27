# 开发与回归

## 依赖与环境

使用标准 Godot 4.7.2 和 UTF-8 文件系统。日常客户端无需 Python。自动接口测试使用 Python 3.11 标准库；包含真实服务实现的扩展回归还需要服务端提供依赖。脚本验证基线是 Windows。下面命令在仓库根执行。若引擎名称不是 godot，替换命令行可执行文件并将 GODOT 环境变量设为绝对路径。

```powershell
$env:GODOT = (Get-Command godot).Source
& $env:GODOT --headless --audio-driver Dummy --path client --import
& $env:GODOT --headless --audio-driver Dummy --path client --check-only --script res://scripts/casino_app.gd
python tools/verify_client.py
```

## 不依赖服务端的回归

```sh
godot --headless --audio-driver Dummy --path client --script res://scripts/test_blackjack.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_dice.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_ddz_invariants.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_doudizhu_voice.gd
godot --headless --audio-driver Dummy --path client --script res://tests/account_contract.gd
python client/tests/cloud_http.py
python client/tests/member_contract.py
```

后两项使用临时回环 HTTP 服务。member_contract 覆盖旧账号槽与恢复路径，不等同于当前正式游戏允许离线游玩。legacy_029.json 是合成的历史序列化样例，不能用于初始化正式账号。测试出现 SCRIPT ERROR、断言失败或缺少 PASS 时，即使进程成功退出也应视为失败。

## 服务端联合回归

client/tests/cloud_inbox.py 接收两个位置参数。第一个是提供 stage.py 与 build 函数的运营扩展源码目录，第二个是兼容的隔离版 app.py。脚本会创建临时目录、SQLite 空库和回环服务，启动 Godot 测试邮件与纯云档。若合并后的服务端已有不同布局，先适配测试启动器，保持隔离检查。仓库管理员不得用线上库代替隔离库。

```sh
python client/tests/cloud_inbox.py <运营扩展源码目录> <隔离版app.py路径>
```

维护者应对照 docs/API.md 检查响应字段。确保 cloud_only 测试最终输出 EXIT FLUSH PASS，并确认临时游戏目录未生成本地玩家存档。预览脚本与部分历史测试依赖单独的评审环境，不作为默认启动入口。

## 导出

项目包含 Windows、Android 配置模板，已移除私人模板路径、输出目录与签名设置，并采用示例 Android 应用标识。自行安装与引擎匹配的导出模板，填写自己的应用 ID、输出目录和服务配置。环境变量只在运行进程中可用，移动端及独立部署要通过私有构建步骤写入自有 HTTPS 地址。不可将任何私钥、后台凭证或管理员接口密钥编译进游戏。检查导出过滤器、资源许可和网络权限后再做真机验证。
