extends "res://tests/godot/biome_skill_balance_probe.gd"

## 用真实战斗组件逐个对照五境怪物。继承相同的起手、装备、抽牌与行动条策略。
## 单场从满生命开始，未模拟连续采集、地形浮动、药物、逃跑或人为针对性构筑。

## 按怪物序号划分完整样本，避免某个缺失路径使难度统计偏低。
const GROUP_SIZE: int = 6
## 按强度拆分比较普通怪、精英、首领，分母直接来自生产池。
const RANKS := ["普通", "普通", "普通", "普通", "精英", "首领"]
## 在五组基础对照外，额外考察没有本境产出时的可玩性。
const ARRIVAL: String = "初入"
## 补充对照仍从上境取牌。两件套选胸甲和靴子，分别提供生命与速度。
const ENTRY_KITS := {
	"初入两件": ["chest", "boots", "blade"],
	"初入灵术": ["scholar_helmet", "scholar_chest", "scholar_legs", "scholar_boots", "staff"]
}
## 启动前开启则单独测试四次跨境的两种装备。默认关闭，保留标准六组对照。
@export var compare_entry_kits: bool = false
## 预告在玩家动手前锁定。半血变招必须等已预告的一招执行完。
var _planned_move: Resource


func _run() -> void:
	get_node("/root/SaveManager").begin_run_write_hold()
	# 主场景只读，测试不触发实际世界遭遇。
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	# 同一份配置同时驱动正式采集与测试，不手抄资源列表。
	var habitats: Dictionary = main.get_node("Gameplay/EncounterManager").bestiary.habitats
	# 增加独立对照参数，避免原组的普通怪改变既有 150 种怪的统计分母。
	var legacy: bool = OS.get_cmdline_user_args().has("--legacy-only")
	if legacy:
		habitats = main.get_node("Gameplay/EncounterManager").bestiary.legacy_habitats
	# 手牌数量与借牌顺序跟随正式战斗。
	var battle: Node = (load(BATTLE) as PackedScene).instantiate()
	_reserve.assign(battle.get_node("DeckManager").starter_reserve)
	_draw_count = battle.turn_draw_count
	main.free()
	battle.free()
	# 基类每次会原地洗牌。独立保留开局顺序，以免上一次试验改变下一次的取样。
	var original_starters: Array[Resource] = POOLS.starter_cards()
	# 只有整组对照完成才输出最终标记。
	var completed: int = 0
	# 补充对照可从检查器或测试命令行启动，两者都只改变本场景的测试配置。
	var extra: bool = compare_entry_kits or OS.get_cmdline_user_args().has("--gear-check")
	# 只运行选定的一组试验，两个日志各自有完整性校验。
	var modes: Array = ENTRY_KITS.keys() if extra else MODES + [ARRIVAL]
	for biome: String in POOLS.BIOMES:
		# 刚到下一境时尚未收集到当地材料，沿用上一境混编卡和守御装备。
		var previous: String = POOLS.BIOMES[maxi(0, POOLS.BIOMES.find(biome) - 1)]
		if extra and previous == biome:
			continue
		# 分开保存，防止比较组因上一次切换而取到错误的牌。
		var local_cards: Array = []
		# 木境没有前置地图，初入时按开局策略处理。
		var entry_cards: Array = []
		for element: int in POOLS.SCHOOLS:
			local_cards.append(POOLS.cards_for(biome, element))
			entry_cards.append(POOLS.cards_for(previous, element))
		# 每只怪在每种配置下均从相同区间的随机种子开始。
		var paths: PackedStringArray = habitats[StringName(biome + "_encounter")]
		if paths.is_empty() or (not legacy and paths.size() != GROUP_SIZE * POOLS.SCHOOLS.size()):
			push_error("遭遇表数量不符 " + biome)
			get_tree().quit(1)
			return
		for index in paths.size():
			# 各个对战实例只共享静态资源。
			var unit: Resource = load(paths[index])
			for mode: String in modes:
				# 复用同一战斗和出牌策略，仅改变可用卡池和装备来源。
				var entering: bool = extra or mode == ARRIVAL
				_equipment_items = ENTRY_KITS.get(mode, KIT)
				_pools = entry_cards if entering else local_cards
				# 首图无装备，跨图按上境的四件套和武器入场。
				var strategy: String = ("开局" if biome == previous else "混编装备") if entering else mode
				# 击败场数、玩家出手回合、剩余血量比例和出牌数。
				var total := Vector4.ZERO
				for repeat in trials:
					seed(initial_seed + 101 * index + repeat)
					_starters.assign(original_starters)
					_planned_move = null
					total += _fight(unit, previous if entering else biome, strategy)
					completed += 1
				print("BESTIARY_SAMPLE %s %s %s %s %d %d %.5f %d" % [
					biome, "普通" if legacy else RANKS[index % GROUP_SIZE], unit.MonsterName, mode,
					total.x, total.y, total.z, total.w
				])
			await get_tree().process_frame
	print("BESTIARY_BALANCE_RESULT fights=%d trials=%d" % [completed, trials])
	get_tree().quit()


func _player_turn(hero: Node, foe: Node) -> int:
	if _planned_move == null:
		_planned_move = foe.GetRandomCombatSkill()
	return super._player_turn(hero, foe)


func _monster_turn(foe: Node, hero: Node) -> void:
	if _planned_move == null:
		super._monster_turn(foe, hero)
		return
	_planned_move.Execute(
		CONTEXT.Self(foe, [hero]) if _planned_move.TargetingType == 0
		else CONTEXT.FromSingleTarget(foe, hero, [hero])
	)
	_planned_move = null
