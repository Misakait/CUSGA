extends Node

## 独立场景检查五境采集、技能预告、半血换招、状态结算与掉落。禁写存档，不启动正式探索。

## 测试读取真正挂在主场景上的遭遇资源，避免生成配置未绑定仍然过关。
const MAIN := "res://scenes/Main.tscn"
## 使用玩家实例受击，覆盖人物属性、防御、状态与生命组件。
const PLAYER := "res://scenes/player_scenes/player.tscn"
## 每种怪物都要通过实际场景完成初始化和预览。
const MONSTER := preload("res://scenes/monster_scenes/monster.tscn")
## 使用实际施法入口，避免重新实现选目标和伤害公式。
const CONTEXT := preload("res://core/combat/skills/skill_execution_context.gd")
## 只观察读取玩家状态的条件，剩余生命等触发器由单独的数值场景覆盖。
const CONDITIONAL := preload("res://core/combat/effects/conditional_card_effect.gd")
## 反复刷新和半血切换均通过正式预告缓存。
const INTENTS := preload("res://scripts/battle_scripts/battle_intent_controller.gd")
## 采集行为读取地形实例中的剩余次数，逐个生成操作时使用独立状态。
const TERRAIN := preload("res://resources/interaction/terrain_instance.gd")
## 生态顺序独立于战斗编号，检查金境和金卡胚的不同英文标识。
const BIOMES := {&"wood": 1, &"earth": 4, &"water": 3, &"fire": 5, &"gold": 2}
## 每个属性对应的卡胚编号，可检测战斗编号和地图次序混淆。
const EMBRYOS := ["", "wood", "metal", "water", "earth", "fire"]
## 每时段独立抽样；用固定种子和足够宽的容差检查是否错用昼夜权重。
const SAMPLES: int = 6000
## 逐招测试的受击木桩需撑过首领两个完整循环，独立难度测试仍按正常装备和生命运行。
const TEST_HEALTH: int = 10000
## 记录独立路径和对象，也能让抽样过程只命中资源缓存。
var _units: Dictionary = {}
## 仅测试期间持有原组引用，避免概率抽样每次都从磁盘重载同一批技能和掉落。
var _original_units: Dictionary = {}
## 执行到最后的招式单独计数，防止执行错误中止循环后误报。
var _executed: Dictionary = {}
## 各元素累计数量，独立于生成工具。
var _elements: Dictionary = {}
## 累计失败数量决定最终进程退出码。
var _failed: int = 0
## 本场景只复用一个玩家，每只怪开打前清除所有临时属性。
var _hero: Node
## 统计实际生成了遭遇操作的采集行为数量，排查漏填标签的地图。
var _sources: int = 0


## 注入的时钟只控制测试实例，不影响存档日期。
class Clock extends Node:
	## 与生产时间组件字段兼容，默认先测白天。
	# gdlint:ignore = class-variable-name
	var IsNight: bool = false


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	get_node("/root/SaveManager").begin_run_write_hold()
	# 主场景不入树，不订阅新一局的自动保存。
	var main: Node = (load(MAIN) as PackedScene).instantiate()
	# 只从场景的真实节点取池和概率。
	var manager: Node = main.get_node("Gameplay/EncounterManager")
	_expect(manager.GatheringRules.size() == 15 and manager.bestiary != null, "原始规则或扩展池未绑定")
	_expect(is_equal_approx(manager.BaseGatheringSpawnChance, 0.04), "白天基础率")
	_expect(is_equal_approx(manager.NightChanceMultiplier, 3.0), "夜晚倍率")
	_hero = (load(PLAYER) as PackedScene).instantiate()
	add_child(_hero)
	# 减益会令属性组件同步生命上限，只改生命组件会在中途被还原为 1000。
	var target_stats: Resource = _hero.Attributes.InitialData.duplicate()
	target_stats.BaseMaxHealth = TEST_HEALTH
	_hero.Attributes.InitializeWithData(target_stats)
	await get_tree().process_frame
	for biome: StringName in BIOMES:
		_check_terrain(biome)
		# 各属性都要覆盖本境六个位置，首组必须是当地系。
		var paths: PackedStringArray = manager.bestiary.habitats[StringName(biome + "_encounter")]
		_expect(paths.size() == 30, "生态数量 " + biome)
		# 实际查询资源的属性，不以文件名猜测战斗五行。
		var local: Dictionary = {}
		for index in paths.size():
			# 在原生资源和导出包中都必须能按索引加载。
			var data: Resource = load(paths[index])
			_expect(data != null and not _units.has(paths[index]), paths[index])
			if data == null:
				continue
			_units[paths[index]] = data
			local[data.ElementalProperty] = local.get(data.ElementalProperty, 0) + 1
			_elements[data.ElementalProperty] = _elements.get(data.ElementalProperty, 0) + 1
			_expect((index < 6) == (data.ElementalProperty == BIOMES[biome]), data.MonsterName + " 本地组")
			_check_unit(data, biome, index % 6, manager)
		_expect(local.size() == 5 and local.values().all(func(n): return n == 6), "五行分布 " + biome)
		await get_tree().process_frame
	_expect(_units.size() == 150 and _executed.size() == 475, "怪物或已施放招式数量")
	_expect(_elements.size() == 5 and _elements.values().all(func(n): return n == 30), "每系应有30种")
	_check_originals(manager)
	_check_draws(manager)
	main.free()
	_expect(_sources == 378, "采集行为覆盖变化")
	print("BESTIARY_RUNTIME_RESULT units=%d moves=%d sources=%d failures=%d" % [
		_units.size(), _executed.size(), _sources, _failed
	])
	get_tree().quit(0 if _failed == 0 else 1)


