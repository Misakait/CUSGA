extends "res://core/combat/effects/card_effect.gd"

## 在效果序列的当前位置判断一次条件。范围牌以主目标判定，子效果仍使用原始目标组。
## 只读取当前施法上下文，不把命中对象或条件结果写回共享卡牌。

## 条件编号按资源序列化，追加选项须与制卡工具同步，不能重排。
enum Trigger {
	SOURCE_STATUS, TARGET_STATUS, WOUNDED, FINISH, OPENING,
	KILL, LOW_ENERGY, HIGH_ENERGY, ALONE, CROWD
}

## 条件在本效果执行时取值，默认检测施法者状态，运行时改动从下一次判定生效。
@export var Condition: Trigger = Trigger.SOURCE_STATUS
## 条件所需的状态编号。只用于前两项，默认留空使未配置的条件安全失败，实时读取。
@export var StatusId: StringName = &""
## 勾选后移除符合条件的整个状态再结算子效果，默认只检查，改动在下次触发生效。
@export var Consume: bool = false
## 生命条件使用百分数，能量条件使用点数，敌人数条件使用单位数。默认半血，实时读取。
@export_range(0, 100, 1, "or_greater") var Threshold: int = 50
## 条件满足后执行的普通效果。默认空引用无效果，运行时替换在下次判定生效，禁止环形引用。
@export var Bonus: Resource


## 按卡牌上的先后顺序检查条件，只有存在可执行的奖励时才允许消耗状态。
## @param context 本次施法共享的目标、施法者和有效敌人候选列表。
## @return 无，子效果直接作用于本次战斗。
func Execute(context: RefCounted) -> void:
	if context == null or Bonus == null or Bonus == self or not Bonus.has_method("Execute"):
		return
	if _matches(context):
		Bonus.call("Execute", context)


func _matches(context: RefCounted) -> bool:
	# 施法者与主目标可能在前一个效果后失效，每次随用随取。
	var source: Node = context.get("Source") as Node
	# 单体、随机、扩散的主目标由战斗管理器在动作开始时确定。
	var target: Node = context.get("PrimaryTarget") as Node
	if not is_instance_valid(source):
		return false
	match Condition:
		Trigger.SOURCE_STATUS:
			return _match_status(source)
		Trigger.TARGET_STATUS:
			return _match_status(target)
		Trigger.LOW_ENERGY, Trigger.HIGH_ENERGY:
			return _match_energy(source)
		Trigger.ALONE, Trigger.CROWD:
			return _match_enemy_count(context)
		_:
			# 低血自救检查自己，其余生命条件检查主目标。击败的判据是主目标生命已归零。
			return _match_life(source if Condition == Trigger.WOUNDED else target)


func _match_energy(source: Node) -> bool:
	# 支付卡费之后再检查余额，不能用取牌时的初始能量代替。
	var energy: Node = source.get_node_or_null("Components/EnergyComponent")
	if energy == null:
		return false
	# 当前点数受装备上限影响，条件仍使用固定点数。
	var available: int = int(energy.get("CurrentValue"))
	return available <= Threshold if Condition == Trigger.LOW_ENERGY else available >= Threshold


func _match_enemy_count(context: RefCounted) -> bool:
	# 全部候选由行动上下文提供，死亡或已退场的单位不能再给群攻提供收益。
	var living: int = 0
	for unit: Node in context.get("CandidateTargets"):
		# 同一动作可能先击杀再判断敌人数，不能直接使用候选数组长度。
		var health: Node = _health_of(unit)
		if health != null and int(health.get("CurrentValue")) > 0:
			living += 1
	return living == Threshold if Condition == Trigger.ALONE else living >= Threshold


func _match_life(unit: Node) -> bool:
	# 没有生命组件的对象不参与击败或百分比检查。
	var health: Node = _health_of(unit)
	if health == null:
		return false
	# 保留整数比较，避免奇数上限在临界血量产生四舍五入偏差。
	var current: int = int(health.get("CurrentValue"))
	if Condition == Trigger.KILL:
		return current == 0
	# 上限必须取实时值，装备会影响玩家最大生命。
	var maximum: int = int(health.get("MaxValue"))
	if current <= 0 or maximum <= 0:
		return false
	if Condition == Trigger.OPENING:
		return current * 100 >= maximum * Threshold
	return current * 100 <= maximum * Threshold


func _health_of(unit: Node) -> Node:
	return unit.get_node_or_null("Components/HealthComponent") if is_instance_valid(unit) else null


func _match_status(unit: Node) -> bool:
	if not is_instance_valid(unit) or StatusId.is_empty():
		return false
	# 通过容器移除才能撤回属性修正、更新图标，且同一个护盾只能支付一次。
	var statuses: Object = _find_status_component(unit)
	if statuses == null or not statuses.call("HasStatus", StatusId):
		return false
	return not Consume or bool(statuses.call("RemoveStatus", StatusId))
