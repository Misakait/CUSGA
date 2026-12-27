extends "res://tests/godot/bestiary_flow_tests.gd"

## 在独立存档下运行。使用正式 Main、配方、碰撞查询、桥接和战斗投放。
## 只给测试角色提供原料、选定站位与最后一击的伤害条件，不跳过生产或胜利发奖。

## 使用生产物品填满测试背包，不与任何设备的产物共用堆叠。
const FILLER := preload("res://items/items/berry.tres")
## 测试建筑的固定标识，按制作和检查次序排列。
const MACHINES := ["logging_saw", "rope_spinner", "herb_garden", "fish_trap"]
## 与正式场景相同的远征服务，包含背包和地图依赖。
var _field: Node
## 仍由原输入控制器负责距离、占地、扣减和 F 键交互。
var _controller: Node
## 真实玩家的配方与库存端口。
var _port: Node
## 地图视图负责激活和卸载相邻房间。
var _view: Node2D
## 本局生产记录，保留引用以核对卸载之后的变化。
var _machines: Array[Dictionary] = []
## 各产物的测试前基数，避免把带入和制作余量误计为生产。
var _before: Dictionary = {}
## 完成阶段计数，脚本异常提前跳出子流程时不能报成功。
var _stages := 0
## 正式背包发出的放置意图总数。每张牌只能在正常退场后增加一次。
var _placement_requests := 0


func _run() -> void:
	_main = (load(MAIN) as PackedScene).instantiate()
	_main.get_node("MapSystem/MapPositionCreate").map_seed = 4863
	get_tree().root.add_child(_main)
	await get_tree().process_frame
	# 确认真实开局两张牌，解除抽卡暂停。
	var draft: Node = _main.get_node("UI/HUDLayer/HUDRoot/SkillCardDraftScreen")
	for card: Resource in draft.GetDrawnCards().slice(0, 2):
		draft._on_card_slot_pressed(card)
	draft._on_confirm_pressed()
	_controller = _main.get_node("Gameplay/BuildingController")
	_field = _main.get_node("Gameplay/FieldBuildings")
	_port = _main.get_node("Gameplay/GameplayPort")
	_view = _main.get_node("MapSystem/MapInstantiator")
	_port.BuildingPlacementRequested.connect(_count_placement)
	await _settle()
	_expect(_field.inventory == _port.PlayerInventory, "远征物资没有接入玩家背包")
	_expect(_field.model.discovered_rooms.size() == 1, "开局预载房间被算作探索")
	# 每一阶段继承上一步的世界状态，失败后不在已暂停的地图上继续操作。
	for stage: Callable in [_build_at_home, _check_scouting, _check_delivery, _check_ore, _check_drum]:
		# 即使脚本提前退出子流程而没有跑到断言，也要判定该阶段未完成。
		var before := _stages
		await stage.call()
		if _failed > 0 or _stages == before:
			break
	_expect(_stages == 5, "远征建筑子流程未完成")
	_port.BuildingPlacementRequested.disconnect(_count_placement)
	print("FIELD_RESULT stages=%d loot=%d failures=%d" % [_stages, _drops.size(), _failed])
	get_tree().quit(1 if _failed else 0)


func _settle() -> void:
	# 等待建筑碰撞、房间重建和延后一帧的生产通知。
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame


func _recipe(key: String) -> Resource:
	return load("res://resources/content/recipes/" + key + ".tres")


func _craft(key: String) -> Resource:
	# 对真实配方书做身份校验，不把测试用的自制配方注入玩家。
	var recipe := _recipe(key)
	_expect(_port.PlayerCrafting.Recipes.has(recipe), "配方书缺项 " + key)
	for ingredient: Resource in recipe.Inputs:
		_field.inventory.AddItem(ingredient.RequiredItem, ingredient.Amount)
	_expect(_port.PlayerCrafting.TryCraft(recipe), "无法合成 " + key)
	return recipe.OutputItem


func _count_placement(_item: Resource) -> void:
	_placement_requests += 1


