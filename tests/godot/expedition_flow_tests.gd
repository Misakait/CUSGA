extends "res://tests/godot/biome_skill_flow_tests.gd"

## 在独立运行的正式主场景中测试满包、地面堆叠、经验、沿途集市和待领余量。
## 复用主场景的开局存档写保护，不执行真实结算，也不写玩家档案。

## 可重复堆叠的基础材料，模拟全满背包中只有一种原料可消耗。
const FIBER := preload("res://resources/content/items/wood_fiber.tres")
## 通用填充材料，不参与麻绳配方。
const STONE := preload("res://items/items/littlerock.tres")
## 两批消耗整组、只做一批不腾格的正式配方。
const ROPE := "res://resources/content/recipes/rope.tres"
## 可带随机词条的装备，用于检查拾回是否重掷。
const BLADE := "res://resources/content/items/wood_blade.tres"
## 旧怪属于普通档，与精英、首领同场时按各自档位发放一次经验。
const ORDINARY := "res://resources/monster/tree_gulinshuren.tres"
## 首境原生精英。
const ELITE := "res://resources/monster/biomes/wood/wood/yao_wood_wood_05.tres"
## 首境原生首领。
const BOSS := "res://resources/monster/biomes/wood/wood/yao_wood_wood_06.tres"
## 隔离的换料组件仍绑定正式货单和真实背包。
const MARKET := preload("res://core/market/market_exchange.gd")
## 集市始终不能换入探索目标。
const RELIC := preload("res://resources/content/items/wood_essence.tres")
## 在场景实例内复用同一配方，确保容量预测、扣料和集市过滤都使用同一产物。
var _rope: Resource = load(ROPE)
## 在放下和拾回前后保留同一个装备模板，避免编辑器扫描测试时就载入整组装备资源。
var _blade: Resource = load(BLADE)
## 本轮实际检查的市场数，主场景配置缺失时必须失败。
var _markets: int = 0


## 仅控制五座集市的访问顺序。把未来房间预先写到路径表不应视为已经到达。
class Route extends Node:
	## 测试模拟正式进房信号，参数为实际到达的位置。
	signal current_room_changed(position: Vector2i)
	## 起始点为非集市，尚未解锁任何区域。
	var current_position := Vector2i(-1, 0)
	## 房间坐标对应的正式地图路径，默认空表，在进入场景前注入。
	var map_road_in_map: Dictionary = {}

	## 无参数，返回空的历史足迹，保证未知房间未提前解锁。
	func get_discovered_positions() -> Array[Vector2i]:
		return []

	## 参数为本次到达的集市序号，无返回值。允许按原路重访。
	func visit(index: int) -> void:
		current_position = Vector2i(index, 0)
		current_room_changed.emit(current_position)


## 只替换局外档案和仓库的写入目标，补领、余量、重入检查均执行正式逻辑。
class ClaimSession extends "res://core/gameflow/settlement_manager.gd":
	## 每次测试独立新建档案，不访问真实存档和全局仓库。
	var archive: RefCounted = preload("res://core/progression/player_profile.gd").new()
	## 当前可入库件数，初始模拟一格只剩 1 件的空间。
	var space: int = 1
	## 记录库存信号同步回调时是否误发了第二次奖励。
	var nested: int = -1

	func _profile() -> RefCounted:
		return archive

	func _save_manager() -> Node:
		return null

	func _deposit_stack(stack: RefCounted) -> RefCounted:
		# 模拟仓库入账立即引发的再次领取，哨兵避免测试本身无限递归。
		if nested == -1:
			nested = -2
			nested = claim_pending_harvest()
		# 从独立副本中扣掉能放进仓库的部分，原始堆叠仍用于计算入库量。
		var remaining: RefCounted = stack.Duplicate()
		# 扣除量不超过剩余容量，也不能多于这次实际待领件数。
		var accepted := mini(space, stack.Amount)
		space -= accepted
		remaining.Amount -= accepted
		return remaining if remaining.Amount > 0 else null


