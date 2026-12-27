extends Node

## 独立运行，验证真实 Main 的开局、地图、刻印、战斗动作和战后清理。
## 使用专用测试存档目录；测试只在当前进程向背包发放材料和手工选择目标。

## 通过真实节点触发正式初始化，不在测试中重新实现界面逻辑。
## 扫描测试脚本时只记录路径，等用例启动再载入主场景及其配方、物品与遭遇依赖。
const MAIN := "res://scenes/Main.tscn"
## 每次等待只允许有限帧，防止场景切换出错后测试无限等待。
const MAX_FRAMES: int = 900
## 失败数与退出码保持一致，便于自动化调用。
var _failed: int = 0
## 生产场景添加到根节点，保留正常的 Main 绝对路径。
var _main: Node
## 记录子流程是否走到末尾，避免脚本错误中断协程后误报通过。
var _imprint_finished: bool = false
## 只有战斗退出且完成状态清理检查后才算执行完毕。
var _battle_finished: bool = false


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().process_frame
	# 每次开局五系各一，不能越级取到金境高星牌。
	var draft: Node = _main.get_node("UI/HUDLayer/HUDRoot/SkillCardDraftScreen")
	_expect(draft.visible and get_tree().paused, "未显示开局选卡")
	# 分开检查随机、入库和实际出战，避免仅验证候选列表。
	var pool: Array = draft.GetCardPool()
	for iteration in 50:
		# 洗牌只在副本上发生，不能缩短真实卡池。
		var seen: Dictionary = {}
		for card: Resource in draft._draw_cards(pool):
			_expect(card.StarLevel == 3 and card.resource_path.contains("/biomes/wood/"), "开局跨阶")
			seen[card.Element] = true
		_expect(seen.size() == 5, "开局未覆盖五系")
	# 只选择两张，并重复发送一次确认以验证防重。
	var drawn: Array = draft.GetDrawnCards()
	draft._on_card_slot_pressed(drawn[0])
	draft._on_card_slot_pressed(drawn[1])
	# 完成信号中的同步重入也不能重复发放。
	draft.SkillCardDraftCompleted.connect(
		func(_cards: Array) -> void: draft._on_confirm_pressed(), CONNECT_ONE_SHOT
	)
	draft._on_confirm_pressed()
	draft._on_confirm_pressed()
	# GameplayPort 是正式的战斗入口。
	var port: Node = _main.get_node("Gameplay/GameplayPort")
	# 通过背包实查同一 Resource 没有同时落入两个容器。
	var inventory: Node = port.PlayerInventory
	_expect(port.GetPlayerSkillCards().size() == 2 and inventory.ItemCnt(drawn[0]) == 0, "开局入组或去重失败")
	_expect(not get_tree().paused, "选卡没有释放暂停")
	await _check_imprint(inventory)
	await _check_battle(port)
	_expect(_imprint_finished and _battle_finished, "选卡到战斗流程未完成")
	print("BIOME_FLOW_RESULT failures=%d" % _failed)
	get_tree().quit(0 if _failed == 0 else 1)