func _place_from_menu(item: Resource, remove_during_close: bool = false) -> void:
	# 按本次开始前的实际计数比较，取消和失效时保持不变。
	var previous := _placement_requests
	# 正式背包从 HUD 按钮进入，使用它实际绑定的物品格和弹出菜单。
	var bag: Control = _main.get_node("UI/HUDLayer/HUDRoot/CenterOverlay/InventoryUI")
	_main.get_node("UI/HUDLayer/HUDRoot/BackpackButton")._pressed()
	await get_tree().create_timer(0.4).timeout
	_expect(bag._can_interact(), "背包未完成入场")
	for slot: Object in bag._slot_views:
		if bag._stack_item(slot.CurrentStack) != item:
			continue
		_expect(bag._handle_slot_use(slot), "建筑缺少菜单 " + item.CardName)
		_expect(bag._menu_item == item and _controller._placing_data == null, "打开菜单误入建造")
		bag._item_action_menu.id_pressed.emit(bag.ACTION_PLACE_BUILDING)
		_expect(_controller._placing_data == null and _placement_requests == previous, "背包退场前提前建造")
		if remove_during_close:
			_expect(_field.inventory.TryRemoveItem(item, 1), "模拟来源失效时扣牌失败")
		await get_tree().create_timer(0.3).timeout
		if remove_during_close:
			_expect(not bag.visible and _controller._placing_data == null, "来源失效仍进入放置模式")
			_expect(_placement_requests == previous, "失效来源仍发出了放置请求")
			return
		_expect(_placement_requests == previous + 1, "单次菜单操作发出了重复的放置请求")
		_expect(not bag.visible and _controller._placing_data == item, "背包未进入放置 " + item.CardName)
		return
	_expect(false, "实际背包中找不到建筑 " + item.CardName)


func _place(item: Resource) -> Dictionary:
	# 从近到远找合法世界坐标，使用生产控制器执行落点最终复查。
	await _place_from_menu(item)
	for radius in [108, 136, 160, 178, 209]:
		for index in 32:
			# 对所有方向采样，避开正式地形、资源点和此前建筑。
			var point: Vector2 = (
				_field.player_body.global_position + Vector2.RIGHT.rotated(index * TAU / 32.0) * radius
			)
			if not _controller._placement_failure(point).is_empty():
				continue
			# 放置失败不得悄悄读取上一栋建筑记录。
			var count: int = _field.inventory.ItemCnt(item)
			_controller._place_at(point)
			_expect(_field.inventory.ItemCnt(item) == count - 1, "未扣除一张牌 " + item.CardName)
			# 读取权威仓库记录而非视觉节点。
			var record: Dictionary = _field.building_store.GetBuildings(_field.model.current_position).back()
			_expect(record.data == item, "落地物品错误 " + item.CardName)
			await _settle()
			return record
	_controller.CancelPlacement()
	_expect(false, "找不到合法落点 " + item.CardName)
	return {}


func _approach(record: Dictionary) -> void:
	# 靠近建筑，可达性仍由实际射线和距离决定。
	var center: Vector2 = _view.current_scene.to_global(record.position)
	for index in 16:
		_field.player_body.global_position = center + Vector2.RIGHT.rotated(index * TAU / 16.0) * 76.0
		await _settle()
		if _controller._nearest_building().get("id", -1) == record.id:
			return
	_expect(false, "未能接近 " + record.data.CardName)


func _press_f() -> void:
	# 通过正式的 F 键动作触发，不直接调用交互策略。
	var press := InputEventAction.new()
	press.action = &"interact_building"
	press.pressed = true
	_controller._unhandled_input(press)


func _build_at_home() -> void:
	# 现场先放工作台，离开工作台之前制作设备。
	var station := await _place(_craft("workbench"))
	await _approach(station)
	for key: String in MACHINES:
		_craft(key)
	# 在退场过程中移走塔牌，模拟来源失效。验证结束后返还同一张牌供正式建造。
	var tower := _craft("watchtower")
	await _place_from_menu(tower, true)
	_expect(_field.inventory.AddItem(tower, 1) == 0, "恢复测试塔牌失败")
	_craft("challenge_drum")
	# 玩家站位随地形浮动，分散放置以便验证各记录。
	for index in MACHINES.size():
		_field.player_body.global_position = _view.current_scene.to_global(
			Vector2(360 + 170 * index, 390)
		)
		await _settle()
		# 实际已扣费的设备，通过玩家端口响应背包放置。
		var item: Resource = _recipe(MACHINES[index]).OutputItem
		_controller.BeginPlacement(item)
		_controller.CancelPlacement()
		_expect(_field.inventory.ItemCnt(item) == 1, "取消建造误扣牌")
		# 每台设备保存自己的产量配置和独立进度。
		var record := await _place(item)
		_machines.append(record)
		# 初始产物与物品堆叠使用同一份真实物品。
		var output: Resource = item.Interaction.current_product(record.state)
		_before[output] = _field.inventory.ItemCnt(output)
		_expect(record.state.progress == 0, "落地即产出")
	_expect(_machines[1].data.Interaction.batch_size == 1, "麻绳应每次送一条")
	# 靠近固定产品设备，验证暂停不会影响相邻机器。
	await _approach(_machines[1])
	_press_f()
	_expect(_machines[1].state.paused and not _machines[2].state.paused, "暂停串到其他设备")
	_press_f()
	_expect(not _machines[1].state.paused, "恢复生产失败")
	await _wait_for_labels()
	await _capture("field_machines")
	_stages += 1


