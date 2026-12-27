# 素材与第三方声明

MIT 适用于自有程序源码，包括 GDScript、着色器、测试及构建辅助代码。图像、角色形象、界面美术、图标、原始录音、台词和品牌标识由各权利人保留权利。项目方确认其自有素材可随项目公开。未另有许可的素材未按 MIT 授权，单独再分发、商用或用于其他作品前应另行确认权利。发布独立衍生游戏时可替换为自有素材。

| 内容 | 路径 | 来源与边界 |
| --- | --- | --- |
| Noto Serif CJK SC SemiBold | client/assets/NotoSerifCJKsc-SemiBold.otf | [作者声明](licenses/FONT-COPYRIGHT.txt) 与 [SIL OFL 1.1](client/assets/FONT-LICENSE.txt)。公开版使用此字体，字体指标可能影响换行 |
| 纸牌、筹码、骰子拟音 | client/assets/audio 下 card、chip、chips、dice 开头的 OGG | Kenney Casino Audio 1.1，[作者网站](https://kenney.nl/assets/casino-audio)，[随附 CC0 声明](licenses/AUDIO-LICENSE.txt) |
| 角色、场景、卡牌、图标、配音、特效、文案 | client/assets 其余项目资源 | 按项目方权利声明整理。含作者提供或生成的美术和音频。仓库不附私人权属证明 |
| 引擎 | Godot 标准版 | [引擎许可](licenses/GODOT-LICENSE.txt)。不附引擎、模板与平台 SDK，另行发行二进制时需核对所用模板的完整第三方声明 |

## 公开版差异

- 移除来源标明为外部游戏的十段斗地主音乐及提示音，保留音轨切换代码。缺失时安全静音，炸弹等独立音效仍保留。自备获授权的 MP3 可按 table_audio.gd 的 DDZ_MUSIC 映射置于 assets/audio/doudizhu/score_pack/。添加音轨后需相应更新公开版静音测试。
- 返回音效改用已有 CC0 拟音，成就提示不再读取设备上其他软件的音频。未再分发原界面字体文件。
- 保留项目角色及报牌语音。清除 PNG 的文本、EXIF、时间块及 MP3 文件首尾的 ID3 标记，未重绘图像或重新编码音频。
- 不含外部参考图、历史角色模型、原画提示记录、语音来源路径和失败版本。资源路径变更时应检查 .import、preload 和动态拼接逻辑。