func _check_imprint(inventory: Node) -> void:
	# 按真实地图生成结果找五个房间，改变逻辑坐标，验证界面取值而不依赖玩家移动速度。
	var model: Node = _main.get_node("MapSystem/MapWorldModel")
	# 进入战斗前还原本次测试的出生点。
	var start: Vector2i = model.current_position
	# 通过背包按钮创建正式面板，验证挂载高度和地图路径。
	var backpack: Node = _main.get_node("UI/HUDLayer/HUDRoot/CenterOverlay/InventoryUI")
	backpack.Open(inventory)
	backpack._on_imprint_button_pressed()
	# 同一界面重复切图，确保没有缓存上一张地图的结果。
	var panel: Node = _main.get_node("UI/HUDLayer/HUDRoot/ImprintPanel")
	# 固定木系，分别在五个生态中消耗通用胚。
	var universal: Resource = load("res://items/imprint/universal_embryo.tres")
	inventory.AddItem(universal, 5)
	panel._select(0)
	for biome: String in ["wood", "earth", "water", "fire", "gold"]:
		# 只用真实房间路径，不能用生产查询函数自身计算期望值。
		var found: bool = false
		for pos: Vector2i in model.map_road_in_map:
			if String(model.map_road_in_map[pos]).contains("/map_env/" + biome + "/"):
				model.current_position = pos
				found = true
				break
		_expect(found, "地图缺少 " + biome)
		panel._select(1)
		_expect(panel._draw_buttons[0].text.contains("免费"), "首印入口未刷新 " + biome)
		# 首印主动选择土系，同一张地图换回木系时必须恢复正常扣料。
		var before: int = inventory.ItemCnt(universal)
		panel._perform_draw(1)
		panel._skip_reveal()
		_expect(panel._first_offer and panel._drawn_cards.size() == 3, "首印应揭晓三张牌")
		# 重开面板和改选不得重抽或重复交付。
		var offer: Array = panel._drawn_cards.duplicate()
		_expect(offer[0] != offer[1] and offer[1] != offer[2] and offer[0] != offer[2], "首印候选重复")
		for option: Resource in offer:
			_expect(String(option.CardId).begins_with("wx_earth_" + biome + "_"), "首印地图或五行错误")
		panel._confirm_selection()
		_expect(panel._confirm_button.disabled and not panel._settling, "未选择时意外消耗首印")
		panel._toggle_card(0)
		panel._toggle_card(2)
		panel._request_close()
		panel.Open()
		_expect(panel._drawn_cards == offer and panel._selected_indices == [2], "首印候选或改选结果丢失")
		panel._confirm_selection()
		await get_tree().create_timer(0.65).timeout
		_expect(inventory.ItemCnt(offer[2]) == 1 and inventory.ItemCnt(offer[0]) == 0, "首印只能交付一张")
		_expect(inventory.ItemCnt(universal) == before, "首印误扣胚")
		panel._select(0)
		_expect(not panel._can_offer(), "切换五行重复领取首印")
		panel._perform_draw(1)
		panel._skip_reveal()
		_expect(panel._drawn_cards.size() == 1, "单抽未发牌")
		# 已有待领取结果时不能扣第二次料。
		var card: Resource = panel._drawn_cards[0]
		_expect(String(card.CardId).begins_with("wx_wood_" + biome + "_"), "面板抽错池 " + biome)
		panel._perform_draw(1)
		panel._toggle_card(0)
		panel._confirm_selection()
		await get_tree().create_timer(0.65).timeout
		_expect(inventory.ItemCnt(card) == 1, "未交付刻印卡 " + biome)
	_expect(inventory.ItemCnt(universal) == 0, "卡胚扣费错误")
	model.current_position = start
	panel._refresh()
	_expect(not panel._can_offer(), "重返首图重复赠送首印")
	panel._request_close()
	backpack.Close()
	await get_tree().create_timer(0.5).timeout
	_imprint_finished = true