func _wait_for_labels() -> void:
	# 截图等待入场标题和建造飘字退场，不改变行动时间。
	if OS.get_cmdline_user_args().has("--screenshots"):
		await get_tree().create_timer(2.6).timeout


func _check_scouting() -> void:
	_field.player_body.global_position = _view.current_scene.to_global(Vector2(660, 260))
	await _settle()
	# 检查取消预览和成功落地的侦察边界。
	var tower: Resource = _recipe("watchtower").OutputItem
	_controller.BeginPlacement(tower)
	_controller.CancelPlacement()
	_expect(_field.model.get_scouted_rooms().is_empty(), "取消预览泄露了情报")
	# 真正放置一次才揭示。
	var record := await _place(tower)
	# 主线后面三间必须全部可见，支线按真实桥接计入。
	var reports: Dictionary = _field.model.get_scouted_rooms()
	_expect(reports.size() >= 3 and reports.size() == record.state.revealed, "瞭望塔未覆盖前方")
	for pos: Vector2i in reports:
		_expect(not _field.model.is_room_discovered(pos), "瞭望触发了探索")
		_expect(reports[pos].size() >= 3, "侦察没读到保证资源 " + str(pos))
	_expect(_field.model.discovered_rooms.size() == 1 and _machines[0].state.progress == 0, "瞭望误发货")
	_expect(
		tower.Interaction.inspect_site(_field, _field.model.current_position, Vector2.ZERO).has("error"),
		"同一地点不能重复消耗塔牌"
	)
	await _approach(record)
	_press_f()
	await get_tree().create_timer(0.3).timeout
	_expect(_field.atlas.visible and get_tree().paused, "塔下按 F 没有进入舆图")
	# 查看第一间预告，验证实际右侧面板和预报种类。
	var next: Vector2i = _field.model.start_position + Vector2i(0, 1)
	_expect(
		_field.atlas._rooms[next].scouted
		and not _field.atlas._rooms[_field.model.start_position].scouted,
		"地图标记混淆"
	)
	_expect(_field.atlas._sidebar_room == next, "塔下没有显示最近的主路情报")
	for pos: Vector2i in reports:
		# 瞭望区域的每座岛都应出现在首次打开的视口内，且塔标可直接命中。
		var point: Vector2 = _field.atlas.map_canvas.get_room_canvas_position(pos)
		# 用实际画布的位置和缩放检查显示范围。
		var screen: Vector2 = _field.atlas.map_canvas.get_transform() * point
		_expect(Rect2(Vector2.ZERO, _field.atlas.viewport_control.size).has_point(screen), "侦察目标在屏外")
		_expect(_field.atlas._overlay.hit_test(point).get("room") == pos, "侦察图标没有命中房间")
	_expect(_field.atlas._resource_list.get_child_count() == reports[next].size(), "物资栏未按预报展示")
	await _capture("field_lookout")
	_field.atlas.hide_map()
	await get_tree().create_timer(0.4).timeout
	_expect(not get_tree().paused, "瞭望后舆图未归还暂停")
	_stages += 1


func _move_to(pos: Vector2i) -> void:
	# 与步行过桥一致，先让后台读取和挂载收尾，不能抢在工作线程之前同步取同一场景。
	for frame in MAX_FRAMES:
		if _view.is_room_active(pos) or not _view.prioritize_room(pos):
			break
		await get_tree().process_frame
	if not _view.is_room_active(pos):
		_expect(false, "相邻岛屿未能加载 " + str(pos))
		return
	# 只走真实桥，和正式地图预览一样在切房成功后同步角色位置。
	_expect(_view.load_scene_at(pos), "无法通过相邻桥 " + str(pos))
	_field.player_body.global_position = _view.to_global(
		_field.model.world_origin_for(pos) + Vector2(640, 360)
	)
	await _settle()
	_expect(_field.model.current_position == pos, "房间已回退 " + str(pos))


