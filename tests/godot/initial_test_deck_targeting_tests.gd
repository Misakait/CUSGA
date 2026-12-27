extends SceneTree

const BATTLE_SCENE := "res://scenes/battle_scenes/battle.tscn"
const SKILL_TARGETING_TYPE := preload("res://scripts/generated/SkillTargetingType.gd")
## 七张专用测试卡各两份，另外五个调试条目不参与目标覆盖计数。
const COPIES_PER_CARD := 2
## 独立战斗场景的调试卡总数，正式遭遇会用本局出战卡组覆盖此数组。
const DEBUG_DECK_SIZE := 19

# 累积断言失败信息，使牌池覆盖测试可一次报告所有漏掉的目标类型。
var _failures: Array[String] = []


func _init() -> void:
	call_deferred(&"_run")


func _run() -> void:
	# 实例化但不加入场景树，直接读取导出的初始牌组，避免测试触发完整战斗流程。
	var battle: Node = (load(BATTLE_SCENE) as PackedScene).instantiate()
	# 场景导出的测试卡数组是牌池覆盖断言的唯一数据来源。
	var starting_deck_data: Array = battle.get("starting_deck_data")
	# 以目标类型为键统计卡牌数，验证每种类型都有足够的抽取机会。
	var target_type_counts: Dictionary = {}
	# 历史测试牌池的要求如下，现行数量与覆盖范围以《游戏机制与玩法内容》的初始化测试卡池为准。
	# 所有目标类型必须在初始测试牌池中出现三次，避免 DeckManager 补入基础牌后掩盖遗漏。
	# 按 test_card_1 到 test_card_7 的编号排列，避免另一张同类型的牌掩盖测试卡遗漏。
	var required_target_types: Array[int] = [
		SKILL_TARGETING_TYPE.Value.SingleEnemy,
		SKILL_TARGETING_TYPE.Value.RandomEnemy,
		SKILL_TARGETING_TYPE.Value.AllEnemies,
		SKILL_TARGETING_TYPE.Value.Self,
		SKILL_TARGETING_TYPE.Value.AnySingleUnit,
		SKILL_TARGETING_TYPE.Value.AllUnits,
		SKILL_TARGETING_TYPE.Value.SpreadFromEnemy,
	]
	# 仅统计专用测试卡的实际资源路径，炸弹和内嵌调试卡仍检查技能有效性。
	var expected_by_path: Dictionary = {}
	for i in required_target_types.size():
		# 卡号从 1 开始，目标表按相同的卡号顺序从 0 索引。
		var path := "res://resources/skill_cards/test_card_%d.tres" % (i + 1)
		expected_by_path[path] = required_target_types[i]

	for card_data in starting_deck_data:
		# 当前测试卡需要同时拥有技能资源和目标类型；缺失时记录失败而不是让后续读取崩溃。
		if not card_data or not card_data.Skill:
			_failures.append("初始测试牌缺少 CombatSkillData。")
			continue
		# 目标类型以生成枚举的整数值统计，避免测试依赖资源文件名称或排列顺序。
		var targeting_type: int = int(card_data.Skill.TargetingType)
		_assert(targeting_type in required_target_types, "调试牌目标类型无效。")
		if not expected_by_path.has(card_data.resource_path):
			continue
		_assert(
			targeting_type == expected_by_path[card_data.resource_path],
			"%s 目标类型与设计不符。" % card_data.resource_path
		)
		target_type_counts[targeting_type] = int(target_type_counts.get(targeting_type, 0)) + 1

	_assert(starting_deck_data.size() == DEBUG_DECK_SIZE, "独立战斗场景应保留 19 个调试条目。")
	for targeting_type in required_target_types:
		_assert(
			int(target_type_counts.get(targeting_type, 0)) == COPIES_PER_CARD,
			"目标类型 %d 的专用测试卡应有两张。" % targeting_type
		)

	battle.free()
	_finish()


func _assert(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)


func _finish() -> void:
	if _failures.is_empty():
		print("All initial test deck targeting Godot tests passed.")
		quit(0)
		return

	for failure in _failures:
		push_error(failure)
	quit(1)
