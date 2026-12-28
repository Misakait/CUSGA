extends Node

## 独立运行此场景，使用生产玩家、怪物和技能上下文验证整套卡。无存档写入。

## 读取真实资源目录，覆盖生产开局和刻印入口。
const POOLS := preload("res://core/imprint/biome_card_pool.gd")
## 五行、抽取权重与实付材料均由刻印服务决定。
const SERVICE := preload("res://core/imprint/imprint_service.gd")
## 测试直接构造与战斗动作相同的目标组，不依赖动画时长。
const CONTEXT := preload("res://core/combat/skills/skill_execution_context.gd")
## 复用数值玩家，避免模拟节点漏掉状态修正和伤害接收器。
const PLAYER := "res://scenes/player_scenes/player.tscn"
## 真实怪物可以验证受击、状态叠加与目标选择。
const MONSTER := preload("res://scenes/monster_scenes/monster.tscn")
## 三个展示入口共用的卡面，通过真实字体测量缩放后的最长一行。
const VIEW := preload("res://scenes/skill_card_scenes/SkillCard.tscn")
## 选用单一对手固定防御与元素，消除地图换怪的干扰。
const OPPONENT := "res://resources/monster/tree_kumujing.tres"
## 让高威力与多段牌打完所有段数，击败奖励另测。
const LIFE: int = 10000