func _check_terrain(biome: StringName) -> void:
	# 逐个检查生产房间内的行为，不能只看主场景挂载了哪些标签。
	var directory: String = "res://resources/content/terrain/" + biome + "/"
	# 商店、传送点与常规房间都要覆盖。
	var rooms: int = 0
	for filename: String in ResourceLoader.list_directory(directory):
		if not filename.ends_with(".tres"):
			continue
		rooms += 1
		# 使用房间内实际绑定的可重复采集行为产生操作。
		var profile: Resource = load(directory + filename)
		for entry: Resource in profile.TerrainPool:
			# 每个候选独立构造，避免重复采集次数干扰下一项。
			var terrain: RefCounted = TERRAIN.new()
			terrain.TerrainData = entry.TerrainData
			# 一次采集至多有一条遭遇操作，命中概率留给管理器。
			var matches: int = 0
			for op: Dictionary in terrain.TerrainData.InteractionBehavior.build_ops(_hero, terrain):
				if op.type == "check_gathering_encounter":
					matches += 1
					_expect(op.gathering_tag == biome + "_encounter", filename + " 采集标签跨境")
			_expect(matches == 1, filename + " 缺少或重复遭遇操作")
			_sources += matches
	_expect(rooms == 12, biome + " 地图数量不符")