func _check_delivery() -> void:
	# 反复过同一座桥只能获得一次进度，篝火和过夜也不能推进机器。
	var start: Vector2i = _field.model.start_position
	await _move_to(start + Vector2i(0, 1))
	_expect(not _field.model.is_room_scouted(start + Vector2i(0, 1)), "已到达仍用预报")
	_expect(not _port.PlayerCrafting.GetRecipeBlockReason(_recipe("rope_spinner")).is_empty(),
		"工作台不在本房仍然允许远程制作")
	await _move_to(start)
	await _move_to(start + Vector2i(0, 1))
	get_node("/root/TimeSystem").PassTime(200)
	await _settle()
	_expect(_machines[0].state.progress == 1, "原地等待、回头或重复过桥被多计")
	await _move_to(start + Vector2i(0, 2))
	_expect(_machines[0].state.progress == 2 and not _view.is_room_active(start), "未正确卸载起点")
	for item: Resource in _before:
		_expect(_field.inventory.ItemCnt(item) == _before[item], "未满三间提前发货")
	await _move_to(start + Vector2i(0, 3))
	for record: Dictionary in _machines:
		# 同一轮对齐每种机器的准确交付量。
		var item: Resource = record.data.Interaction.current_product(record.state)
		_expect(_field.inventory.ItemCnt(item) == _before[item] + record.data.Interaction.batch_size,
			"没有正常投递 " + item.CardName)
		_expect(record.state.progress == 0, "成功入包没有清空进度")
	# 只保留填充物，确保已有同类堆也无法接收。让机器在满包状态多走一轮。
	for item: Resource in _before:
		_field.inventory.TryRemoveItem(item, _field.inventory.ItemCnt(item))
	_field.inventory.AddItem(FILLER, _field.inventory.Capacity * FILLER.MaxStackSize)
	for step in range(4, 10):
		await _move_to(start + Vector2i(0, step))
	for record: Dictionary in _machines:
		_expect(record.state.progress == 3, "背包满时没有锁住一批")
	# 停机后移除一台等待中的设备，腾空时不应给已拆建筑发货。
	var removed: Dictionary = _machines.pop_back()
	_expect(_field.building_store.RemoveBuilding(start, removed.id), "测试拆除失败")
	_field.inventory.TryRemoveItem(FILLER, _field.inventory.ItemCnt(FILLER))
	await _settle()
	_expect(
		_field.inventory.ItemCnt(removed.data.Interaction.current_product(removed.state)) == 0,
		"拆除后仍在补发"
	)
	for record: Dictionary in _machines:
		_expect(_field.inventory.ItemCnt(record.data.Interaction.current_product(record.state)) ==
			record.data.Interaction.batch_size, "满包补发数量错误")
	# 进入土境后木境机器仍保留，支路首次到达同样计入生产。
	await _move_to(start + Vector2i(0, 10))
	_expect(_machines[1].state.progress == 1, "跨生态后进度丢失")
	_stages += 1