## 生产组件在入树后才建立关联，不允许在构造阶段施法。
var _hero: Node
## 只复用显示节点，数据每次重新绑定，额外检查上一张的标签是否残留。
var _face: Node2D
## 从零计数，只有完成执行和显示检查的卡才计入，防止脚本错误短路误报。
var _executed: int = 0
## 三个目标分别承担主目标和扩散的两个邻位。
var _enemies: Array[Node] = []
## 独立计数检查抽牌回调，手牌显示由实战测试覆盖。
var _drawn: int = 0
## 以卡牌编号查重，避免同一资源在两个地图重复投放。
var _known: Dictionary = {}
## 每一项失败单独打印，便于定位 500 张牌中的具体一张。
var _failed: int = 0


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	get_node("/root/SaveManager").begin_run_write_hold()
	_hero = (load(PLAYER) as PackedScene).instantiate()
	add_child(_hero)
	_face = VIEW.instantiate()
	add_child(_face)
	# 只加载一次对手配置，三位怪物共享此资源以检验独立状态。
	var opponent: Resource = load(OPPONENT)
	for index in 3:
		# 每位怪物使用独立运行时状态，但故意共享同一份配置。
		var enemy: Node = MONSTER.instantiate()
		enemy.set("BaseData", opponent)
		add_child(enemy)
		_enemies.append(enemy)
	await get_tree().process_frame
	for biome: String in POOLS.BIOMES:
		for element: int in POOLS.SCHOOLS:
			_check_pool(biome, element)
	_expect(_known.size() == 500, "五行卡牌编号应为500种")
	_expect(_executed == 500, "应逐张完成卡面检查和施放")
	_expect(POOLS.starter_cards().size() == 60, "首图三星候选数量")
	_check_combos()
	_check_payment()
	_check_thresholds()
	print("BIOME_SKILLS_RESULT cards=%d failures=%d" % [_known.size(), _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check_pool(biome: String, element: int) -> void:
	# 各地图分开验证，不允许大池掩盖某一属性缺少高星牌。
	var service := SERVICE.new()
	service.biome = biome
	# 每一档均有三个星级，数量与实际抽取权重独立。
	var stars: Dictionary = {3: 0, 4: 0, 5: 0}
	for card: Resource in service._pool_for_element(element):
		# 编号与资源身份同时检查，抓住架构上可加载但引用错牌的问题。
		var id: String = card.get("CardId")
		_expect(not id.is_empty() and not _known.has(id), "重复或空编号 " + id)
		_known[id] = card
		_expect(card.get("CardIcon") != null and card.get("Element") == element, id + " 图标或五行")
		_expect(
			card.Skill.CardId == card.CardId and card.Skill.Description == card.Description,
			id + " 技能与卡面不一致"
		)
		_expect(card.cost > 0 and card.cost <= 100 and not card.Skill.Effects.is_empty(), id + " 费用或空效果")
		_face.init_card_data(card)
		_expect(_face.get_node("CardTag").text == card.DisplayTag, id + " 标签绑定")
		for field in ["CardName", "CardTag"]:
			# 对比真实内容区域而非按汉字个数估算，像素数字和乘号宽度不同。
			var label: Label = _face.get_node(field)
			# 当前卡面的自适应字号由生产脚本设置。
			var size: int = label.get_theme_font_size("font_size")
			for line: String in label.text.split("\n"):
				# 用显示字体实测每一行的像素宽度，不把英文字母按汉字宽度估算。
				var width: float = label.get_theme_font("font").get_string_size(
					line, HORIZONTAL_ALIGNMENT_LEFT, -1, size
				).x
				_expect(width <= label.size.x, id + " 文本越界 " + line)
		stars[card.StarLevel] += 1
		_reset_units()
		_play(card)
		# 包含任何攻击的牌都须在无前置条件时至少造成一次实际伤害。
		if card.CardCategory == 1:
			_expect(
				_health(_enemies[0]) + _health(_enemies[1]) + _health(_enemies[2]) < LIFE * 3,
				id + " 未造成伤害"
			)
			if card.Skill.TargetingType in [2, 6]:
				_expect(_health(_enemies[1]) < LIFE and _health(_enemies[2]) < LIFE, id + " 遗漏范围目标")
		elif card.Skill.TargetingType != 0:
			_expect(not _statuses(_enemies[0]).GetActiveStatusesSnapshot().is_empty(), id + " 未施加敌方状态")
		else:
			_expect(
				_drawn > 0 or _health(_hero) != 450 or _energy() != 20
				or not _statuses(_hero).GetActiveStatusesSnapshot().is_empty(), id + " 未改变任何状态"
			)
		_expect(_health(_hero) > 0 and _energy() <= 100, id + " 角色资源越界")
		_executed += 1
	_expect(stars == {3: 12, 4: 6, 5: 2}, "%s / %d 星级分布不符" % [biome, element])


func _reset_units() -> void:
	_statuses(_hero).ClearAllStatuses()
	_hero.get_node("Components/HealthComponent").CurrentValue = 450
	_hero.get_node("Components/EnergyComponent").CurrentValue = 20
	_drawn = 0
	for enemy in _enemies:
		_statuses(enemy).ClearAllStatuses()
		enemy.get_node("Components/HealthComponent").InitializeMax(LIFE)


func _play(card: Resource) -> void:
	# 有三名敌人时固定选择第一名为主目标，逐段随机由效果自身完成。
	var context: RefCounted
	match card.Skill.TargetingType:
		0:
			context = CONTEXT.Self(_hero, _enemies)
		2:
			context = CONTEXT.FromPrimaryTargets(_hero, _enemies, _enemies)
		6:
			context = CONTEXT.FromSpread(_hero, _enemies[0], _enemies.slice(1), _enemies)
		_:
			context = CONTEXT.FromSingleTarget(_hero, _enemies[0], _enemies)
	context.set("DrawCards", func(count: int) -> void: _drawn += count)
	card.call("ApplyEffect", context)


func _check_combos() -> void:
	_reset_units()
	_play(_known["wx_earth_wood_01"])
	_play(_known["wx_earth_wood_01"])
	_expect(_statuses(_hero).GetStatusOrNull(&"wx_shield").ShieldAmount == 36, "两次护盾应累加")
	_play(_known["wx_metal_earth_17"])
	_expect(not _statuses(_hero).HasStatus(&"wx_shield"), "金系劈山斧应消耗土系护盾")
	_reset_units()
	_play(_known["wx_wood_wood_04"])
	_play(_known["wx_wood_wood_11"])
	_expect(_health(_hero) == 468, "药引必须读取而不移除孢毒")
	_play(_known["wx_wood_earth_17"])
	_expect(_health(_hero) == 512 and not _statuses(_enemies[0]).HasStatus(&"wx_spore"), "药王藤应耗毒治疗")
	_reset_units()
	_play(_known["wx_fire_wood_14"])
	_expect(_statuses(_enemies[0]).GetStatusOrNull(&"wx_ember").CurrentStacks == 2, "灼烧叠两层")
	_statuses(_enemies[0]).OnTurnStarted(_enemies[0])
	_expect(_health(_enemies[0]) < LIFE and _health(_enemies[1]) == LIFE, "灼烧只在持有者回合生效")
	_statuses(_enemies[0]).OnTurnEnded(_enemies[0])
	_expect(_statuses(_enemies[0]).GetStatusOrNull(&"wx_ember").CurrentStacks == 1, "结束时只退一层")
	_play(_known["wx_fire_wood_19"])
	_expect(not _statuses(_enemies[0]).HasStatus(&"wx_ember"), "爆燃应移除目标灼烧")
	_reset_units()
	_play(_known["wx_metal_wood_15"])
	_play(_known["wx_metal_wood_02"])
	_play(_known["wx_metal_wood_03"])
	_expect(
		_drawn == 2 and not _statuses(_hero).HasStatus(&"wx_edge")
		and not _statuses(_hero).HasStatus(&"wx_echo"), "抽牌与下次攻击增益消费"
	)
	_reset_units()
	_play(_known["wx_water_wood_17"])
	_expect(_energy() == 32 and _drawn == 2, "低能量时听雨返能且抽牌")
	_hero.get_node("Components/HealthComponent").CurrentValue = 1
	_play(_known["wx_fire_wood_13"])
	_expect(_health(_hero) == 1, "生命代价不能自杀")


func _check_payment() -> void:
	# 完整十连须按当前地图和所选元素出卡，付款不受实际星级影响。
	var inventory: Node = _hero.get_node("Components/InventoryComponent")
	# 没有专用胚时允许使用通用胚。
	var universal: Resource = load("res://items/imprint/universal_embryo.tres")
	# 木胚不能把最终地图的强度降回木境。
	var specific: Resource = load("res://items/imprint/wood_embryo.tres")
	inventory.AddItem(specific, 3)
	inventory.AddItem(universal, 7)
	# 同一服务实例改档，验证未缓存错误地图。
	var service := SERVICE.new()
	_expect(service.draw_first_offer(99).cards.is_empty() and service.has_first_offer(), "无效首印不能消耗机会")
	_expect(
		service.draw_first_offer(1).cards.size() == 3
		and service.draw_first_offer(5).cards.is_empty(), "同地图不能换系重领"
	)
	service.biome = "missing"
	_expect(
		service.draw(inventory, 1, specific, universal, 10).cards.is_empty()
		and inventory.ItemCnt(specific) == 3, "空池禁止扣料"
	)
	service.biome = "gold"
	# 单抽和十连共用此入口，按固定编号校验产出来源。
	var result: Dictionary = service.draw(inventory, 1, specific, universal, 10)
	_expect(
		result.cards.size() == 10 and inventory.ItemCnt(universal) == 0
		and inventory.ItemCnt(specific) == 0, "十连正确扣费"
	)
	for card: Resource in result.cards:
		_expect(String(card.CardId).begins_with("wx_wood_gold_"), "金境木系抽错池")


func _check_thresholds() -> void:
	_reset_units()
	# 余额 30 和 31 分别用于验证低能量边界以及未触发时的基础效果。
	_hero.Energy.CurrentValue = 31
	_play(_known["wx_water_wood_17"])
	_expect(_energy() == 31 and _drawn == 2, "余额31时不返能")
	_hero.Energy.CurrentValue = 30
	_play(_known["wx_water_wood_17"])
	_expect(_energy() == 42 and _drawn == 4, "余额30时应返能")
	_reset_units()
	_play(_known["wx_water_wood_01"])
	_expect(_statuses(_enemies[0]).HasStatus(&"wx_soak"), "水系应施加浸透")
	_play(_known["wx_fire_water_05"])
	_expect(not _statuses(_enemies[0]).HasStatus(&"wx_soak"), "火系蒸腾应移除浸透")
	_reset_units()
	# 同一技能遇到三个敌人时只施加缠藤，单挑时附送孢毒。
	_play(_known["wx_wood_wood_10"])
	_expect(
		_statuses(_enemies[1]).HasStatus(&"wx_bind")
		and not _statuses(_enemies[0]).HasStatus(&"wx_spore"), "多人判定或全体减益异常"
	)
	# 只传一名存活敌人作为候选，和真正的一对一遭遇相同。
	var alone: Array[Node] = [_enemies[0]]
	_known["wx_wood_wood_10"].ApplyEffect(CONTEXT.FromPrimaryTargets(_hero, alone, alone))
	_expect(_statuses(_enemies[0]).HasStatus(&"wx_spore"), "单敌奖励应触发")
	for index in 5:
		_play(_known["wx_wood_wood_04"])
	_expect(_statuses(_enemies[0]).GetStatusOrNull(&"wx_spore").CurrentStacks == 4, "孢毒不能超过4层")
	for index in 2:
		_statuses(_enemies[0]).OnTurnStarted(_enemies[0])
		_statuses(_enemies[0]).OnTurnEnded(_enemies[0])
	_expect(_statuses(_enemies[0]).GetStatusOrNull(&"wx_spore").CurrentStacks == 3, "孢毒每两回合退一层")
	_reset_units()
	# 击败判定放在最后，真实怪物的逻辑死亡会在帧末释放节点。
	_enemies[0].Loot = null
	_enemies[0].Health.CurrentValue = 1
	_play(_known["wx_fire_earth_17"])
	_expect(_health(_hero) == 486 and _health(_enemies[0]) == 0, "击败应在战斗收尾前回复36生命")


func _health(unit: Node) -> int:
	return unit.get_node("Components/HealthComponent").CurrentValue


func _energy() -> int:
	return _hero.get_node("Components/EnergyComponent").CurrentValue


func _statuses(unit: Node) -> Node:
	return unit.get_node("Components/StatusComponent")


func _expect(passed: bool, message: String) -> void:
	if not passed:
		_failed += 1
		push_error(message)
