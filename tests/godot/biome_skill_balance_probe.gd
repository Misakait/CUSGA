extends Node

## 对照五境单怪遭遇的战斗节奏。复用真实属性、装备、技能、状态与伤害组件。
## 跳过动画、房间倍率、世界时间与连续探索消耗，只适合比较牌组，不能推算通关胜率。

## 主场景提供真实采集遭遇配置，实例不入树，不启动新一局。
const MAIN := "res://scenes/Main.tscn"
## 读取战斗场景配置的借牌和回合抽牌数，不读取调试牌组。
const BATTLE := "res://scenes/battle_scenes/battle.tscn"
## 玩家和敌人独立实例化，每局测试结束都释放。
const PLAYER := "res://scenes/player_scenes/player.tscn"
## 怪物使用其自身的技能集和属性，禁用战利品投放。
const MONSTER := preload("res://scenes/monster_scenes/monster.tscn")
## 通过现有技能上下文结算，不在测试复刻伤害公式。
const CONTEXT := preload("res://core/combat/skills/skill_execution_context.gd")
## 噬鱼妖等没有可用技能的敌人走与 BattleManager 相同的普通攻击。
const HIT := preload("res://core/combat/damage_payload.gd")
## 卡池与星级权重只读实际游戏资源。
const POOLS := preload("res://core/imprint/biome_card_pool.gd")
## 实际刻印服务按星级选卡，测试不扣角色材料。
const SERVICE := preload("res://core/imprint/imprint_service.gd")
## 装备必须通过道具堆叠实例接入，以包含套装加成。
const STACK := preload("res://resources/item/item_stack.gd")
## 每场上限包含敌我行动，超限计为未击败，防止全防御牌组无限循环。
const ACTION_LIMIT: int = 100
## 复用当前手牌上限，抽牌回调也不得突破。
const HAND_LIMIT: int = 12
## 每种对照组对应一套取牌、穿戴策略。
const MODES := ["开局", "本境", "混编", "混编装备", "本境装备"]
## 同境常规装备，排除随机遗珍与饰品。
const KIT := ["helmet", "chest", "legs", "boots", "blade"]
## 用固定选牌策略测试同一操作水平。状态优先启动，再打攻击，最后补防御。
const PRIORITY := {1: 200, 2: 0, 3: 250}
## 每只怪物每个配置的独立试验次数，默认共 15 × 5 × 10 场。
@export_range(1, 100, 1) var trials: int = 10
## 同一对照组的基础随机种子，启动前可调。部分战斗组件使用独立随机源。
@export var initial_seed: int = 8820
## 仅在模拟器实例中保留角色场景，跨场复用模板，避免每次释放角色后重新读取整棵依赖树。
var _player_scene: PackedScene = load(PLAYER)
## 默认使用原守御四件与战刃。派生试验可以在每组开始前替换列表，不能修改共享常量。
var _equipment_items: Array = KIT
## 牌库、手牌和弃牌堆每场重建，效果回调只访问本次测试。
var _deck: Array[Resource] = []
## 手牌按抽入顺序排列，决定同分时的优先出牌顺序。
var _hand: Array[Resource] = []
## 每一张牌完整施放后才移入弃牌堆，不能自己抽回自己。
var _discard: Array[Resource] = []
## 通过生产场景取值，避免测试和实际补牌脱节。
var _reserve: Array[Resource] = []
## 从正式开局池无放回抽取两个不同属性。
var _starters: Array[Resource] = []
## 只缓存当前生态的五个候选池，循环切图时全部替换。
var _pools: Array = []
## 按生产的普通刻印概率有放回抽取。
var _service := SERVICE.new()
## 由 battle.tscn 覆盖，避免假设每回合的手牌固定不变。
var _draw_count: int = 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	get_node("/root/SaveManager").begin_run_write_hold()
	# 只读取导出配置，避免地图初始化和战斗暂停改变本次评估。
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	# 按标签筛选，不依赖 Inspector 中规则的相对顺序。
	var rules: Array = main.get_node("Gameplay/EncounterManager").GatheringRules
	# 借牌数量和普通抽牌数均跟随正式场景。
	var battle: Node = (load(BATTLE) as PackedScene).instantiate()
	_reserve.assign(battle.get_node("DeckManager").starter_reserve)
	_draw_count = battle.turn_draw_count
	main.free()
	battle.free()
	_starters = POOLS.starter_cards()
	# 每个配置独立汇总，输出保留一位小数。
	var completed: int = 0
	for biome: String in POOLS.BIOMES:
		_pools.clear()
		for element: int in POOLS.SCHOOLS:
			_pools.append(POOLS.cards_for(biome, element))
		for mode: String in MODES:
			# 四项依次为击败数、玩家行动次数、结算生命比例与已打出牌数。
			var total := Vector4.ZERO
			# 以实际独立对战数为分母，配置变化时不会无意沿用固定场次。
			var fights: int = 0
			# 同一只怪在不同配置下从相同的种子区间开始。
			var opponent_index: int = 0
			for rule: Resource in rules:
				if str(rule.TriggerTag) != biome + "_encounter" or rule.MonsterToSpawn.size() != 1:
					continue
				for index in trials:
					seed(initial_seed + 101 * opponent_index + index)
					total += _fight(rule.MonsterToSpawn[0], biome, mode)
					fights += 1
				opponent_index += 1
				await get_tree().process_frame
			if fights == 0 or total.y == 0:
				push_error("没有可用的单怪对照样本 " + biome)
				get_tree().quit(1)
				return
			completed += fights
			print("BALANCE %s %s 击败=%d/%d 玩家回合=%.1f 剩余生命=%.1f%% 每回合出牌=%.1f" % [
				biome, mode, total.x, fights, total.y / fights, total.z * 100 / fights, total.w / total.y])
	print("BIOME_BALANCE_RESULT fights=%d" % completed)
	get_tree().quit()


