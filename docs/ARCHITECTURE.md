# 工程导览

以下路径均相对 client。工程使用 1672 × 941 设计尺寸，横屏，Windows 采用 canvas_items / keep，Android 使用 expand。仓库不提交 .godot 缓存。

## 场景与界面

- project.godot 定义版本号、启动场景、渲染器和 ServerClient 自动加载。scenes/startup.tscn 配合 scripts/startup.gd 分批加载，随后进入 scenes/casino_app.tscn。
- scripts/casino_app.gd 负责会话生命周期、页面切换、弹窗、云档安装和退出。scripts/lobby.gd 组装大厅。大量控件由脚本创建，场景编辑器的静态预览无法覆盖运行时画面。
- screen_base、game_header、ui_motion、ui_style、ui_typography、club_atelier 负责共享布局、按钮反馈、字体及材质。改动后检查大厅、二级菜单、牌桌与弹窗。底部导航与活动提示应随共用控件验证。
- character_screen、player_screen、identity_center、finance_screen、shop_screen、message_center 和 settings_screen 分管角色、资料、身份、金融、商城、消息及设置。
- assets 内的角色、特效、字体、语音和 .import 文件保持相对路径绑定。关键信息由 UI 动态显示，不应写死在图片中。

## 玩法入口

| 玩法 | 首要阅读位置 | 修改时核对 |
| --- | --- | --- |
| 斗地主 | scripts/doudizhu/ 下的 session、rules、cards、ai、settlement，及 doudizhu_model、doudizhu_screen | 经典、不洗牌和双副牌的发牌、叫抢、炸弹倍率、提示和托管。其余菜单项不代表已实现 |
| 21 点 | blackjack_session、action_slice、table_tiers | 座位、下注、分牌、加倍、结算、NPC 与回放 |
| 猜大小 | dice_session、dice_screen | 四骰、豹子及平局分支，结算只执行一次 |
| 老虎机 | slots_session、slots_screen、slots_reels_3d | 转轮、保底、待结算状态和退出 |
| 经济 | player_account、wallet_transaction、identity_growth、account_rewards、shop_items | 筹码、现金、钻石各自记账，先检查交易状态再发放 |

## 云端生命周期

1. 正常窗口路径启用 require_cloud。账号会话索引按服务地址和存储标识分开，用户切换时清理内存档。测试入口有隔离逻辑。
2. 启动取得云档，再由钱包执行完整格式校验。初次空账号从完整快照初始化。切换或安装快照可能重新进入场景，异步回调需要校验当前账号和场景是否有效。
3. AccountStore 中 cloud://live 只在内存交接游戏状态。正式游戏移除了手动读写入口。旧版序列化、校验及文件适配仍供旧格式回归和隔离测试使用。磁盘会保留登录会话、同步摘要、邮件已读标记与引擎缓存。
4. 进度变化短暂合并后上传，退出前等待确认。NetworkMeter 依据接口耗时绘制四格状态，并在空闲时检查服务。发现断线时暂停，重连后核对进度。强制结束进程可能损失未确认操作。
5. 现有合并策略对筹码取较大值，对领取记录取并集。现金与钻石没有取大规则。整档上传仍有回滚与作弊风险，不可当作权威账本。

## 功能边界

本交付不包含真人实时匹配、远程支付、生产控制台或权威结算服务。角色建模实验、历史网页工程、运营服务器及安装包均不属于客户端运行依赖。