func _check_unit(data: Resource, biome: StringName, index: int, manager: Node) -> void:
	# 实际遭遇先复制基础属性再交给场景，不能写坏共享配置。
	var scaled: Resource = manager.ScaleEncounterMonsters(null, [data])[0]
	_expect(
		scaled != data and scaled.InitialAttributes != data.InitialAttributes,
		data.MonsterName + " 共用属性"
	)
	_expect(
		scaled.SkillSet == data.SkillSet and scaled.drop_pool == data.drop_pool,
		data.MonsterName + " 丢失技能或掉落"
	)
	# 生产场景自动绑定属性、名称、技能与战利品。
	var foe: Node = MONSTER.instantiate()
	foe.BaseData = scaled
	add_child(foe)
	_expect(
		foe.Health.MaxValue == int(data.InitialAttributes.BaseMaxHealth),
		data.MonsterName + " 生命上限"
	)
	_expect(
		foe.Attributes.GetEffectiveValue(4) == data.InitialAttributes.BaseSpeed,
		data.MonsterName + " 速度"
	)
	_expect(foe.Loot.DropTable == data.drop_pool, data.MonsterName + " 掉落绑定")
	_expect(scaled.encounter_rank == maxi(0, index - 3), data.MonsterName + " 档位丢失")
	_expect(
		foe.get_node("Sprite2D/ElementCaption").text.begins_with(data.rank_label),
		data.MonsterName + " 档位显示"
	)
	_check_drops(data, biome, index)
	foe.Loot = null
	# 测实际字体宽度，不能用字数估计预告与怪物名称是否超出卡面。
	var title: Label = foe.get_node("CardName")
	_expect(title.text == data.MonsterName and _fits(title), data.MonsterName + " 标题")
	# 面板读取的内容必须与战斗执行槽位相同。
	var previews: Array = foe.SkillComponent.GetSkillPreviews()
	# 开局循环中的实际顺序需要与预览一致。
	var moves: Array = foe.GetCombatSkills()
	# 文本项目正常而打包丢失数组时，避免空循环跳过执行断言却只留下间接错误。
	_expect(data.SkillSet.action_order.size() >= 3, data.MonsterName + " 常规循环未导出")
	_expect(
		(not data.SkillSet.desperate_order.is_empty()) == (index == 5),
		data.MonsterName + " 半血循环未导出"
	)
	_expect(
		moves.size() == (4 if index == 5 else 3) and moves.size() == previews.size(),
		data.MonsterName + " 招式数"
	)
	for i in moves.size():
		_expect(
			previews[i].DisplayName == moves[i].CardName,
			data.MonsterName + " 招式名"
		)
		_expect(previews[i].Description == moves[i].Description, data.MonsterName + " 预览说明")
		_expect(moves[i].Element == data.ElementalProperty, data.MonsterName + " 技能五行")
	# 每步均应显示对应的技能名，重复出招也要完整保留。
	var names := PackedStringArray()
	for slot: int in data.SkillSet.action_order:
		names.append(moves[slot - 1].CardName)
	_expect(previews[0].NormalOrderText == " → ".join(names), data.MonsterName + " 循环提示")
	names.clear()
	for slot: int in data.SkillSet.desperate_order:
		names.append(moves[slot - 1].CardName)
	_expect(previews[0].DesperateOrderText == " → ".join(names), data.MonsterName + " 阶段提示")
	_hero.Status.ClearAllStatuses()
	_hero.get_node("Components/HealthComponent").CurrentValue = TEST_HEALTH
	# 只有预告控制器能消费计划，查看详情不能推进。
	var intents: RefCounted = INTENTS.new()
	for number in data.SkillSet.action_order:
		_execute(foe, intents, moves[number - 1], number)
	# 明确锁好下一招后再压到半血，第一阶段的预告必须仍然兑现。
	intents.Refresh([foe], true)
	foe.Health.CurrentValue = floori(foe.Health.MaxValue / 2.0)
	_expect(intents.Consume(foe) == moves[0], data.MonsterName + " 预告跳招")
	# 变招时可能打断铺垫，跑到第二轮再检查上轮末招为首招留下的状态。
	for cycle in 2:
		for number in data.SkillSet.desperate_order:
			_execute(foe, intents, moves[number - 1], number, cycle == 1)
			# 变招后即使治疗到半血以上，也不能重复进出阶段或重置首招。
			foe.Health.CurrentValue = foe.Health.MaxValue
	foe.SkillComponent.Initialize(data.SkillSet)
	foe.Health.CurrentValue = foe.Health.MaxValue
	_expect(foe.GetRandomCombatSkill() == moves[0], data.MonsterName + " 再次初始化")
	intents.Clear([foe])
	foe.free()
	# 模拟施加者先退场，残留的灼烧与孢毒仍需能结算并正常广播移除通知。
	for status: RefCounted in _hero.Status.GetActiveStatusesSnapshot():
		_expect(status.Source == null, data.MonsterName + " 状态来源没有失效")
	_hero.Status.OnTurnStarted(_hero)
	_hero.Status.ClearAllStatuses()