func _prepare_deck(mode: String) -> void:
	_deck.clear()
	_hand.clear()
	_discard.clear()
	if mode == "开局":
		_starters.shuffle()
		for card: Resource in _starters:
			if _deck.is_empty() or card.Element != _deck[0].Element:
				_deck.append(card)
			if _deck.size() == 2:
				break
		_deck.append_array(_reserve.slice(0, _reserve.size() - _deck.size()))
	else:
		# 混编保留前五张借牌，本境组同属性取两张，均不预先筛选攻击牌。
		for index in _reserve.size():
			if mode.begins_with("混编") and index >= _pools.size():
				_deck.append(_reserve[index - _pools.size()])
			else:
				_deck.append(_service._pick_card(_pools[index % _pools.size()]))
	_deck.shuffle()


func _draw(count: int) -> void:
	for index in count:
		if _hand.size() >= HAND_LIMIT:
			return
		if _deck.is_empty():
			_deck.assign(_discard)
			_deck.shuffle()
			_discard.clear()
		if _deck.is_empty():
			return
		_hand.append(_deck.pop_back())


func _fight(data: Resource, biome: String, mode: String) -> Vector4:
	_prepare_deck(mode)
	# 每场从独立满血角色开始，不把上一场状态或药剂带进对照。
	var hero: Node = _player_scene.instantiate()
	add_child(hero)
	if mode.ends_with("装备"):
		for item in _equipment_items:
			# 以实际物品允许的第一个槽位穿戴，触发正常套装重算。
			var equipment: Resource = load("res://resources/content/items/%s_%s.tres" % [biome, item])
			# 每件独立装备都需要独立堆叠。
			var stack: RefCounted = STACK.new()
			stack.SetItem(equipment, 1)
			stack.RollRandomStats()
			if not hero.Equipment.Equip(stack, equipment.ValidSlots[0]):
				push_error("无法穿戴 " + equipment.resource_path)
	# 敌人只禁用掉落，不覆盖任何实战属性。
	var foe: Node = MONSTER.instantiate()
	foe.BaseData = data
	add_child(foe)
	foe.Loot = null
	# 玩家生命在穿戴后回满，以免新上限被计入损失。
	var health: Node = hero.get_node("Components/HealthComponent")
	health.CurrentValue = health.MaxValue
	# 剩余进度与速度分开，速度变动会在下一次排序自动生效。
	var hero_left: float = 1.0
	# 同速同进度时与正式回合入口一致，玩家先行动。
	var foe_left: float = 1.0
	# 玩家回合数和实际打牌数分别统计。
	var turns: int = 0
	# 包含成功继续抽牌、返能之后打出的卡。
	var played: int = 0
	for tick in ACTION_LIMIT:
		if health.CurrentValue <= 0 or foe.Health.CurrentValue <= 0:
			break
		# 使用属性组件计算的速度，包含装备、急流与寒意。
		var hero_speed: float = hero.Attributes.GetEffectiveValue(4)
		# 怪物每次行动按自身速度重置进度。
		var foe_speed: float = foe.Attributes.GetEffectiveValue(4)
		# 两者同时扣减最近一次行动的时间。
		var player_acts: bool = hero_left / hero_speed <= foe_left / foe_speed
		# 去掉行动总值这一共同倍数，排序和进度保持一致。
		var delta: float = minf(hero_left / hero_speed, foe_left / foe_speed)
		hero_left = 1.0 if player_acts else maxf(0.0, hero_left - delta * hero_speed)
		foe_left = 1.0 if not player_acts else maxf(0.0, foe_left - delta * foe_speed)
		# 两个状态容器都必须接收同一个行动者，持续伤害可能提前结束战斗。
		var actor: Node = hero if player_acts else foe
		hero.Status.OnTurnStarted(actor)
		foe.Status.OnTurnStarted(actor)
		if health.CurrentValue <= 0 or foe.Health.CurrentValue <= 0:
			break
		if player_acts:
			turns += 1
			played += _player_turn(hero, foe)
		else:
			_monster_turn(foe, hero)
		hero.Status.OnTurnEnded(actor)
		foe.Status.OnTurnEnded(actor)
	# 释放前保存结果，不保留对已销毁场景的引用。
	var result := Vector4(int(foe.Health.CurrentValue <= 0 and health.CurrentValue > 0),
			turns, float(health.CurrentValue) / health.MaxValue, played)
	hero.free()
	foe.free()
	return result


