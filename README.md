<div align="center">

<img src="client/assets/lobby_club_room.png" width="720" alt="金牌会大厅" />

# 🎰 金牌会 · JinPaiHui

**原生 Godot 4 游戏客户端 + FastAPI 服务端，完整可自建部署**

斗地主 · 21 点 · 猜大小 · 老虎机 · 角色 · 商城 · 云存档 · 邮件与活动

全部筹码均为游戏内虚拟数值，无充值、提现或真实货币交易；对手由客户端 AI 控制，无真人实时匹配。

![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?style=flat-square&logo=godotengine&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.11+-3776AB?style=flat-square&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-003B57?style=flat-square&logo=sqlite&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green?style=flat-square)

[简体中文](#-金牌会--jinpaihui) · [English](#-jinpaihui-english)

</div>

---

## ✨ 功能

| 模块 | 说明 |
|---|---|
| 🃏 斗地主 | 经典 / 不洗牌 / 双副牌，叫抢、炸弹倍率、提示、托管、报牌语音 |
| ♠️ 21 点 | 下注、分牌、加倍、结算、NPC 与回放 |
| 🎲 猜大小 | 四骰、豹子与平局分支，结算只执行一次 |
| 🎰 老虎机 | 3D 转轮、保底、待结算状态 |
| 👤 角色与商城 | 角色、资料、身份、金融、商城、消息、设置 |
| ☁️ 联网运营 | 注册登录、云存档（乐观锁版本）、活动原子领奖、邮件、兑换码、公告、版本更新接口 |
| 🛠 运维 CLI | 账号停用/恢复、邮件/兑换码/活动/公告投放、备份与恢复（仅本机操作，不开放网络管理接口） |

## 🏗 架构

```mermaid
flowchart LR
    subgraph Client["client/ Godot 4 客户端"]
        UI["场景与界面"] --> Logic["玩法逻辑<br/>斗地主/21点/猜大小/老虎机"]
        Logic --> SC["ServerClient<br/>会话与云档同步"]
    end
    subgraph Server["server/ FastAPI 服务端"]
        API["app.py<br/>账号·云存档·活动领奖·版本"]
        OPS["ops.py<br/>邮件·兑换·公告·账号状态"]
        CLI["admin_cli.py<br/>本机运维"]
    end
    SC -- "HTTPS / JSON<br/>Bearer 令牌" --> API
    SC --> OPS
    API --> DB[("SQLite")]
    OPS --> DB
    CLI --> DB
```

- 结算在客户端本地计算，服务端负责账号、云存档、配置下发与奖励事务；活动/邮件/兑换奖励由服务端在同一事务内发放并留凭证，重复请求幂等。
- 云存档使用外层 `version` 乐观锁：版本冲突返回 409 并携带当前版本，客户端核对后重试。
- 空存档返回 `data={}`、`version=0`，由客户端首次完整初始化。

## 🚀 快速部署（本机五分钟）

### 1. 启动服务端

需要 Python 3.11+。

```sh
cd server
python -m venv .venv
.venv/bin/pip install -r requirements.txt   # Windows: .venv\Scripts\pip
cp config.example.json config.json          # 可选：活动/公告示例配置
SERVER_CLAIM_ENABLED=1 .venv/bin/uvicorn main:app --host 127.0.0.1 --port 18080
```

首次启动自动创建空数据库（默认 `server/data/jinpaihui.db`）。环境变量见 [`server/.env.example`](server/.env.example)。

### 2. 启动客户端

安装 [Godot 标准版](https://godotengine.org/download/)（验证基线 4.7.2，Compatibility 渲染器，无需 .NET 与插件），在项目管理器导入 `client/project.godot`，按 F5 运行。客户端默认连接 `http://127.0.0.1:18080`，注册一个开发账号即可游玩。

连接其他自建服务时，在启动引擎前设置环境变量（完整 HTTPS 基址，不带 `/api` 与末尾斜线）：

```sh
JPH_API_BASE=https://your-server.example.com godot --path client
```

### 3. 投放运营内容（可选）

```sh
cd server
.venv/bin/python admin_cli.py mail --id WELCOME --title 欢迎 --content 见面礼 --coins 1000
.venv/bin/python admin_cli.py code --id FREE2026 --coins 500 --limit 100
.venv/bin/python admin_cli.py announce --title 公告 --content 服务器维护通知
.venv/bin/python admin_cli.py users        # 查看账号
.venv/bin/python admin_cli.py backup ./backups
```

## ⚙️ 配置说明

| 环境变量 | 默认 | 说明 |
|---|---|---|
| `JINPAIHUI_HOST` / `JINPAIHUI_PORT` | `127.0.0.1` / `18080` | 监听地址与端口（`python main.py` 时生效） |
| `JINPAIHUI_DATA_DIR` | `server/data` | 数据目录 |
| `JINPAIHUI_DB_PATH` | `data/jinpaihui.db` | SQLite 数据库文件 |
| `JINPAIHUI_CONFIG` | `server/config.json` | 活动/公告配置文件，改文件即生效 |
| `JINPAIHUI_UPDATES_DIR` | `server/updates` | 客户端更新包目录（`/api/version`、`/updates/<文件>`） |
| `SERVER_CLAIM_ENABLED` | `0` | `1` 启用服务端原子领奖（推荐） |
| `JPH_API_BASE`（客户端） | `http://127.0.0.1:18080` | 客户端连接的服务基址 |

对外提供服务时请置于受信任的 HTTPS 反向代理之后，限制请求体（接口上限 5 MiB），并自行处理限速、日志与备份。管理操作只通过本机 CLI 完成，仓库不包含任何网络管理后台。

## 📡 接口文档

完整契约见 [docs/API.md](docs/API.md)。核心接口：

| 方法与路径 | 说明 |
|---|---|
| `POST /api/register` / `POST /api/login` / `POST /api/logout` | 注册 / 登录 / 退出（撤销当前令牌） |
| `GET /api/save` / `PUT /api/save` | 云存档读取 / 写入（版本乐观锁） |
| `GET /api/config` | 活动、公告与能力开关 |
| `POST /api/claim` | 活动奖励原子领取（幂等） |
| `GET /api/mail` / `POST /api/mail/claim` | 邮件列表 / 领取附件 |
| `POST /api/redeem` | 兑换码（忽略大小写） |
| `GET /api/version` | 客户端版本清单 |

## 🧑‍💻 开发指南

- 工程导览与玩法入口：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- 调试、自动化测试与导出：[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)
- 素材与第三方授权：[ASSETS.md](ASSETS.md)；安全边界：[SECURITY.md](SECURITY.md)；参与开发：[CONTRIBUTING.md](CONTRIBUTING.md)
- 仓库结构：`client/` Godot 工程 · `server/` FastAPI 服务端 · `docs/` 文档 · `licenses/` 第三方许可证 · `tools/` 校验工具

## 🧪 测试

```sh
# 服务端冒烟测试（临时空库：注册/登录/云存档/领奖/邮件/兑换/公告/退出）
cd server && .venv/bin/python tests/smoke_test.py

# 客户端快照校验
python tools/verify_client.py

# 客户端规则回归（需 Godot）
godot --headless --audio-driver Dummy --path client --script res://scripts/test_blackjack.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_dice.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_ddz_invariants.gd
python client/tests/cloud_http.py
```

## ⚠️ 已知限制

- 无真人实时匹配、远程支付与权威结算：云存档接受客户端完整快照，筹码不可视为防作弊账本；需要防作弊时应由服务端验证交易与结算。
- 令牌无过期时间，靠退出登录撤销；客户端令牌存于引擎用户目录，非系统密钥库托管。
- 客户端仅打开可用的 HTTPS 更新链接，未实施自动安装与本地文件摘要校验。
- 公开版移除了来源为外部游戏的斗地主音乐（缺失时安全静音），自备获授权音频可按 [ASSETS.md](ASSETS.md) 放入。

## 📄 许可证

自有程序代码按 [MIT](LICENSE) 授权。角色、美术、音频、文案等素材保留版权、允许随项目公开，第三方资源遵循各自许可，详见 [ASSETS.md](ASSETS.md) 与 [licenses/](licenses/)。

---

<div align="center">

# 🎰 JinPaiHui (English)

**Native Godot 4 game client + FastAPI server, fully self-hostable**

Dou Dizhu · Blackjack · Dice · Slots · Characters · Shop · Cloud saves · Mail & events

All chips are in-game virtual numbers — no top-ups, withdrawals, or real-money trading. Opponents are client-side AI; there is no real-time PvP matchmaking.

![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?style=flat-square&logo=godotengine&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.11+-3776AB?style=flat-square&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-003B57?style=flat-square&logo=sqlite&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green?style=flat-square)

[简体中文](#-金牌会--jinpaihui) · [English](#-jinpaihui-english)

</div>

## ✨ Features

| Module | Description |
|---|---|
| 🃏 Dou Dizhu | Classic / no-shuffle / double-deck, bidding, bomb multipliers, hints, auto-play, voice callouts |
| ♠️ Blackjack | Betting, splitting, doubling, settlement, NPCs and replays |
| 🎲 Dice | Four dice, leopard and tie branches, settle exactly once |
| 🎰 Slots | 3D reels, pity timer, pending-settlement state |
| 👤 Characters & shop | Characters, profile, identity, finance, shop, messages, settings |
| ☁️ Online ops | Register/login, cloud saves (optimistic-lock versioning), atomic event rewards, mail, redeem codes, announcements, version endpoint |
| 🛠 Ops CLI | Ban/unban accounts, publish mail/codes/events/announcements, backup & restore (local only, no network admin surface) |

## 🏗 Architecture

```mermaid
flowchart LR
    subgraph Client["client/ Godot 4 client"]
        UI["Scenes & UI"] --> Logic["Game logic<br/>Dou Dizhu/Blackjack/Dice/Slots"]
        Logic --> SC["ServerClient<br/>session & cloud sync"]
    end
    subgraph Server["server/ FastAPI server"]
        API["app.py<br/>accounts·saves·rewards·version"]
        OPS["ops.py<br/>mail·redeem·announcements"]
        CLI["admin_cli.py<br/>local ops"]
    end
    SC -- "HTTPS / JSON<br/>Bearer token" --> API
    SC --> OPS
    API --> DB[("SQLite")]
    OPS --> DB
    CLI --> DB
```

- Settlement runs locally on the client; the server owns accounts, cloud saves, config delivery, and reward transactions. Event/mail/redeem rewards are granted inside a single server transaction with receipts, so retries are idempotent.
- Cloud saves use an outer `version` optimistic lock: conflicts return 409 with the current version for the client to reconcile and retry.
- An empty save returns `data={}` and `version=0`; the client performs first-time initialization.

## 🚀 Quick start (five minutes, local)

### 1. Start the server

Requires Python 3.11+.

```sh
cd server
python -m venv .venv
.venv/bin/pip install -r requirements.txt   # Windows: .venv\Scripts\pip
cp config.example.json config.json          # optional sample events/announcements
SERVER_CLAIM_ENABLED=1 .venv/bin/uvicorn main:app --host 127.0.0.1 --port 18080
```

First start creates an empty database (default `server/data/jinpaihui.db`). See [`server/.env.example`](server/.env.example) for environment variables.

### 2. Start the client

Install [Godot standard edition](https://godotengine.org/download/) (verified baseline 4.7.2, Compatibility renderer, no .NET or plugins), import `client/project.godot` in the project manager, and press F5. The client connects to `http://127.0.0.1:18080` by default; register a development account and play.

To target another self-hosted server, set the environment variable before launching the engine (full HTTPS base URL, no `/api`, no trailing slash):

```sh
JPH_API_BASE=https://your-server.example.com godot --path client
```

### 3. Publish ops content (optional)

```sh
cd server
.venv/bin/python admin_cli.py mail --id WELCOME --title Welcome --content "A gift" --coins 1000
.venv/bin/python admin_cli.py code --id FREE2026 --coins 500 --limit 100
.venv/bin/python admin_cli.py announce --title Notice --content "Maintenance tonight"
.venv/bin/python admin_cli.py users        # list accounts
.venv/bin/python admin_cli.py backup ./backups
```

## ⚙️ Configuration

| Environment variable | Default | Description |
|---|---|---|
| `JINPAIHUI_HOST` / `JINPAIHUI_PORT` | `127.0.0.1` / `18080` | Listen address/port (when running `python main.py`) |
| `JINPAIHUI_DATA_DIR` | `server/data` | Data directory |
| `JINPAIHUI_DB_PATH` | `data/jinpaihui.db` | SQLite database file |
| `JINPAIHUI_CONFIG` | `server/config.json` | Events/announcements config; edits apply without restart |
| `JINPAIHUI_UPDATES_DIR` | `server/updates` | Client update packages (`/api/version`, `/updates/<file>`) |
| `SERVER_CLAIM_ENABLED` | `0` | `1` enables atomic server-side rewards (recommended) |
| `JPH_API_BASE` (client) | `http://127.0.0.1:18080` | Server base URL for the client |

For public hosting, put the server behind a trusted HTTPS reverse proxy, cap request bodies (API limit is 5 MiB), and handle rate limiting, logging, and backups yourself. Administration happens only through the local CLI; the repository contains no network admin panel.

## 📡 API

Full contract: [docs/API.md](docs/API.md). Core endpoints:

| Method & path | Description |
|---|---|
| `POST /api/register` / `POST /api/login` / `POST /api/logout` | Register / log in / log out (revokes current token) |
| `GET /api/save` / `PUT /api/save` | Read / write cloud save (optimistic lock) |
| `GET /api/config` | Events, announcements, capability flags |
| `POST /api/claim` | Atomic event reward claim (idempotent) |
| `GET /api/mail` / `POST /api/mail/claim` | Mail list / claim attachment |
| `POST /api/redeem` | Redeem code (case-insensitive) |
| `GET /api/version` | Client version manifest |

## 🧑‍💻 Development

- Project tour and gameplay entry points: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Debugging, automated tests, exporting: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)
- Assets and third-party licensing: [ASSETS.md](ASSETS.md); security boundaries: [SECURITY.md](SECURITY.md); contributing: [CONTRIBUTING.md](CONTRIBUTING.md)
- Layout: `client/` Godot project · `server/` FastAPI server · `docs/` documentation · `licenses/` third-party licenses · `tools/` verification tools

## 🧪 Tests

```sh
# Server smoke test (throwaway DB: register/login/save/rewards/mail/redeem/announcements/logout)
cd server && .venv/bin/python tests/smoke_test.py

# Client snapshot verification
python tools/verify_client.py

# Client rules regression (requires Godot)
godot --headless --audio-driver Dummy --path client --script res://scripts/test_blackjack.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_dice.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_ddz_invariants.gd
python client/tests/cloud_http.py
```

## ⚠️ Known limitations

- No real-time PvP, remote payments, or authoritative settlement: cloud saves accept full client snapshots, so chips are not a cheat-proof ledger. Add server-side transaction validation if you need anti-cheat.
- Tokens do not expire; logout revokes them. The client stores its token in the engine user directory, not an OS keychain.
- The client only opens usable HTTPS update links; automatic installation and local digest verification are not implemented.
- The public edition omits Dou Dizhu music sourced from an external game (silently muted when absent); add your own licensed audio per [ASSETS.md](ASSETS.md).

## 📄 License

First-party source code is licensed under [MIT](LICENSE). Characters, art, audio, and copy remain copyrighted by their owners and may be published with the project; third-party resources follow their own licenses. See [ASSETS.md](ASSETS.md) and [licenses/](licenses/).