func _execute(
	foe: Node, intents: RefCounted, move: Resource, number: int, check_combo: bool = true
) -> void:
	intents.Refresh([foe], true)
	foe.SkillComponent.GetSkillPreviews()
	intents.Refresh([foe], true)
	# 预告编号与分类必须可见且没有被连续刷新重抽。
	# 槽位编号保留在失败日志中，画面直接对照锁定技能的名称。
	var label: Label = foe.get_node("IntentLabel")
	# 预期类别由技能静态字段指定，不能因为缺少物品牌显示未分类。
	var category: String = ["未分类", "攻击", "防御", "状态"][move.intent_category]
	_expect(
		move.intent_category > 0 and label.text == "%s · %s" % [category, move.CardName] and _fits(label),
		move.CardName + " 预告槽位 " + str(number)
	)
	_expect(intents.Consume(foe) == move, move.CardName + " 实际行动")
	# 交替结算双方完整回合，孢毒、燃烧、护盾和蓄势都经过真实计时。
	foe.Status.OnTurnStarted(foe)
	_hero.Status.OnTurnStarted(foe)
	# 直接攻击无闪避对手时应实际扣血，不能只生成描述。
	var health: Node = _hero.get_node("Components/HealthComponent")
	# 读数只比较本招造成的伤害，排除回合开始结算的持续伤害。
	var before: int = health.CurrentValue
	_expect(health.MaxValue == TEST_HEALTH and before > 0, move.CardName + " 受击目标已失效")
	# 在双方轮流行动且玩家没有主动驱散时，铺垫应足以支撑整套连招。
	var consumed: Array[StringName] = []
	for effect: Resource in move.Effects:
		if effect.get_script() != CONDITIONAL or effect.Condition != CONDITIONAL.Trigger.TARGET_STATUS:
			continue
		if check_combo:
			_expect(_hero.Status.HasStatus(effect.StatusId), move.CardName + " 铺垫已过期")
		if effect.Consume:
			consumed.append(effect.StatusId)
	# 目标类型按真实资源读取，防止自疗错误施加给玩家。
	var target: RefCounted = CONTEXT.Self(foe, [_hero]) if move.TargetingType == 0 else (
		CONTEXT.FromSingleTarget(foe, _hero, [_hero])
	)
	move.Execute(target)
	for status_id in consumed:
		_expect(not _hero.Status.HasStatus(status_id), move.CardName + " 未消耗状态")
	if move.intent_category == 1:
		_expect(health.CurrentValue < before, move.CardName + " 未命中玩家")
	foe.Status.OnTurnEnded(foe)
	_hero.Status.OnTurnEnded(foe)
	foe.Status.OnTurnStarted(_hero)
	_hero.Status.OnTurnStarted(_hero)
	foe.Status.OnTurnEnded(_hero)
	_hero.Status.OnTurnEnded(_hero)
	_executed[move.CardId] = true


func _fits(label: Label) -> bool:
	# 只比较文字本体和容器宽度，独立场景未入树前 size 可能为零。
	var size: int = label.get_theme_font_size("font_size")
	# 使用卡面实际字体进行排版，中文字符宽度受字体与字号共同影响。
	var font: Font = label.get_theme_font("font")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= label.size.x


func _check_drops(data: Resource, biome: StringName, index: int) -> void:
	# 普通、精英、首领三档分别抽三、四、五次。
	var draws: int = 3 + maxi(index - 3, 0)
	# 从实际战利品表逐项检查，不能只比较总权重。
	var pool: Resource = data.drop_pool
	_expect(pool.draw_count == draws and pool.entries.size() == 6, data.MonsterName + " 掉落档位")
	# 材料、遗珍、两类卡胚、遗珍武器、皮革顺序固定。
	var sum_weights: int = 0
	for entry: Resource in pool.entries:
		_expect(entry.drop_item != null and entry.drop_weight > 0, data.MonsterName + " 非法掉落")
		sum_weights += entry.drop_weight
	_expect(sum_weights == 100 and pool.RollLoot().size() == draws, data.MonsterName + " 无效抽取")
	_expect(
		String(pool.entries[0].drop_item.CardId).begins_with(biome + "_"),
		data.MonsterName + " 跨境材料"
	)
	_expect(String(pool.entries[1].drop_item.CardId) == biome + "_essence", data.MonsterName + " 跨境遗珍")
	_expect(
		String(pool.entries[2].drop_item.CardId) == "imprint_" + EMBRYOS[data.ElementalProperty],
		data.MonsterName + " 错胚"
	)


