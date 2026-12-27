# 金牌会服务端

FastAPI + SQLite，Python 3.11+。账号、云存档、活动原子领奖、邮件、兑换码、公告、版本接口。

## 首次启动

```sh
cd server
python -m venv .venv
.venv/bin/pip install -r requirements.txt
cp config.example.json config.json   # 可选
SERVER_CLAIM_ENABLED=1 .venv/bin/uvicorn main:app --host 127.0.0.1 --port 18080
```

首次启动自动建空库（默认 `data/jinpaihui.db`，表结构由代码初始化与迁移，无需手工建表）。
停止：Ctrl+C。环境变量见 `.env.example`；接口契约见 `../docs/API.md`。

## 文件

| 文件 | 说明 |
|---|---|
| `main.py` | 入口：挂接运营扩展并合并 `/api/config` |
| `app.py` | 账号、云存档、活动领奖、版本与更新包 |
| `ops.py` | 邮件、兑换、公告、账号状态、备份 |
| `admin_cli.py` | 本机运维 CLI（账号/投放/备份/恢复） |
| `tests/smoke_test.py` | 冒烟测试（临时空库全流程） |

## 备份与恢复

```sh
.venv/bin/python admin_cli.py backup ./backups
.venv/bin/python admin_cli.py restore ./backups/<备份文件>.db
```

恢复前会自动另存当前数据库副本。建议用系统定时任务每日备份并保留多份。

## 对外部署注意

置于受信任 HTTPS 反向代理之后；限制请求体 5 MiB；自行配置限速与日志。
管理操作仅通过本机 CLI，不开放网络管理接口。
