extends "res://tests/godot/biome_skill_flow_tests.gd"

## 独立存档目录运行。用真实采集操作进入主场景战斗，核对预告、半血、掉落和战后状态。
## 只强制测试实例的采集概率和怪物槽位，世界时间、战斗入场、卡组及胜利结算走正式路径。

## 此房间的实际可重复采集行为负责决定遭遇标签。
const PROFILE := "res://resources/content/terrain/wood/ancient_tree.tres"
## 地形实例保留倍率接口，检查缩放后的模型没有丢失档位和技能集。
const TERRAIN := preload("res://resources/interaction/terrain_instance.gd")
## 以可重复的首领锁定目标，首领必须来自正式挂载的索引。
const BOSS := "res://resources/monster/biomes/wood/wood/yao_wood_wood_06.tres"
## 按测试实例持有首领原件，验证战斗复制后的数值和引用身份，避免编辑器扫描时提前加载整组技能。
var _boss: Resource = load(BOSS)
## 胜利后按世界仓库的新增记录统计，排除只调用抽取函数却没有世界投放。
var _drops: Array[Resource] = []


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().process_frame
	# 实际完成开局选择，后续世界快照与战斗入口需要已解除暂停。
	var draft: Node = _main.get_node("UI/HUDLayer/HUDRoot/SkillCardDraftScreen")
	# 按显示顺序选两张，进入战斗后不通过人为指定手牌来推断抽牌结果。
	var cards: Array = draft.GetDrawnCards()
	draft._on_card_slot_pressed(cards[0])
	draft._on_card_slot_pressed(cards[1])
	draft._on_confirm_pressed()
	await get_tree().process_frame
	# 复制原始索引，只在测试进程内固定木境本地组的首领槽位。
	var manager: Node = _main.get_node("Gameplay/EncounterManager")
	# 采集试验结束后恢复主场景原池，防止影响整份调试名单的检查。
	var catalog: Resource = manager.bestiary
	# 调试点选应独立于采集概率。
	var chance: float = manager.BaseGatheringSpawnChance
	manager.bestiary = manager.bestiary.duplicate(true)
	manager.BaseGatheringSpawnChance = 1.0
	manager.bestiary.legacy_percent = 0
	# 木境第一组是本地木属性，将抽样限制到这组六个位置。
	var local: PackedStringArray = manager.bestiary.habitats[&"wood_encounter"]
	manager.bestiary.habitats[&"wood_encounter"] = local.slice(0, 6)
	manager.bestiary.day_weights = PackedInt32Array([0, 0, 0, 0, 0, 1])
	manager.bestiary.night_weights = manager.bestiary.day_weights
	# 与真实地形交互共用行为和操作列表，只执行遭遇项，避免混入地形原料掉落。
	var terrain: RefCounted = TERRAIN.new()
	terrain.TerrainData = load(PROFILE).TerrainPool[0].TerrainData
	# 玩家与怪物的实例在场景切换前必须归属于同一 GameplayPort。
	var port: Node = _main.get_node("Gameplay/GameplayPort")
	# 正式世界交互协调器负责存档冻结、过场创建和返回地图。
	var coordinator: Node = _main.get_node("Gameplay/WorldInteractionCoordinator")
	for op: Dictionary in terrain.TerrainData.InteractionBehavior.build_ops(port.Player, terrain):
		if op.type == "check_gathering_encounter":
			coordinator._apply_check_gathering_encounter_op(op.gathering_tag, terrain)
			break
	# 监听每一份世界掉落，不依赖掉落卡是否随后被自动拾取。
	var store: Node = _main.get_node("RuntimeState/RoomLootStore")
	store.LootAdded.connect(_on_drop)
	await _check_boss(coordinator, port)
	store.LootAdded.disconnect(_on_drop)
	_expect(_battle_finished and _drops.size() == _boss.drop_pool.draw_count, "未完成首领胜利或投放次数不符")
	manager.bestiary = catalog
	manager.BaseGatheringSpawnChance = chance
	if _battle_finished:
		await _check_picker(coordinator, manager)
	print("BESTIARY_FLOW_RESULT loot=%d failures=%d" % [_drops.size(), _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check_boss(coordinator: Node, port: Node) -> void:
	# 直到过场完成才拍摄或操作，避免淡入时误点按钮。
	var battle: Node = await _player_control(coordinator)
	if not is_instance_valid(battle):
		_expect(false, "未进入采集遭遇")
		return
	# 检查经过正式倍率入口的实例，不直接读取 BOSS 来判断战斗是否初始化。
	var foe: Node = battle.monster_manager.active_monsters[0]
	_expect(foe.BaseData.MonsterName == _boss.MonsterName and foe.BaseData != _boss, "进入了错误的怪物组")
	_expect(foe.get_node("Sprite2D/ElementCaption").text.contains("首领"), "首领卡面缺少档位")
	_expect(battle.starting_deck_data == port.GetPlayerSkillCards(), "出战卡组未传入")
	# 玩家速度 100，首领速度低于玩家。首次预告应为角芽。
	var label: Label = foe.get_node("IntentLabel")
	_expect(label.visible and label.text == "攻击 · " + _boss.SkillSet.Skills[0].Skill.CardName, "首招预告 " + label.text)
	await _capture("bestiary_battle")
	battle._on_monster_detail_requested(foe)
	# 整个详情读取期间不允许刷新到另一招。
	var panel: Node = battle.monster_detail_panel
	# 一招有名称和正文两个标签，招式间另有分隔线。逐个核对可见标题，不能直接数子节点。
	var titles: Array[String] = []
	for child: Node in panel._skill_list.get_children():
		if child is PanelContainer and child.visible:
			titles.append(child.get_node("%NameLabel").text)
	_expect(panel.IsPanelOpen() and panel.BuildSnapshot(foe).skills.size() == 4, "首领详情缺招")
	for i in _boss.SkillSet.Skills.size():
		_expect(_boss.SkillSet.Skills[i].Skill.CardName in titles, "未显示首领招式")
	_expect(panel._element_label.text.contains("首领"), "详情未显示首领身份")
	await _capture("bestiary_detail")
	panel.ClosePanel()
	foe.Health.CurrentValue = floori(foe.Health.MaxValue / 2.0)
	battle._refresh_battle_intents()
	_expect(label.text == "攻击 · " + _boss.SkillSet.Skills[0].Skill.CardName, "半血打断了原预告")
	# 结束玩家回合，让怪物按正式行动队列向真实主角出招。
	var health: Node = port.Player.get_node("Components/HealthComponent")
	# 角色会同时受到角芽和孢毒的伤害。
	var before: int = health.CurrentValue
	battle._on_turn_end_pressed()
	battle = await _player_control(coordinator)
	if not is_instance_valid(battle):
		_expect(false, "首领行动后未返回玩家回合")
		return
	_expect(health.CurrentValue < before and port.Player.Status.HasStatus(&"wx_spore"), "预告没有兑现为伤害和孢毒")
	_expect(label.text == "攻击 · " + _boss.SkillSet.Skills[3].Skill.CardName, "下一次预告没有进入半血循环")
	await _capture("bestiary_phase")
	# 用正式玩家伤害动作收尾，保留怪物死亡通知和胜利后世界投放。
	foe.Health.CurrentValue = 1
	# 技能可由本境刻印获得，只固定技能以消除随机手牌影响。
	var strike: Resource = load("res://resources/skill_cards/biomes/wood/metal/wx_metal_wood_11.tres")
	await battle._execute_single_action(Action.new(battle.player_manager, [foe], strike))
	battle._on_turn_end_pressed()
	for frame in MAX_FRAMES:
		await get_tree().process_frame
		if not is_instance_valid(coordinator._active_battle) and not coordinator._is_transitioning:
			break
	_expect(
		not is_instance_valid(coordinator._active_battle) and coordinator._battle_result,
		"未正常回到探索"
	)
	_expect(not port.Player.Status.HasStatus(&"wx_spore"), "战后孢毒残留")
	for item: Resource in _drops:
		_expect(_boss.drop_pool.entries.any(func(entry): return entry.drop_item == item), "掉落未命中该首领的物品池")
	_battle_finished = true


func _check_picker(coordinator: Node, manager: Node) -> void:
	# 直接调用按钮入口，验证点选只改变对手，不替换当前地图。
	var panel: Node = _main.get_node("UI/HUDLayer/HUDRoot/DevSettingsUI")
	panel._open_panel()
	# 地图控件在旧宿主或局外隐藏。
	var picker: Node = panel.get_node("%BestiaryPicker")
	_expect(picker.visible and picker.selected_id().is_empty(), "开发者面板应默认随机")
	# 以实际场景控件发出信号，不能绕过名单读取或只验证配置内容。
	var biome: OptionButton = picker.get_node("Biome")
	# 专属招式按战斗属性分组，旧怪物在第六组。
	var school: OptionButton = picker.get_node("School")
	# 具体资源由遭遇管理器再次确认，控件只持有身份和显示文本。
	var enemy: OptionButton = picker.get_node("Enemy")
	# 可从菜单请求的身份不能重复，每次应能解析到对应怪物。
	var ids: Dictionary = {}
	# 地图菜单依次是木土水火金，原组数量取自正式生态清单，独立核实菜单没有漏项。
	var originals: Array[int] = [8, 11, 10, 4, 18]
	_expect(biome.item_count == 6, "缺少随机或地图选项")
	for region in range(1, biome.item_count):
		biome.select(region)
		biome.item_selected.emit(region)
		_expect(school.item_count == 6, "属性或原组未显示")
		for group in school.item_count:
			school.select(group)
			school.item_selected.emit(group)
			_expect(enemy.item_count == (originals[region - 1] if group == 5 else 6), "组内对手数量不正确")
			for index in enemy.item_count:
				enemy.select(index)
				# 检查索引对应的实际结果，而非只判断菜单文本。
				var id: String = picker.selected_id()
				_expect(not id.is_empty() and not ids.has(id), "点选身份重复 " + id)
				ids[id] = true
				# 老组和新怪必须都能从当前池取回。
				var result: RefCounted = manager.ResolveImmediateEncounter(id)
				_expect(result.Triggered and result.MonsterToSpawn.size() == 1, "点选无效 " + id)
				if result.Triggered:
					_expect(enemy.text.ends_with(result.MonsterToSpawn[0].MonsterName), "菜单与出战不符")
	_expect(ids.size() == 201, "名单漏组")
	# 非法路径、旧规则越界或空菜单不能意外触发随机战斗。
	for invalid in ["res://scenes/Main.tscn", "-1", "15", "invalid"]:
		_expect(not manager.ResolveImmediateEncounter(invalid).Triggered, "无效点选没有拒绝")
	biome.select(0)
	biome.item_selected.emit(0)
	_expect(picker.selected_id().is_empty() and enemy.disabled and school.disabled, "无法恢复随机")
	# 进入金境本地组第六位。正常战斗依然从当前房间发起。
	biome.select(5)
	biome.item_selected.emit(5)
	enemy.select(5)
	panel._on_close_button_pressed()
	panel._open_panel()
	_expect(enemy.text == "首领·天工剑冢", "重复打开后目标丢失")
	await _capture("bestiary_picker")
	panel.get_node("%ImmediateEncounterButton").pressed.emit()
	_expect(not panel.visible and not coordinator.CanRequestImmediateEncounter(), "未关闭或可重复点选")
	# 等待第二场的过场全部结束，避免前一场对象还在释放队列时误判。
	var battle: Node = await _player_control(coordinator)
	if not is_instance_valid(battle):
		_expect(false, "没有进入指定怪物的战斗")
		return
	_expect(battle.monster_manager.active_monsters[0].BaseData.MonsterName == "天工剑冢", "选怪串场")
	await _capture("bestiary_gold")
	print("BESTIARY_PICKER_RESULT choices=%d" % ids.size())


func _player_control(coordinator: Node) -> Node:
	for frame in MAX_FRAMES:
		await get_tree().process_frame
		# 首帧可能还在开场补牌，等锁解除后再读预告。
		var battle: Node = coordinator._active_battle
		if not is_instance_valid(battle) or not battle.is_node_ready() or coordinator._is_transitioning:
			continue
		if battle.current_state == battle.BattleState.PLAYER_TURN and not battle.control_lock.is_lock:
			return battle
	return null


func _capture(key: String) -> void:
	if not OS.get_cmdline_user_args().has("--screenshots") or DisplayServer.get_name() == "headless":
		return
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	_expect(get_viewport().get_texture().get_image().save_png("user://" + key + ".png") == OK, "截图失败")


func _on_drop(_room: Vector2i, record: Dictionary) -> void:
	_drops.append(record.stack.Item)
