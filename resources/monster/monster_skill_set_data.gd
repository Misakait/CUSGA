extends Resource

## 描述怪物可使用的战斗技能集合。
##
## 使用通用 Resource 数组保持与旧 C# MonsterSkillEntryData 的字段协议一致，
## 同时允许技能条目在 GDScript 迁移阶段独立加载。

## 只识别直接伤害，护盾、状态、条件伤害均保持技能自己的规则。
const DAMAGE := preload("res://core/combat/effects/damage_effect.gd")
## 目标类型与战斗执行器共用，预览按同一目标范围显示实际威力。
const COMBAT := preload("res://core/combat/skills/combat_skill_data.gd")
## 与伤害效果的物理、法术、真实枚举顺序一致。
const TYPES := ["物理", "法术", "真实"]

## 按配置顺序保存的怪物技能条目。
@export var Skills: Array[Resource] = []

## 从 1 开始的招式编号，按数组循环。留空沿用随机抽取，修改在下一次计划时生效。
## 需显式构造 PackedInt32Array，否则 4.7.1 转为二进制资源时可能丢失文本里的覆盖值。
@export var action_order: PackedInt32Array = PackedInt32Array()
## 生命首次降至一半或以下后采用的循环。留空不变招，运行时只影响尚未预告的行动。
@export var desperate_order: PackedInt32Array = PackedInt32Array()

## 本套直接攻击的额外基础威力，默认 0 沿用技能原值。仅用于单段旧招，修改后下次初始化生效。
@export_range(0, 300) var base_damage_bonus: int = 0


## 无参数，返回当前怪物的战斗技能表。零修正直接复用，避免改写玩家共用的技能与效果。
func prepare_for_battle() -> Resource:
	if base_damage_bonus <= 0:
		return self
	# 只复制需要改变的链路。战斗组件重用预览和预告中的同一个技能对象。
	var prepared: Resource = duplicate()
	prepared.base_damage_bonus = 0
	prepared.Skills = Skills.duplicate()
	for i: int in Skills.size():
		# 空槽交由技能组件的原始校验处理，不能因旧资源缺失阻断其他技能。
		var entry: Resource = Skills[i]
		if entry == null or entry.Skill == null:
			continue
		# 旧怪只对第一段直接攻击加威力，避免多段、触发与持续伤害重复获得加成。
		var skill: Resource = entry.Skill
		if skill.Effects.is_empty() or not skill.Effects[0] is DAMAGE or skill.Effects[0].HitCount != 1:
			continue
		# 共享技能不能被原地调整，否则同名玩家牌与下一只怪会叠加威力。
		var adjusted: Resource = skill.duplicate()
		adjusted.Effects = skill.Effects.duplicate()
		# 单独复制直接伤害效果，其余效果与原招式的执行顺序不变。
		var hit: Resource = skill.Effects[0].duplicate()
		hit.BaseDamage += base_damage_bonus
		adjusted.Effects[0] = hit
		adjusted.Description = _describe_attack(adjusted, hit)
		prepared.Skills[i] = entry.duplicate()
		prepared.Skills[i].Skill = adjusted
	return prepared


func _describe_attack(skill: Resource, hit: Resource) -> String:
	# 旧招式文本带有玩家牌的原始数字，直接按战斗用的效果生成预览，避免改动本地化字符串中的数字。
	var target: String = "单体"
	if skill.TargetingType == COMBAT.TARGETING_ALL_ENEMIES:
		target = "全体"
	elif skill.TargetingType == COMBAT.TARGETING_RANDOM_ENEMY:
		target = "随机目标"
	# 扩散的主次目标各用自己的倍率，取整与实际效果一致。
	var summary: String = "%s %d 点%s伤害" % [
		target, roundi(hit.BaseDamage * hit.PrimaryDamageMultiplier), TYPES[hit.Type]
	]
	if skill.TargetingType == COMBAT.TARGETING_SPREAD_FROM_ENEMY:
		summary += "，相邻 %d 点" % roundi(hit.BaseDamage * hit.SecondaryDamageMultiplier)
	for effect: Resource in skill.Effects:
		if effect != null and effect.get("Status") is Resource:
			summary += "，附加%s" % effect.Status.DisplayName
	return summary + "。"