func _check_ore() -> void:
	# 预备一张合法陶窑牌，放到土境现场，确认矿机仍受工位限制。
	var kiln: Resource = _recipe("kiln").OutputItem
	_field.inventory.AddItem(kiln, 1)
	_expect(not _port.PlayerCrafting.GetRecipeBlockReason(_recipe("ore_drill")).is_empty(), "矿机绕过陶窑")
	# 制作前必须靠近这座陶窑。
	var record := await _place(kiln)
	await _approach(record)
	# 真正合成并放置采矿机，先查看预选的矿物名称。
	var item := _craft("ore_drill")
	_field.player_body.global_position = _view.current_scene.to_global(Vector2(750, 370))
	await _settle()
	# 工位门禁、出货物品、切换与进度分开断言。
	var drill := await _place(item)
	_expect(drill.state.choices.size() >= 2, "本房矿种未读取")
	await _approach(drill)
	# 交互前后的具体物品必须不同。
	var previous: Resource = item.Interaction.current_product(drill.state)
	_press_f()
	# 以按 F 选中的矿种核对三间之后的实际投递。
	var selected: Resource = item.Interaction.current_product(drill.state)
	_expect(previous != selected and drill.state.progress == 0, "按 F 换矿失败")
	# 此时仍在原生态，不能投放其他生态的高级资源。
	_expect(selected.CardId == &"stone" or String(selected.CardId).begins_with("earth_"), "采矿机越级")
	# 记录之前持有量，避免把树枝等历史材料当作新掉落。
	var before: int = _field.inventory.ItemCnt(selected)
	await _wait_for_labels()
	await _capture("field_drill")
	for step in range(11, 14):
		await _move_to(_field.model.start_position + Vector2i(0, step))
	_expect(_field.inventory.ItemCnt(selected) == before + 2, "机器没有投递选定的矿种")
	# 固定种子的这列有直连支路。走出去再折返，只有首次到达支路时才增加进度。
	var main: Vector2i = _field.model.current_position
	# 不同于同列的主路，支路坐标也拥有自己的一次首次探索。
	var side := main + Vector2i(1, 0)
	_expect(_field.model.are_rooms_connected(main, side), "测试地图支路发生了变化")
	await _move_to(side)
	_expect(drill.state.progress == 1, "首次进入支路没有推进生产")
	await _move_to(main)
	_expect(drill.state.progress == 1, "从支路返回主路重复计数")
	_stages += 1


func _check_drum() -> void:
	# 通过当前生态的正式精英池锁定目标。
	var drum: Resource = _recipe("challenge_drum").OutputItem
	_expect(_field.local_elites().size() == 5, "本境精英池不全")
	# 满包测试前制作的鼓牌应保留。
	var record := await _place(drum)
	await _approach(record)
	# 追踪原始池，随后验证胜利奖励不会污染非挑战遭遇。
	var base: Resource = load(record.state.enemy)
	_expect(base.encounter_rank == 1 and base.resource_path.contains("/earth/"), "试锋鼓跨境或档位错误")
	_expect(
		not record.state.spent and not is_instance_valid(_field.coordinator._active_battle),
		"落地误开战"
	)
	await _wait_for_labels()
	await _capture("field_drum")
	# 真实掉落仓库逐笔记录普通抽取和额外奖励。
	var loot: Node = _main.get_node("RuntimeState/RoomLootStore")
	loot.LootAdded.connect(_on_drop)
	_press_f()
	# 过场入口立即锁定用途，不允许同一面鼓重入。
	_expect(record.state.spent, "挑战成功但次数未扣")
	_press_f()
	# 只有真正进入战斗并出现怪物卡，后续断言才有意义。
	var battle: Node = await _player_control(_field.coordinator)
	if not is_instance_valid(battle):
		_expect(false, "试锋鼓战斗未进入玩家回合")
		return
	# 对照入场后的怪物副本与真实卡组。
	var foe: Node = battle.monster_manager.active_monsters[0]
	_expect(foe.BaseData.MonsterName == base.MonsterName and foe.BaseData.drop_pool != base.drop_pool,
		"预告的敌人或独立奖励池错误")
	_expect(battle.starting_deck_data == _port.GetPlayerSkillCards(), "鼓战丢失正式出战组")
	# 只缩短战斗时间，仍触发正式死亡、胜利和投放。
	foe.Health.CurrentValue = 1
	# 用实际卡牌收尾。若精英先行动，仍然用真实玩家回合施放。
	var strike: Resource = load("res://resources/skill_cards/biomes/wood/metal/wx_metal_wood_11.tres")
	await battle._execute_single_action(Action.new(battle.player_manager, [foe], strike))
	battle._on_turn_end_pressed()
	for frame in MAX_FRAMES:
		await get_tree().process_frame
		if (
			not is_instance_valid(_field.coordinator._active_battle)
			and not _field.coordinator._is_transitioning
		):
			break
	loot.LootAdded.disconnect(_on_drop)
	_expect(_field.coordinator._battle_result, "精英战未正常获胜")
	_expect(
		_drops.size() == base.drop_pool.draw_count + 1 and _drops.back() == load(record.state.reward),
		"胜利奖励未进入地图掉落"
	)
	_expect(base.drop_pool.RollLoot().size() == 4, "原始精英掉落池被污染")
	_press_f()
	_expect(not _field.coordinator._is_transitioning and record.state.spent, "鼓面重复使用")
	_stages += 1