func _run() -> void:
	# 让上一局留下的经验在主场景初始化时被清掉。
	var levels := get_node("/root/PlayerLevel")
	levels.AddExperience(65)
	_main = (load(MAIN) as PackedScene).instantiate()
	get_tree().root.add_child(_main)
	await get_tree().process_frame
	# 真实走完开局选卡，确保不是在暂停态中直接修改地图。
	var draft := _main.get_node("UI/HUDLayer/HUDRoot/SkillCardDraftScreen")
	# 抽牌顺序不影响本轮物品和成长测试。
	var cards: Array = draft.GetDrawnCards()
	draft._on_card_slot_pressed(cards[0])
	draft._on_card_slot_pressed(cards[1])
	draft._on_confirm_pressed()
	for frame in 36:
		await get_tree().process_frame
	# 玩家对象和所有入口必须来自同一局。
	var port := _main.get_node("Gameplay/GameplayPort")
	_expect(not get_tree().paused and levels.Level == 1 and levels.CurrentExperience == 0, "新局经验未重置")
	# 三档各取一只正式怪物，只在触发经验测试时载入技能和掉落依赖。
	var foes: Array[Resource] = [load(ORDINARY), load(ELITE), load(BOSS)]
	_expect(levels.add_victory_experience(foes) == 120, "不同档位经验合计错误")
	_expect(
		levels.Level == 2
		and levels.CurrentExperience == 20 and levels.GetExperienceToNextLevel() == 150,
		"升级余量"
	)
	_expect(
		port.Player.Attributes.AvailablePoints == 3 and levels.PendingAttributePoints == 0,
		"属性点重复或缺失"
	)
	_check_crafting(port.PlayerInventory, port.PlayerCrafting)
	_check_ground(port.PlayerInventory)
	await _check_markets(port.PlayerInventory)
	_check_claim()
	print("EXPEDITION_FLOW_RESULT markets=%d failures=%d" % [_markets, _failed])
	get_tree().quit(0 if _failed == 0 else 1)


func _check_claim() -> void:
	# 保持在场景树外，不能接触真实玩家的仓库与自动保存信号。
	var session := ClaimSession.new()
	# 一组两件遗珍分两次入库，用于验证按件计数而非按格计数。
	var stack: RefCounted = preload("res://resources/item/item_stack.gd").new()
	stack.SetItem(RELIC, 2)
	session.archive.add_pending_harvest([stack])
	_expect(session.get_pending_harvest_count() == 2, "开始时应有两件待领取")
	_expect(session.claim_pending_harvest() == 1 and session.nested == 0, "应只领取一件且不可重入")
	_expect(
		session.claim_pending_harvest() == 0 and session.get_pending_harvest_count() == 1,
		"满仓重试不可吞掉余量"
	)
	session.space = 1
	_expect(
		session.claim_pending_harvest() == 1 and session.get_pending_harvest_count() == 0,
		"腾格应补齐最后一件"
	)
	_expect(session.claim_pending_harvest() == 0, "补领结束后不可重复发放")
	session.free()


func _clear_bag(bag: Node) -> void:
	for index: int in bag.Capacity:
		if bag.GetStackAt(index).Item != null:
			bag.TryClearStackAt(index)


func _check_crafting(bag: Node, crafting: Node) -> void:
	_clear_bag(bag)
	bag.AddItem(FIBER, 6)
	bag.AddItem(STONE, (bag.Capacity - 1) * STONE.MaxStackSize)
	_expect(crafting.get_quantity_block_reason(_rope, 1) == "背包空间不足", "一批应缺空间")
	_expect(crafting.get_quantity_block_reason(_rope, 3) == "材料不足", "三批应缺材料")
	_expect(crafting.MaxCraftableQuantity(_rope) == 2 and crafting.CanCraft(_rope, 2), "两批应正好腾格")
	_expect(
		crafting.TryCraft(_rope, 2)
		and bag.ItemCnt(_rope.OutputItem) == 4 and bag.ItemCnt(FIBER) == 0,
		"批量产出"
	)