func _check_originals(manager: Node) -> void:
	# 实际地图与怪物五行并不一一对应，按地图核对旧组的只数和掉落。
	var sizes := {"wood": 8, "earth": 11, "water": 10, "fire": 4, "gold": 18}
	# 防止原来的三个入口在索引中重复计数。
	var seen: Dictionary = {}
	# 逐个施放旧组的每个技能槽，随机抽样未必能发现坏招。
	var actions: int = 0
	for biome: String in sizes:
		# 正式主场景必须仍然只声明三次命中判定。
		var tag := StringName(biome + "_encounter")
		# 读取运行时绑定的路径而非测试自行扫描资源目录。
		var paths: PackedStringArray = manager.bestiary.legacy_habitats[tag]
		_expect(paths.size() == sizes[biome], "原组数量 " + biome)
		# 抽取机会与单次权重都必须保持不变。
		var attempts: int = 0
		for rule: Resource in manager.GatheringRules:
			if rule.TriggerTag == tag:
				attempts += 1
				_expect(is_equal_approx(rule.ExtraChanceMultiplier, 1.0), "命中倍率 " + biome)
				_expect(manager.bestiary.includes_rule(tag, rule.MonsterToSpawn), "原组入口 " + biome)
		_expect(attempts == 3, "命中判定数量 " + biome)
		for path: String in paths:
			_expect(not seen.has(path) and not _units.has(path), "重复收录 " + path)
			seen[path] = true
			# 使用与开发者点选相同的白名单，再经过正式的地形数值缩放。
			var source: Resource = manager.bestiary.pick_specific(path)
			_expect(source != null and source.encounter_rank == 0, "旧怪应为普通档 " + path)
			if source == null:
				continue
			_original_units[path] = source
			# 实例化怪物确保角色行为和数据文件一致，使用测试英雄承接技能效果。
			var foe: Node = MONSTER.instantiate()
			foe.BaseData = manager.ScaleEncounterMonsters(null, [source])[0]
			add_child(foe)
			_expect(foe.Health.MaxValue == int(source.InitialAttributes.BaseMaxHealth), path + " 生命上限")
			_expect(
				foe.Loot.DropTable == source.drop_pool and source.drop_pool.RollLoot().size() == 3,
				path + " 掉落"
			)
			_expect(String(source.drop_pool.entries[1].drop_item.CardId) == biome + "_essence", path + " 遗珍")
			foe.Loot = null
			# 检测没有可用技能、只剩测试卡或预览丢失的情况。
			var moves: Array = foe.GetCombatSkills()
			# 原组与玩家牌共用旧技能，预览和行动只能使用本怪的副本。
			for index: int in moves.size():
				# 设计值来自共享表，重复初始化时不得重复累加。
				var original: Resource = source.SkillSet.Skills[index].Skill
				# 对比底层伤害效果，排除仅改变预览文字的假阳性。
				var expected: int = original.Effects[0].BaseDamage + source.SkillSet.base_damage_bonus
				_expect(
					moves[index] != original and moves[index].Effects[0].BaseDamage == expected,
					path + " 独立威力"
				)
				_expect(moves[index].Description.contains(str(expected)), path + " 预览威力")
			_expect(
				moves.size() >= 3 and moves.size() == foe.SkillComponent.GetSkillPreviews().size(),
				path + " 技能槽"
			)
			_expect(foe.GetRandomCombatSkill() in moves, path + " 随机行动")
			for move: Resource in moves:
				_expect(not move.CardName.contains("测试") and not move.Effects.is_empty(), path + " 正式招式")
				_hero.Status.ClearAllStatuses()
				_hero.get_node("Components/HealthComponent").CurrentValue = TEST_HEALTH
				move.Execute(CONTEXT.FromSingleTarget(foe, _hero, [_hero]))
				actions += 1
			_hero.Status.ClearAllStatuses()
			foe.free()
	_expect(seen.size() == 51, "原组覆盖不完整")
	print("LEGACY_RUNTIME_RESULT units=%d slots=%d" % [seen.size(), actions])