func _check_battle(port: Node) -> void:
	# 通过世界交互组件创建测试战斗实例，检查空卡组不会漏进场景测试牌。
	var coordinator: Node = _main.get_node("Gameplay/WorldInteractionCoordinator")
	# 与正常遭遇使用同一怪物资源，保留其真实技能和速度。
	var opponent: Resource = load("res://resources/monster/tree_kumujing.tres")
	# 与正式入口保持一致的资源数组类型，零张表示玩家主动清空出战卡组。
	var empty_cards: Array[Resource] = []
	# 使用同一只怪验证空组和正常组，避免遭遇条件干扰。
	var enemies: Array[Resource] = [opponent]
	# 只检查未入树实例的注入结果，避免两场战斗同时订阅掉落。
	var empty: Node = coordinator._create_battle_instance(empty_cards, enemies)
	_expect(empty.starting_deck_data.is_empty(), "空卡组回落到测试牌")
	empty.free()
	port.RequestEncounter(null, enemies, "技能联测")
	# 过场和怪物第一回合均为异步操作。
	var battle: Node
	for frame in MAX_FRAMES:
		await get_tree().process_frame
		battle = coordinator._active_battle
		if (
			is_instance_valid(battle) and battle.is_node_ready()
			and battle.current_state == battle.BattleState.PLAYER_TURN
		):
			break
	if not is_instance_valid(battle) or battle.current_state != battle.BattleState.PLAYER_TURN:
		_expect(false, "未进入玩家回合")
		return
	_expect(battle.starting_deck_data == port.GetPlayerSkillCards(), "玩家选卡没有进入遭遇")
	_expect(
		battle.player_hand.player_hand_card.size() == 5
		and battle.deck_manager.draw_pile_data.size() == 5, "应抽5留5"
	)
	# 在真实动作中验证抽牌回调和控制锁，之后用护盾检查跨战清理。
	var player: Node = battle.player_manager
	# 先扣费再施法，确保低能量判断以支付后的能量为准。
	var listen: Resource = load("res://resources/skill_cards/biomes/wood/water/wx_water_wood_17.tres")
	player.consume_energy(player.energy - 40)
	player.consume_energy(listen.cost)
	battle.control_lock.lock()
	await battle._execute_single_action(Action.new(player, [], listen))
	_expect(battle.player_hand.player_hand_card.size() == 7 and player.energy == 32, "实战听雨未返能和抽两张")
	_expect(battle.control_lock.is_lock, "抽牌提前释放操作锁")
	battle.control_lock.unlock()
	# 从七张手牌挑出不返能的单体借牌，走正式点击、扣费、飞行动画和弃牌流程。
	var target: Node = battle.monster_manager.active_monsters[0]
	# 七张中至少五张是借牌，八张借牌里有五张指定单体攻击。
	var chosen: Node2D = null
	battle.card_manager.check_cards_energy()
	for view: Node2D in battle.player_hand.player_hand_card:
		if (
			view.data in battle.deck_manager.starter_reserve.slice(0, 8)
			and view.data.Skill.TargetingType == 1
		):
			chosen = view
			break
	if chosen == null:
		_expect(false, "缺少可供确认的手牌")
		return
	# 施放结束时卡面会被销毁，断言保留数据资源而不再访问视图。
	var played: Resource = chosen.data
	# 通过实际扣血验证没有选中玩家或漏掉单体结算。
	var original_hp: int = target.Health.CurrentValue
	battle.card_manager._select_click_mode_card(chosen)
	battle.card_manager._selected_click_target = target
	battle.card_manager._confirm_click_mode_card()
	for frame in MAX_FRAMES:
		await get_tree().process_frame
		if not battle.control_lock.is_lock and battle.current_state == battle.BattleState.PLAYER_TURN:
			break
	_expect(
		target.Health.CurrentValue < original_hp and player.energy == 32 - played.cost,
		"手牌确认未正确扣费和命中"
	)
	_expect(
		battle.deck_manager.discard_pile_data.count(played) == 1
		and battle.player_hand.player_hand_card.size() == 6, "结算后牌未唯一进入弃牌堆"
	)
	battle.control_lock.lock()
	# 选择护盾和持续伤害，覆盖敌方行动前死亡的退出分支。
	var shield: Resource = load("res://resources/skill_cards/biomes/wood/earth/wx_earth_wood_01.tres")
	await battle._execute_single_action(Action.new(player, [], shield))
	# 伤害来源为真实玩家，但此张牌本身没有直接伤害。
	var ember: Resource = load("res://resources/skill_cards/biomes/wood/fire/wx_fire_wood_14.tres")
	# 只保留 1 点血，使击败时机稳定落在敌人回合开始。
	await battle._execute_single_action(Action.new(player, [target], ember))
	target.get_node("Components/HealthComponent").CurrentValue = 1
	target.set_meta("action_value", 0.0)
	battle.control_lock.unlock()
	battle._on_turn_end_pressed()
	for frame in MAX_FRAMES:
		await get_tree().process_frame
		if not is_instance_valid(coordinator._active_battle) and not coordinator._is_transitioning:
			break
	_expect(
		not is_instance_valid(coordinator._active_battle) and coordinator._battle_result,
		"回合开始伤害未触发胜利"
	)
	_expect(not port.Player.get_node("Components/StatusComponent").HasStatus(&"wx_shield"), "战斗护盾残留")
	_battle_finished = true


func _expect(passed: bool, message: String) -> void:
	if not passed:
		_failed += 1
		push_error(message)