func _check_ground(bag: Node) -> void:
	_clear_bag(bag)
	bag.AddItem(_blade, 1)
	# 固定词条以区分两件同名装备，避免随机抽到同值使检查失效。
	var stack: RefCounted = bag.GetStackAt(0)
	stack.RolledAttributes = {0: 7, 3: 4}
	# 原物被同名不同词条的堆叠替换后，旧选择必须失效。
	var wrong: RefCounted = stack.Duplicate()
	wrong.RolledAttributes[0] = 8
	# 准备角色原地放下并验证地面记录。
	var world := _main.get_node("Gameplay/WorldInteractionCoordinator")
	# 本局实际房间，出生位置由地图生成器决定。
	var room: Vector2i = _main.get_node("MapSystem/MapWorldModel").current_position
	# 记录与地面卡必须同步增删。
	var loot := _main.get_node("RuntimeState/RoomLootStore")
	# 玩家根节点的世界坐标与拾取半径同一坐标系。
	var body := _main.get_node("PlayerChar") as Node2D
	# 在同房间先离开拾取圈，再返回，避免跨房间生成影响检查。
	var origin: Vector2 = body.global_position
	_expect(not world.try_drop_inventory_stack(0, wrong), "陈旧堆叠不应移动")
	_expect(world.try_drop_inventory_stack(0, stack.Duplicate()), "无法放下装备")
	bag.AddItem(FIBER, 6)
	_expect(world.try_drop_inventory_stack(0, bag.GetStackAt(0).Duplicate()), "无法继续放下整组")
	world._process_auto_pickup()
	_expect(
		loot.GetLoot(room).size() == 2 and bag.ItemCnt(_blade) == 0 and bag.ItemCnt(FIBER) == 0,
		"站在原地不应捡回"
	)
	if loot.GetLoot(room).size() == 2:
		_expect(loot.GetLoot(room)[0].position != loot.GetLoot(room)[1].position, "连续放下的物品完全重叠")
	body.global_position = origin + Vector2.LEFT * (world.AutoPickupRange + 80.0)
	world._process_auto_pickup()
	body.global_position = origin
	world._process_auto_pickup()
	_expect(loot.GetLoot(room).is_empty() and bag.ItemCnt(_blade) == 1, "离开再回来应只捡回一次")
	_expect(bag.ItemCnt(FIBER) == 6, "整组数量变化")
	# 拾回顺序不影响正确性，按物品身份找到装备再检查词条。
	var gear_slot: int = 0 if bag.GetStackAt(0).Item == _blade else 1
	_expect(bag.GetStackAt(gear_slot).RolledAttributes == {0: 7, 3: 4}, "拾回装备的词条发生变化")


func _check_markets(bag: Node) -> void:
	# 故意将未来地图全部放在路径表，确保只认真实进房信号。
	var route := Route.new()
	add_child(route)
	# 测试只换模型，正式配置从实际主场景读取。
	var market := MARKET.new()
	# 此节点的次数与正式场景彼此独立，验证局内状态不写入共享货单。
	var live := _main.get_node("Gameplay/MarketExchange")
	market.model = route
	market.inventory = bag
	market.stocks = live.stocks
	market.trade_limit = live.trade_limit
	market.price = live.price
	_expect(market.price == 3 and market.trade_limit == 3 and market.stocks.size() == 5, "集市规模与比例")
	for index: int in market.stocks.size():
		route.map_road_in_map[Vector2i(index, 0)] = market.stocks[index].market_scene
	add_child(market)
	await get_tree().process_frame
	_expect(market.current == null and market.remaining() == 0, "普通地图不应开市")
	for index: int in market.stocks.size():
		route.visit(index)
		_check_market(market, bag, index)
		route.visit(-1)
		_expect(market.current == null and not market.try_exchange(STONE, FIBER), "离店不可继续换")
		route.visit(index)
		_expect(market.remaining() == 0, "重访不应刷新次数")
		_markets += 1


func _check_market(market: Node, bag: Node, index: int) -> void:
	_clear_bag(bag)
	# 上一境的专属材料用于检查跨境取货，首境兑换同境另一种材料。
	var target: Resource = market.stocks[maxi(0, index - 1)].materials.back()
	# 当前境特有的非通用原料，原料种类由正式货单决定。
	var pay: Resource = market.current.materials[3]
	bag.AddItem(pay, 12)
	bag.AddItem(STONE, (bag.Capacity - 1) * STONE.MaxStackSize)
	_expect(market.remaining() == 3 and not market.try_exchange(pay, target), "满包不能硬塞")
	_expect(bag.ItemCnt(pay) == 12 and market.remaining() == 3, "满包扣款或扣次")
	bag.TryClearStackAt(1)
	_expect(
		not market.try_exchange(pay, RELIC) and not market.try_exchange(pay, _rope.OutputItem),
		"不可购买遗珍或成品"
	)
	_expect(not market.try_exchange(pay, pay), "禁止同物交换")
	if index + 1 < market.stocks.size():
		_expect(not market.try_exchange(pay, market.stocks[index + 1].materials.back()), "未到达区域提前解锁")
	for trade in 3:
		_expect(market.try_exchange(pay, target), "正常换料失败")
	_expect(not market.try_exchange(pay, target), "超过三次仍能交易")
	_expect(bag.ItemCnt(pay) == 3 and bag.ItemCnt(target) == 3, "交付数量错误")
