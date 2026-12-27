<div align="center">

<img src="docs/images/banner.jpg" width="100%" alt="金牌会 JinPaiHui" />

# 🎰 金牌会 · JinPaiHui

**一座为朋友而建的虚拟俱乐部——斗地主、21 点、猜大小、老虎机，配上角色、商城与云存档**

原生 Godot 4 客户端 + FastAPI 服务端 · 完整开源 · 可自建部署

[![下载 Windows 版](https://img.shields.io/badge/⬇_下载_Windows_完整安装版-v0.3.1-8B1A1A?style=for-the-badge)](https://github.com/Clariseprime/jinpaihui/releases/download/v0.3.1/JinPaiHui-0.3.1-Windows-x64-Setup.exe)
[![Release](https://img.shields.io/github/v/release/Clariseprime/jinpaihui?style=flat-square&color=B8860B&label=Release)](https://github.com/Clariseprime/jinpaihui/releases)
[![下载量](https://img.shields.io/github/downloads/Clariseprime/jinpaihui/total?style=flat-square&color=B8860B&label=Downloads)](https://github.com/Clariseprime/jinpaihui/releases)

![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?style=flat-square&logo=godotengine&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.11+-3776AB?style=flat-square&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-003B57?style=flat-square&logo=sqlite&logoColor=white)
![平台](https://img.shields.io/badge/Windows-10%2F11_x64-0078D6?style=flat-square&logo=windows&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green?style=flat-square)

[简体中文](#-金牌会--jinpaihui) · [English](#-jinpaihui-english)

</div>

> 全部筹码均为游戏内虚拟数值，无充值、提现或真实货币交易；对手由客户端 AI 控制，无真人实时匹配。这是一个为朋友而作、也愿意分享给所有人的小游戏。

## 🏛 关于金牌会

金牌会不是一夜写成的演示，而是一点点打磨出来的完整游戏：从开屏动画、登录注册、俱乐部大厅，到四种玩法、角色与身份系统、商城、金融、活动、任务、邮件，再到账号、云存档、原子领奖的服务端——客户端与服务端都在这个仓库里，任何人都能下载游玩，也能把整套服务架在自己的机器上。

视觉上走深红、黑金与香槟金的俱乐部方向：旋转楼梯、枝形吊灯、临水牌桌、晚霞露台。每一张场景、每一位角色、每一段音效，都是为这座俱乐部准备的。

<img src="docs/images/gallery.jpg" width="100%" alt="金牌会场景与角色" />

<div align="center"><sub>牌桌 · 角色 · 商城 · 活动 · 身份会所——游戏内美术资源一览</sub></div>

## 🃏 玩法一览

| 玩法 | 内容 |
|---|---|
| 🃏 **斗地主** | 经典 / 不洗牌 / 双副牌不洗牌三模式；叫抢地主、炸弹与王炸倍率、飞机顺子特效、记牌器、提示、托管、报牌语音、场景与桌面装扮 |
| ♠️ **21 点** | 下注、分牌、加倍、结算，NPC 同桌与对局回放 |
| 🎲 **猜大小** | 四骰判定，豹子与平局分支，结算只执行一次 |
| 🎰 **老虎机** | 3D 转轮、保底机制、待结算状态保护 |
| 👤 **角色与身份** | 角色收藏、个人资料、身份等级与专属会所场景 |
| 🛍 **商城与金融** | 装扮与道具商城、虚拟金融系统、资产总览 |
| 🎉 **活动与任务** | 限时活动、每日任务、成就与奖励领取 |
| ✉️ **邮件与公告** | 系统邮件附件、兑换码、服务器公告 |

## ✨ 功能亮点

- ☁️ **纯云端存档**：进度存在服务端，换电脑登录即恢复；版本乐观锁防止旧数据覆盖新进度，空白本地数据绝不冲掉完整云档
- ⚛️ **原子领奖**：活动、邮件、兑换码奖励由服务端在同一事务内发放并留凭证，重复点击、断线重试都只入账一次
- 📶 **网络信号条**：根据真实请求状态实时变化，连接质量一眼可见
- 🔌 **断网暂停与恢复**：断网时暂停游玩，恢复后自动核对并同步进度，不丢档、不重复结算
- 🔐 **账号系统**：注册、登录、自动登录、账号切换不串档、退出登录撤销令牌
- 🔄 **版本检查**：服务端下发版本清单，客户端提示更新
- 🛠 **本机运维 CLI**：账号管理、邮件/兑换码/活动/公告投放、备份与恢复——只在本机操作，不开放任何网络管理接口

## ⬇️ 快速下载安装（玩家）

Windows 10 / 11 x64，下载完整安装程序，双击安装即可游玩，无需安装 Godot、Python 或任何开发环境：

**[JinPaiHui-0.3.1-Windows-x64-Setup.exe](https://github.com/Clariseprime/jinpaihui/releases/download/v0.3.1/JinPaiHui-0.3.1-Windows-x64-Setup.exe)**（约 326 MB）

- 安装界面为简体中文，每用户安装，含桌面与开始菜单快捷方式和标准卸载程序
- 覆盖升级保留登录状态与云端进度；卸载只移除程序，不动账号与云存档
- 安装包未做代码签名，Windows SmartScreen 可能弹出提示，选择「仍要运行」即可
- SHA-256 校验：`37c46e07a7b9bde58e4ce368ceeff9ee86f4ae42cdf52e76ffb120c24683d3d6`（亦见 Release 中的 `SHA256SUMS.txt`）

全部版本与更新说明见 [Releases](https://github.com/Clariseprime/jinpaihui/releases)。

## 🚀 自建服务端（开发者）

想和朋友架一座自己的金牌会？五分钟即可。

### 1. 启动服务端

需要 Python 3.11+：

```sh
cd server
python -m venv .venv
.venv/bin/pip install -r requirements.txt   # Windows: .venv\Scripts\pip
cp config.example.json config.json          # 可选：活动/公告示例配置
SERVER_CLAIM_ENABLED=1 .venv/bin/uvicorn main:app --host 127.0.0.1 --port 18080
```

首次启动自动创建空数据库（默认 `server/data/jinpaihui.db`），环境变量见 [`server/.env.example`](server/.env.example)。

### 2. 启动客户端

安装 [Godot 标准版](https://godotengine.org/download/)（验证基线 4.7.2，Compatibility 渲染器，无需 .NET 与插件），在项目管理器导入 `client/project.godot`，按 F5 运行。客户端默认连接 `http://127.0.0.1:18080`，注册一个账号即可游玩。连接其他自建服务：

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

对外提供服务时请置于受信任的 HTTPS 反向代理之后，并自行处理限速、日志与备份。

## 🏗 架构

```mermaid
flowchart LR
    subgraph Client["client/ Godot 4 客户端"]
        UI["场景与界面<br/>大厅·商城·角色·活动"] --> Logic["玩法逻辑<br/>斗地主/21点/猜大小/老虎机"]
        Logic --> SC["ServerClient<br/>会话·云档同步·信号条"]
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

- 结算在客户端本地计算，服务端负责账号、云存档、配置下发与奖励事务；奖励发放与凭证在同一事务内完成，重复请求幂等
- 云存档使用外层 `version` 乐观锁：版本冲突返回 409 并携带当前版本，客户端核对后重试
- 空存档返回 `data={}`、`version=0`，由客户端首次完整初始化

## 📡 接口一览

完整契约见 [docs/API.md](docs/API.md)。

| 方法与路径 | 说明 |
|---|---|
| `POST /api/register` / `POST /api/login` / `POST /api/logout` | 注册 / 登录 / 退出（撤销当前令牌） |
| `GET /api/save` / `PUT /api/save` | 云存档读取 / 写入（版本乐观锁） |
| `GET /api/config` | 活动、公告与能力开关 |
| `POST /api/claim` | 活动奖励原子领取（幂等） |
| `GET /api/mail` / `POST /api/mail/claim` | 邮件列表 / 领取附件 |
| `POST /api/redeem` | 兑换码（忽略大小写） |
| `GET /api/version` | 客户端版本清单 |

## 🗂 项目结构

```text
jinpaihui/
├── client/       Godot 4 游戏客户端（场景、脚本、美术、音频）
├── server/       FastAPI 服务端（账号、云存档、邮件、兑换、运维 CLI）
├── docs/         接口契约、架构、开发与发行文档
├── licenses/     第三方许可证
├── packaging/    Windows 安装包构建脚本
├── tools/        客户端快照校验工具
├── README.md     本文件
├── LICENSE       MIT 许可证
├── ASSETS.md     素材版权说明
├── SECURITY.md   安全政策
└── CONTRIBUTING.md 贡献规范
```

## 🧑‍💻 开发指南

- 工程导览与玩法入口：[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- 调试、自动化测试与导出：[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)
- Windows 发行流程：[docs/WINDOWS_RELEASE.md](docs/WINDOWS_RELEASE.md)
- 素材与第三方授权：[ASSETS.md](ASSETS.md)；安全边界：[SECURITY.md](SECURITY.md)；参与开发：[CONTRIBUTING.md](CONTRIBUTING.md)

```sh
# 服务端冒烟测试（临时空库：注册/登录/云存档/领奖/邮件/兑换/公告/退出）
cd server && .venv/bin/python tests/smoke_test.py

# 客户端快照校验
python tools/verify_client.py

# 客户端规则回归（需 Godot）
godot --headless --audio-driver Dummy --path client --script res://scripts/test_blackjack.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_dice.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_ddz_invariants.gd
```

## ⚠️ 已知限制

- 无真人实时匹配、远程支付与权威结算：云存档接受客户端完整快照，筹码不可视为防作弊账本
- 令牌无过期时间，靠退出登录撤销；客户端令牌存于引擎用户目录
- 客户端仅打开可用的 HTTPS 更新链接，未实施自动安装
- 公开版移除了来源为外部游戏的斗地主音乐（缺失时安全静音），自备获授权音频可按 [ASSETS.md](ASSETS.md) 放入

## 📄 许可证与素材

自有程序代码按 [MIT](LICENSE) 授权。原创角色、美术、音频、文案等素材保留版权、允许随项目公开；第三方资源（字体、音效、引擎）遵循各自许可，详见 [ASSETS.md](ASSETS.md) 与 [licenses/](licenses/)。

## 💛 致谢

感谢每一位走进这座俱乐部的朋友。金牌会因你们而热闹。

<div align="center">

**牌桌已备好，灯火正明。欢迎来到金牌会。** 🎰

</div>

---

<div align="center">

<img src="docs/images/banner.jpg" width="100%" alt="JinPaiHui" />

# 🎰 JinPaiHui (English)

**A virtual club built for friends — Dou Dizhu, Blackjack, Dice and Slots, with characters, a shop and cloud saves**

Native Godot 4 client + FastAPI server · Fully open source · Self-hostable

[![Download for Windows](https://img.shields.io/badge/⬇_Download_Windows_Installer-v0.3.1-8B1A1A?style=for-the-badge)](https://github.com/Clariseprime/jinpaihui/releases/download/v0.3.1/JinPaiHui-0.3.1-Windows-x64-Setup.exe)
[![Release](https://img.shields.io/github/v/release/Clariseprime/jinpaihui?style=flat-square&color=B8860B&label=Release)](https://github.com/Clariseprime/jinpaihui/releases)
[![Downloads](https://img.shields.io/github/downloads/Clariseprime/jinpaihui/total?style=flat-square&color=B8860B&label=Downloads)](https://github.com/Clariseprime/jinpaihui/releases)

![Godot](https://img.shields.io/badge/Godot-4.7.2-478CBF?style=flat-square&logo=godotengine&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.11+-3776AB?style=flat-square&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?style=flat-square&logo=fastapi&logoColor=white)
![SQLite](https://img.shields.io/badge/SQLite-003B57?style=flat-square&logo=sqlite&logoColor=white)
![Platform](https://img.shields.io/badge/Windows-10%2F11_x64-0078D6?style=flat-square&logo=windows&logoColor=white)
![License](https://img.shields.io/badge/License-MIT-green?style=flat-square)

[简体中文](#-金牌会--jinpaihui) · [English](#-jinpaihui-english)

</div>

> All chips are in-game virtual numbers — no top-ups, withdrawals, or real-money trading. Opponents are client-side AI; there is no real-time PvP matchmaking. A small game made for friends, shared with everyone.

## 🏛 About JinPaiHui

JinPaiHui is not an overnight demo but a complete game polished piece by piece: splash animation, accounts, the club lobby, four game modes, characters and identity, shop, finance, events, quests and mail — plus a server handling accounts, cloud saves and atomic rewards. Client and server both live in this repository: anyone can download and play, or host the whole club on their own machine.

The art direction is a deep-red, black-and-gold, champagne club: a spiral staircase, chandeliers, a waterfront card table, a sunset terrace. Every scene, character and sound was made for this club.

<img src="docs/images/gallery.jpg" width="100%" alt="JinPaiHui scenes and characters" />

<div align="center"><sub>Card table · Characters · Shop · Events · Identity club — in-game art at a glance</sub></div>

## 🃏 Game Modes

| Mode | Content |
|---|---|
| 🃏 **Dou Dizhu** | Classic / no-shuffle / double-deck no-shuffle; bidding, bomb and rocket multipliers, plane & straight effects, card counter, hints, auto-play, voice callouts, scene & table decor |
| ♠️ **Blackjack** | Betting, splitting, doubling, settlement, NPC tablemates and replays |
| 🎲 **Dice** | Four-dice judgement with leopard and tie branches, settled exactly once |
| 🎰 **Slots** | 3D reels, pity timer, pending-settlement protection |
| 👤 **Characters & Identity** | Character collection, profile, identity tiers with exclusive club scenes |
| 🛍 **Shop & Finance** | Cosmetics and item shop, virtual finance system, asset overview |
| 🎉 **Events & Quests** | Limited-time events, daily quests, achievements and rewards |
| ✉️ **Mail & Announcements** | System mail with attachments, redeem codes, server announcements |

## ✨ Highlights

- ☁️ **Pure cloud saves**: progress lives on the server and follows your login; optimistic-lock versioning stops stale data overwriting fresh progress, and an empty local state never wipes a full cloud save
- ⚛️ **Atomic rewards**: event, mail and redeem-code rewards are granted in a single server transaction with a receipt — double clicks and retries still pay out exactly once
- 📶 **Network signal bar**: reflects real request health in real time
- 🔌 **Offline pause & recovery**: play pauses when the connection drops and reconciles automatically when it returns — no lost progress, no double settlement
- 🔐 **Accounts**: register, login, auto-login, account switching without cross-talk, logout revokes the token
- 🔄 **Version checks**: the server publishes a version manifest and the client prompts for updates
- 🛠 **Local ops CLI**: account management, mail/code/event/announcement publishing, backup & restore — local only, no network admin surface

## ⬇️ Download & Install (Players)

Windows 10 / 11 x64. Download the complete installer and double-click — no Godot, Python or dev tools needed:

**[JinPaiHui-0.3.1-Windows-x64-Setup.exe](https://github.com/Clariseprime/jinpaihui/releases/download/v0.3.1/JinPaiHui-0.3.1-Windows-x64-Setup.exe)** (~326 MB)

- Simplified-Chinese installer, per-user install, desktop & Start-menu shortcuts, standard uninstaller
- Upgrading in place keeps your login and cloud progress; uninstalling removes only the program, never your account or cloud save
- The installer is unsigned, so Windows SmartScreen may warn — choose "Run anyway"
- SHA-256: `37c46e07a7b9bde58e4ce368ceeff9ee86f4ae42cdf52e76ffb120c24683d3d6` (also in `SHA256SUMS.txt` on the Release page)

All versions and release notes: [Releases](https://github.com/Clariseprime/jinpaihui/releases).

## 🚀 Self-Hosting (Developers)

Want a club of your own for your friends? Five minutes is enough.

### 1. Start the server

Requires Python 3.11+:

```sh
cd server
python -m venv .venv
.venv/bin/pip install -r requirements.txt   # Windows: .venv\Scripts\pip
cp config.example.json config.json          # optional: sample events/announcements
SERVER_CLAIM_ENABLED=1 .venv/bin/uvicorn main:app --host 127.0.0.1 --port 18080
```

First start creates an empty database (`server/data/jinpaihui.db` by default); see [`server/.env.example`](server/.env.example) for environment variables.

### 2. Start the client

Install [Godot standard edition](https://godotengine.org/download/) (verified baseline 4.7.2, Compatibility renderer, no .NET or plugins needed), import `client/project.godot` in the project manager and press F5. The client connects to `http://127.0.0.1:18080` by default — register an account and play. To use another self-hosted server:

```sh
JPH_API_BASE=https://your-server.example.com godot --path client
```

### 3. Publish content (optional)

```sh
cd server
.venv/bin/python admin_cli.py mail --id WELCOME --title Welcome --content "A gift for you" --coins 1000
.venv/bin/python admin_cli.py code --id FREE2026 --coins 500 --limit 100
.venv/bin/python admin_cli.py announce --title Notice --content "Scheduled maintenance"
.venv/bin/python admin_cli.py users        # list accounts
.venv/bin/python admin_cli.py backup ./backups
```

For public hosting, put the server behind a trusted HTTPS reverse proxy and handle rate limiting, logging and backups yourself.

## 🏗 Architecture

```mermaid
flowchart LR
    subgraph Client["client/ Godot 4 client"]
        UI["Scenes & UI<br/>lobby·shop·characters·events"] --> Logic["Game logic<br/>Dou Dizhu/Blackjack/Dice/Slots"]
        Logic --> SC["ServerClient<br/>session·cloud sync·signal bar"]
    end
    subgraph Server["server/ FastAPI server"]
        API["app.py<br/>accounts·cloud saves·rewards·version"]
        OPS["ops.py<br/>mail·redeem·announcements·account state"]
        CLI["admin_cli.py<br/>local ops"]
    end
    SC -- "HTTPS / JSON<br/>Bearer token" --> API
    SC --> OPS
    API --> DB[("SQLite")]
    OPS --> DB
    CLI --> DB
```

- Settlement is computed on the client; the server owns accounts, cloud saves, config delivery and reward transactions, granted atomically with receipts so repeats are idempotent
- Cloud saves use an outer `version` optimistic lock: conflicts return 409 with the current version for the client to reconcile and retry
- An empty save returns `data={}`, `version=0`, and the client performs first-time initialization

## 📡 API Overview

Full contract: [docs/API.md](docs/API.md).

| Method & path | Description |
|---|---|
| `POST /api/register` / `POST /api/login` / `POST /api/logout` | Register / login / logout (revokes current token) |
| `GET /api/save` / `PUT /api/save` | Read / write cloud save (optimistic lock) |
| `GET /api/config` | Events, announcements and capability flags |
| `POST /api/claim` | Atomic event reward claim (idempotent) |
| `GET /api/mail` / `POST /api/mail/claim` | Mail list / claim attachments |
| `POST /api/redeem` | Redeem code (case-insensitive) |
| `GET /api/version` | Client version manifest |

## 🗂 Project Layout

```text
jinpaihui/
├── client/       Godot 4 game client (scenes, scripts, art, audio)
├── server/       FastAPI server (accounts, cloud saves, mail, redeem, ops CLI)
├── docs/         API contract, architecture, development & release docs
├── licenses/     Third-party licenses
├── packaging/    Windows installer build scripts
├── tools/        Client snapshot verification
├── README.md     This file
├── LICENSE       MIT license
├── ASSETS.md     Asset copyright notes
├── SECURITY.md   Security policy
└── CONTRIBUTING.md Contribution guide
```

## 🧑‍💻 Development Guide

- Tour and gameplay entry points: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)
- Debugging, automated tests and exporting: [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md)
- Windows release process: [docs/WINDOWS_RELEASE.md](docs/WINDOWS_RELEASE.md)
- Assets & third-party licensing: [ASSETS.md](ASSETS.md); security boundary: [SECURITY.md](SECURITY.md); contributing: [CONTRIBUTING.md](CONTRIBUTING.md)

```sh
# Server smoke test (temp empty DB: register/login/save/claim/mail/redeem/announce/logout)
cd server && .venv/bin/python tests/smoke_test.py

# Client snapshot verification
python tools/verify_client.py

# Client rules regression (requires Godot)
godot --headless --audio-driver Dummy --path client --script res://scripts/test_blackjack.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_dice.gd
godot --headless --audio-driver Dummy --path client --script res://scripts/test_ddz_invariants.gd
```

## ⚠️ Known Limitations

- No real-time PvP, remote payments or authoritative settlement: cloud saves accept full client snapshots, so chips are not an anti-cheat ledger
- Tokens do not expire and are revoked on logout; the client stores its token in the engine user directory
- The client only opens available HTTPS update links; no automatic installation
- The public build omits Dou Dizhu music sourced from an external game (silently muted when absent); licensed audio of your own can be added per [ASSETS.md](ASSETS.md)

## 📄 License & Assets

Original program code is licensed under [MIT](LICENSE). Original characters, art, audio and copy retain their copyright and may be distributed with the project; third-party resources (fonts, sound effects, engine) follow their own licenses — see [ASSETS.md](ASSETS.md) and [licenses/](licenses/).

## 💛 Thanks

Thanks to every friend who walked into this club. JinPaiHui is lively because of you.

<div align="center">

**The tables are set and the lights are bright. Welcome to JinPaiHui.** 🎰

</div>