func _player_turn(hero: Node, foe: Node) -> int:
	hero.Energy.Add(hero.Energy.MaxValue)
	_draw(_draw_count)
	# 所有牌即使返能也有正净消耗，能量上限是单回合安全上界。
	var count: int = 0
	for step in hero.Energy.MaxValue:
		# 同类别选能支付的最高费，不偷看后面的牌或敌方未来动作。
		var selected: Resource
		# 所有候选分数均为非负，负数表示尚未找到可打的牌。
		var priority: int = -1
		for choice: Resource in _hand:
			if choice.cost <= hero.Energy.CurrentValue:
				# 单牌最大费用小于任意两个类别的优先级差。
				var score: int = PRIORITY[choice.CardCategory] + choice.cost
				if score > priority:
					selected = choice
					priority = score
		if selected == null or foe.Health.CurrentValue <= 0:
			break
		count += 1
		_hand.erase(selected)
		hero.Energy.Subtract(selected.cost)
		# 单怪场合的扩散没有邻位，群攻和随机目标均只有一人。
		var context: RefCounted = (
			CONTEXT.Self(hero, [foe]) if selected.Skill.TargetingType == 0
			else CONTEXT.FromSingleTarget(hero, foe, [foe])
		)
		context.DrawCards = _draw
		selected.ApplyEffect(context)
		_discard.append(selected)
	_discard.append_array(_hand)
	_hand.clear()
	return count


func _monster_turn(foe: Node, hero: Node) -> void:
	# 无技能配置沿用正式普通攻击，避免对空技能调用 Execute。
	var skill: Resource = foe.GetRandomCombatSkill()
	if skill != null:
		skill.Execute(
			CONTEXT.Self(foe, [hero]) if skill.TargetingType == 0
			else CONTEXT.FromSingleTarget(foe, hero, [hero])
		)
		return
	# 与战斗管理器相同的 10 威力、物理、无五行载荷。
	var hit: RefCounted = HIT.new()
	hit.Source = foe
	hit.Target = hero
	hit.Damage = 10
	hit.Type = 0
	hit.Element = 0
	hero.get_node("Components/DamageReceiverComponent").ReceiveDamage(hit)
