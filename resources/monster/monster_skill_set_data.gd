extends Resource

## 描述怪物可使用的战斗技能集合。
##
## 使用通用 Resource 数组保持与旧 C# MonsterSkillEntryData 的字段协议一致，
## 同时允许技能条目在 GDScript 迁移阶段独立加载。

## 按配置顺序保存的怪物技能条目。
@export var Skills: Array[Resource] = []

## 从 1 开始的招式编号，按数组循环。留空沿用随机抽取，修改在下一次计划时生效。
## 需显式构造 PackedInt32Array，否则 4.7.1 转为二进制资源时可能丢失文本里的覆盖值。
@export var action_order: PackedInt32Array = PackedInt32Array()
## 生命首次降至一半或以下后采用的循环。留空不变招，运行时只影响尚未预告的行动。
@export var desperate_order: PackedInt32Array = PackedInt32Array()
