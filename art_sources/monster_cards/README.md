# 五境怪物立绘与战斗卡面

[交互卡册](../../docs/五境怪物卡册.html) · [全部 203 张卡](all_cards.png) · [32 像素原图集](../../res/monstercard/portraits.png) · [生成提示词](prompts.md)

## 图集与索引

- `res/monstercard/portraits.png` 是供项目直接使用的像素原稿，透明 PNG，480×448，15 列、14 行，单帧 32×32。使用内置 ImageGen 生成七张透明原稿，按行分离轮廓后统一到像素网格，每帧最多 16 种主体色加深色轮廓。修改立绘时只替换对应格子，保持透明背景和最近邻采样。
- `scripts/card_scripts/monster_portrait_index.gd` 按无扩展名的怪物文件标识索引。木、土、水、火、金境各 30 个新怪，依次占用帧 0～149。原有 51 个占用 150～191、194～202。192～193 是独立测试样本，203 是通用幻影，204～209 是预留素材。格子左上角为 (帧号 % 15 × 32, floor(帧号 / 15) × 32)。
- 开局或替换怪物时，`Monster.Initialize` 调用 `_update_card_ui`。原始资源按文件名识别，`EncounterManager._scale_monster` 会在临时副本上保留来源，避免复制产生空路径后误用通用图。五行和档位仍由配置决定。立绘组件只切换自身帧号，不改共享贴图。
- 新怪先选择未占用的图格，再登记索引并同步卡册数据。卡册每行按帧号保存名字、所属区域、战斗五行、档位、生命、物攻、法强、物抗、法抗、速度、招式名。区域跟随正式掉落表。卡册列出配置基础值，战斗的动态倍率与状态以右键详情为准。

## 界面与复核

`scenes/monster_scenes/monster.tscn` 下的 `Monster/Sprite2D/Portrait` 使用 8/3 倍局部缩放，随 1.5 倍父精灵显示为 128×128，嵌入 150×210 卡片。立绘与底框一同响应选中和受击，独立血条和预告保持位置。原 `MonsterAttribute` 隐藏并保留下游节点路径，右键面板从属性组件读取最新数值。

`build_assets.mjs` 与技能卡共用调色板。运行 `node art_sources/monster_cards/build_assets.mjs` 可重新导出六种卡框、编辑器预览框与五个属性图标，不会重画立绘。原始预览 `ingame_preview.png` 记录旧版布局，当前卡面以卡册为准。此目录通过 `.gdignore` 排除出游戏资源包。

在 Godot 4.7.1 中打开 `scenes/battle_scenes/battle.tscn`，检查首排五只怪物、点击和拖拽描边、右键详情、死亡后补位。再从主场景进入探索，在开发者设置里指定千枝鹿母等不同档位，确认遭遇副本仍显示各自立绘。测试套件为 `battle_layout_contract` 与 `encounter_manager_contract`。