func _check_draws(manager: Node) -> void:
	# 固定事件序列，验证昼夜池、本地权重和旧组比例，循环中使用生产的随机选怪方法。
	seed(521713)
	# 测试会调整候选率，只复制配置，不能改写主场景的共享资源。
	var pool: Resource = manager.bestiary.duplicate(true)
	manager.bestiary = pool
	for tag: StringName in pool.habitats:
		for night in [false, true]:
			_check_distribution(pool, tag, night)
	# 即时遭遇不依赖时间和采集标签，也要能进入稀有池。
	var immediate: Dictionary = {}
	for i in SAMPLES:
		# 从正式入口检查结果对象完整性，而不只是单独调用池方法。
		var result: RefCounted = manager.ResolveImmediateEncounter()
		_expect(result.Triggered and not result.MonsterToSpawn.is_empty(), "即时遭遇没有给出怪物")
		immediate[result.MonsterToSpawn[0].resource_path] = true
	_expect(immediate.size() == 201, "即时入口没有覆盖全部新怪和旧组")
	# 给时间组件一个可控的昼夜，验证原始概率与夜间装备修正仍能拦截遭遇。
	var clock := Clock.new()
	manager.TimeSystemNode = clock
	manager.BaseGatheringSpawnChance = 1.0
	pool.legacy_percent = 0
	_expect(not manager.ResolveGatheringEncounter(&"missing").Triggered, "错误标签触发")
	for tag: StringName in pool.habitats:
		clock.IsNight = false
		# 夜间装备抑制不影响白天命中。
		var hit: RefCounted = manager.ResolveGatheringEncounter(tag, 0.0)
		_expect(hit.Triggered and hit.MonsterToSpawn[0].resource_path in pool.habitats[tag], "白天采集跨境")
		_expect(hit.SpawnMessage.contains(hit.MonsterToSpawn[0].MonsterName), "遭遇提示未更新")
		clock.IsNight = true
		_expect(not manager.ResolveGatheringEncounter(tag, 0.0).Triggered, "夜间装备未抑制遭遇")
		_expect(
			manager.ResolveGatheringEncounter(tag).MonsterToSpawn[0].resource_path in pool.habitats[tag],
			"夜间采集跨境"
		)
	pool.legacy_percent = 100
	# 白天必定命中第一条规则，回退时应保留完整配置。
	var legacy: RefCounted = manager.ResolveGatheringEncounter(&"wood_encounter")
	_expect(
		legacy.MonsterToSpawn[0].resource_path in pool.legacy_habitats[&"wood_encounter"],
		"原组应在本境"
	)
	pool.legacy_habitats.clear()
	legacy = manager.ResolveGatheringEncounter(&"wood_encounter")
	_expect(legacy.MonsterToSpawn == manager.GatheringRules[0].MonsterToSpawn, "关闭扩展池应保留原组")
	manager.TimeSystemNode = null
	clock.free()


func _check_distribution(pool: Resource, tag: StringName, night: bool) -> void:
	# 每个时段都必须能取到本境全部怪物。
	var seen: Dictionary = {}
	# 旧组保留计数不会参与新池的条件概率。
	var original: int = 0
	# 每一只老怪都必须有机会从正式采集抽中，昼夜分别检查。
	var originals: Dictionary = {}
	# 六个位置按组内编号累计，日夜扭转前两个位置的权重。
	var slots: Array[int] = [0, 0, 0, 0, 0, 0]
	# 本地怪物组是每境路径表的前六只。
	var native: int = 0
	for draw in SAMPLES:
		# 不允许因抽中旧组而再抛一次采集概率。
		var pick: Resource = pool.pick_gathering(tag, night)
		if pick == null:
			_expect(false, "正式采集命中了空资源 " + tag)
			continue
		if pick.resource_path in pool.legacy_habitats[tag]:
			originals[pick.resource_path] = true
			original += 1
			continue
		# 查真实路径所属的位置，防止把其他境的同五行怪物分进来。
		var index: int = pool.habitats[tag].find(pick.resource_path)
		if index < 0:
			_expect(false, "跨境遭遇 " + pick.resource_path)
			return
		seen[index] = true
		slots[index % 6] += 1
		native += int(index < 6)
	# 新池内的条件频率与总命中概率必须分开比较。
	var total: float = SAMPLES - original
	_expect(originals.size() == pool.legacy_habitats[tag].size(), "原组抽取覆盖 " + tag)
	_expect(seen.size() == 30 and absf(float(original) / SAMPLES - 0.15) < 0.035, "旧组占比与覆盖 " + tag)
	_expect(absf(native / total - 0.5) < 0.04, "本地属性占比 " + tag)
	# 预期值独立于池的序列化数据，避免配置交换时测试同时交换。
	var weights: Array = [12, 30, 18, 16, 18, 6] if night else [30, 12, 20, 20, 14, 4]
	for index in slots.size():
		_expect(absf(slots[index] / total - weights[index] / 100.0) < 0.035, "昼夜权重 " + tag)


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failed += 1
		push_error(message)
