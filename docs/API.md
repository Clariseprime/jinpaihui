# 自建服务接口

基址不带 /api。项目默认仅请求本机 127.0.0.1:18080。非回环服务使用受信任的 HTTPS，禁止依赖跳转。Android 上 127.0.0.1 指设备自身，真机调试需配置设备可达的 HTTPS 服务。JSON 使用 UTF-8，超时 8 秒，上传请求体上限 5 MiB。认证接口返回的令牌由客户端储存，受保护接口使用 Authorization Bearer 方案。

| 方法与路径 | 认证 | 输入 | 主要响应 |
| --- | --- | --- | --- |
| POST /api/register | 否 | username、password | token、user_id、username，重名 409 |
| POST /api/login | 否 | username、password | 同上，凭证无效 401 |
| POST /api/logout | 是 | 空对象 | 撤销当前令牌，其他设备保持有效 |
| GET /api/save | 是 | 无 | data、updated_at、version |
| PUT /api/save | 是 | data、version | ok、新 version，冲突 409 携当前 version |
| GET /api/config | 否 | 无 | activities、announcements、capabilities |
| GET /api/version | 否 | 无 | latest_version、download_url、sha256、notes |
| POST /api/claim | 是 | activity_id、version | ok、already_claimed、balance、version、reward 等 |
| GET /api/mail | 是 | 无 | items 数组 |
| POST /api/mail/claim | 是 | id、version | ok、already_claimed、balance、version，首次可含 reward |
| POST /api/redeem | 是 | id、version | 同邮件领取，兑换码忽略大小写 |

用户名去除首尾空白、NFC 规范化，保留大小写。密码至少六位，账号归属以稳定 user_id 为准。服务端不得信任客户端声称的用户 ID 或奖励数额。

### 云档

新号首次 GET 的示例响应

```json
{"data":{},"updated_at":0,"version":0}
```

首次由游戏创建完整快照。不要手工拼装只有余额的 data。外层 version 用于乐观并发，data.version 是内部游戏格式，latest_version 是程序发行版本。三个值不得相互替代。存档要保留嵌套数组、中文、随机状态字符串、牌局及未知字段。PUT 必须在事务内比较版本和写入。

### 配置与奖励

```json
{"activities":[],"announcements":[],"capabilities":{"server_claim":true}}
```

- 活动包含 id、title、description、start、end、reward、image_url。时间为带时区 ISO 8601，开始包含、结束不含。reward.coins 为整数筹码。公告采用 title、content，可带展示区间。
- 邮件包含 id、title、content、start、end、uid、limit、coins、claimed。无附件邮件确认后余额不变。邮件、兑换码与活动在服务端按账号和条目标识保证幂等。
- 先完成未上传变更，再带最新 version 领奖。领奖期间阻止钱包并发写入。响应的 balance 为绝对余额，不能再加一次奖励。邮件及兑换完成后回读云档确认。超时须核对凭证或以同参幂等重试。
- 错误返回 detail、code，必要时附 version。401 要求重新登录，403 区分账号停用与活动接口关闭，404 检查目标和有效期，409 区分初始化、版本落后及名额已满，422 检查参数和余额，429 返回 Retry-After 秒数。服务故障时不在客户端补发。
- 版本端点开发期可返回当前版本、空下载链接及空摘要。不要向用户推送不存在的文件。现有客户端仅打开可用的 HTTPS 更新链接，未实施自动安装与本地文件摘要校验。

### 联调验收

绑定临时库，依次验证注册、登录、空档初始化、重启、版本冲突、两会话同领、邮件、大小写兑换、重复请求、失效会话、退出和重新登录。对账时比较云端实际余额与版本，勿记录密码、完整请求头或真实快照。
