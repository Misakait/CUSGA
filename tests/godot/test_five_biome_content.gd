@tool
extends McpTestSuite

## 五生态真实配置与玩法边界回归；不写玩家存档，不修改生产资源。

const INVENTORY = preload("res://entities/components/inventory_component.gd")
const CRAFTING = preload("res://entities/components/crafting_component.gd")
const CONSUMABLE = preload("res://core/items/consumable_service.gd")
const LAYOUT = preload("res://core/map/room_terrain_layout_generator.gd")
const TERRAIN = preload("res://resources/interaction/terrain_instance.gd")
const STACK = preload("res://resources/item/item_stack.gd")
const VITAL = preload("res://entities/components/vital_component_base.gd")

## 用真实时间协议累计扣费，避免测试触发玩家的天数与天赋事件。
class TestTime extends Node:
	var total: int = 0
	## 参数 amount 为行动时间点数；无返回值。
	func PassTime(amount: int) -> void:
		total += amount

## 无参数；返回本套件的稳定名称。
func suite_name() -> String:
	return "five_biome_content"

func _manifest() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://resources/content/content_manifest.json"))

func _executable_copy(data: Resource) -> Resource:
	# 编辑器加载非tool资源会创建占位实例；复制真实配置到可执行实例，生产脚本无需为测试启用编辑器执行。
	var result: Resource = data.get_script().new()
	for property: Dictionary in data.get_property_list():
		if property.name != "script" and int(property.usage) & PROPERTY_USAGE_STORAGE:
			result.set(property.name, data.get(property.name))
	return result

func _inventory() -> Node:
	var inventory: Node = INVENTORY.new()
	track(inventory)
	return inventory

func _player() -> Node:
	var player := Node.new()
	track(player)
	var components := Node.new()
	components.name = "Components"
	player.add_child(components)
	for component_name: String in ["HealthComponent", "EnergyComponent", "SatietyComponent"]:
		var component: Node = VITAL.new()
		component.name = component_name
		component.set("MaxValue", 1000 if component_name == "HealthComponent" else 100)
		components.add_child(component)
		component.call("_ready")
	return player

## 无参数，无返回值；生产物品必须全部能加载且具有唯一标识和有效图标。
func test_every_item_and_recipe_loads() -> void:
	var manifest: Dictionary = _manifest()
	var seen: Dictionary = {}
	for key: String in manifest.items:
		var data: Dictionary = manifest.items[key]
		var item: Resource = load("res://" + data.path)
		assert_true(item != null, "物品加载失败：" + key)
		if item == null:
			continue
		assert_true(item.get("CardIcon") is Texture2D, "物品缺图标：" + key)
		var identity: String = String(item.get("CardId"))
		assert_false(seen.has(identity), "清单内出现重复物品标识：" + identity)
		seen[identity] = true
	var service: RefCounted = load("res://core/crafting/crafting_service.gd").new()
	for data: Dictionary in manifest.recipes:
		var recipe: Resource = load("res://" + data.path)
		assert_true(service.call("IsRecipeValid", recipe), "配方结构无效：" + data.id)
		assert_eq(recipe.get("OutputItem"), load("res://" + manifest.items[data.output].path), "产物身份必须与地图、库存共用")

## 无参数，无返回值；从真实地图掉落出发计算包含设施前提的制作闭包。
func test_all_content_is_obtainable_without_future_materials() -> void:
	var manifest: Dictionary = _manifest()
	var obtainable: Dictionary = {"leather": true}
	for data: Dictionary in manifest.maps:
		for key: String in data.resources:
			obtainable[key] = true
	for _iteration: int in range(manifest.recipes.size()):
		var before: int = obtainable.size()
		for data: Dictionary in manifest.recipes:
			var can_make: bool = String(data.station).is_empty() or obtainable.has(data.station)
			for key: String in data.inputs:
				can_make = can_make and obtainable.has(key)
				assert_true(int(manifest.items[key].tier) <= int(manifest.items[data.output].tier), "早期配方依赖后期材料：" + data.id)
			if can_make:
				obtainable[data.output] = true
		if obtainable.size() == before:
			break
	for data: Dictionary in manifest.recipes:
		assert_true(obtainable.has(data.output), "配方或设施存在无法取得的材料：" + data.id)

## 无参数，无返回值；每张图实际生成布局必须包含承诺的资源种类且不占用同一个格子。
func test_every_map_guarantees_its_materials() -> void:
	var generator: RefCounted = LAYOUT.new(8925)
	for data: Dictionary in _manifest().maps:
		var scene: PackedScene = load("res://" + data.scene)
		var instance: Node = scene.instantiate()
		var profile: Resource = instance.get("terrain_profile")
		assert_eq(profile.resource_path, "res://" + data.profile, "真实房间未接入专属物资")
		var placed: Array = generator.call("Generate", profile)
		var cells: Dictionary = {}
		var types: Array = []
		for placement: Dictionary in placed:
			assert_false(cells.has(placement.LocalGridPos), "资源点生成重叠")
			cells[placement.LocalGridPos] = true
			types.append(placement.TerrainData)
		for entry: Resource in profile.get("GuaranteedEntries"):
			assert_true(types.has(entry.get("TerrainData")), "关键资源被随机遗漏：" + data.scene)
		instance.free()

## 无参数，无返回值；满背包制作需利用材料释放的空间，缺设施时不得扣货。
func test_station_gates_real_crafting_and_preserves_materials() -> void:
	var inventory: Node = _inventory()
	inventory.set("Capacity", 4)
	var components := Node.new()
	track(components)
	inventory.name = "InventoryComponent"
	components.add_child(inventory)
	var crafting: Node = CRAFTING.new()
	components.add_child(crafting)
	crafting.call("_ready")
	var recipe: Resource = load("res://resources/content/recipes/wood_blade.tres")
	for ingredient: Resource in recipe.get("Inputs"):
		inventory.call("AddItem", ingredient.get("RequiredItem"), ingredient.get("Amount"))
	var before: int = inventory.call("ItemCnt", recipe.get("Inputs")[0].get("RequiredItem"))
	assert_false(crafting.call("CanCraft", recipe), "没有制作台时不应制作")
	assert_true(int(crafting.call("TryCraftWithReason", recipe, 1)) != 0, "绕过界面也应检查设施")
	assert_eq(inventory.call("ItemCnt", recipe.get("Inputs")[0].get("RequiredItem")), before, "失败不能扣料")
	crafting.set("StationAccess", func(_station: StringName) -> bool: return true)
	assert_eq(crafting.call("TryCraftWithReason", recipe, 1), 0, "实际合成应扣料并生成产物")
	assert_eq(inventory.call("ItemCnt", recipe.get("OutputItem")), 1, "制作只能产生一次")

## 无参数，无返回值；补给只消耗点击的来源槽位，满状态、失效来源和重复请求不扣货。
func test_consumables_preserve_exact_source_and_reject_stale_requests() -> void:
	var inventory: Node = _inventory()
	var player: Node = _player()
	var time := TestTime.new()
	track(time)
	var service: RefCounted = CONSUMABLE.new()
	var item: Resource = _executable_copy(load("res://resources/content/items/herb_bandage.tres"))
	inventory.call("ReplaceItem", 0, item, 1)
	inventory.call("ReplaceItem", 1, item, 2)
	assert_false(service.call("TryUse", inventory, 1, item, player, time).success, "满状态不能消耗")
	assert_eq(time.total, 0, "失败不能推进时间")
	player.get_node("Components/HealthComponent").set("CurrentValue", 100)
	assert_true(service.call("TryUse", inventory, 1, item, player, time).success, "受伤时应恢复")
	assert_eq(inventory.call("GetStackAt", 0).get("Amount"), 1, "不能误扣同类其他槽位")
	assert_eq(inventory.call("GetStackAt", 1).get("Amount"), 1, "只扣来源一件")
	assert_eq(player.get_node("Components/HealthComponent").get("CurrentValue"), 320, "恢复应经生命组件")
	assert_eq(time.total, 2, "成功只结算一次耗时")
	inventory.call("TryClearStackAt", 1)
	assert_false(service.call("TryUse", inventory, 1, item, player, time).success, "过期菜单来源不得使用")
	assert_eq(time.total, 2, "失效来源不扣时间")

## 无参数，无返回值；行囊只提高目标容量，重复使用不能叠加或浪费。
func test_satchel_expands_and_repeated_use_is_free() -> void:
	var inventory: Node = _inventory()
	var player: Node = _player()
	var time := TestTime.new()
	track(time)
	var service: RefCounted = CONSUMABLE.new()
	var item: Resource = _executable_copy(load("res://resources/content/items/wood_satchel.tres"))
	inventory.call("AddItem", item, 2)
	assert_true(service.call("TryUse", inventory, 0, item, player, time).success, "应允许扩容")
	assert_eq(inventory.get("Capacity"), 32, "应按目标格数扩容")
	assert_false(service.call("TryUse", inventory, 0, item, player, time).success, "同级不能重复叠加")
	assert_eq(inventory.call("ItemCnt", item), 1, "重复使用不能消耗剩余行囊")
	assert_eq(inventory.get("Slots").size(), 32, "新增格子必须是真实库存")

## 无参数，无返回值；再生使用行动时间，不因重进房间或未到期提前刷新。
func test_gathering_regrows_only_after_due_game_time() -> void:
	var map_data: Dictionary = _manifest().maps[0]
	var profile: Resource = load("res://" + map_data.profile)
	var interaction: Resource = _executable_copy(profile.get("GuaranteedEntries")[0].get("TerrainData").get("InteractionBehavior"))
	var terrain: RefCounted = TERRAIN.new()
	interaction.call("ensure_state", terrain)
	for index: int in range(3):
		interaction.call("record_successful_harvest", terrain, 50 + index)
	assert_false(interaction.call("can_harvest", terrain, 53), "耗尽后不能立即重采")
	var due: int = terrain.get("RefreshReadyTotalTime")
	assert_false(interaction.call("can_harvest", terrain, due - 1), "到期前一刻不能刷新")
	assert_true(interaction.call("can_harvest", terrain, due), "行动时间到期应刷新")
	assert_eq(terrain.get("RemainingGatheringCount"), 3, "恢复完整次数")

## 无参数，无返回值；怪物只验证掉落池，基础属性不由五生态内容生成器改写。
func test_monsters_and_equipment_follow_biome_progression() -> void:
	var manifest: Dictionary = _manifest()
	var last_attack: int = 0
	for biome: String in ["wood", "earth", "water", "fire", "gold"]:
		for data: Dictionary in manifest.monsters:
			if data.biome != biome:
				continue
			var monster: Resource = load("res://" + data.path)
			assert_true(monster.get("InitialAttributes") != null, "怪物必须保留原有基础属性配置")
			var drops: Array = monster.get("drop_pool").call("RollLoot")
			assert_eq(drops.size(), 3, "每只怪物应掉落三次")
			for stack: RefCounted in drops:
				assert_true(stack.get("Item") != null, "不能投放无效掉落")
		var stack: RefCounted = STACK.new()
		stack.call("SetItem", load("res://resources/content/items/" + biome + "_blade.tres"), 1)
		stack.call("RollRandomStats")
		var attack: int = stack.call("GetBonus", 0)
		assert_true(attack > last_attack, "武器进阶必须提高攻击")
		last_attack = attack

## 无参数，无返回值；每套都必须有足够的合法部位触发最高阶，避免配置了无法激活的套装。
func test_all_set_tiers_can_be_equipped() -> void:
	var manifest: Dictionary = _manifest()
	for data: Dictionary in manifest.sets:
		var slots: Dictionary = {}
		for item_data: Dictionary in manifest.items.values():
			if item_data.get("set", "") != data.id:
				continue
			for slot: float in item_data.slots:
				slots[int(slot)] = true
		var set_data: Resource = load("res://resources/content/sets/" + data.id + ".tres")
		for tier: Resource in set_data.get("Tiers"):
			assert_true(slots.size() >= int(tier.get("RequiredPieces")), "套装最高阶无法穿齐：" + data.id)

## 无参数，无返回值；寄存必须转移真实数量，满格和重复请求不得复制或丢失遗珍。
func test_relic_deposit_transfers_once_and_rejects_overflow() -> void:
	var manager: Node = load("res://core/gameflow/settlement_manager.gd").new()
	track(manager)
	var run: RefCounted = load("res://core/gameflow/run_session_data.gd").new("content-test", 5)
	manager.set("_run", run)
	var inventory: Node = _inventory()
	var wood: Resource = load("res://resources/content/items/wood_essence.tres")
	var config: Resource = load("res://resources/save/settlement_config.gd").new()
	config.get("allowed_resources").assign([wood])
	manager.set("config", config)
	inventory.call("ReplaceItem", 0, wood, 64)
	assert_true(manager.call("try_select_reincarnation_item", inventory, 0, 64).ok, "遗珍应移入真实账本")
	assert_eq(inventory.call("ItemCnt", wood), 0, "成功必须从背包移走")
	assert_eq(run.call("get_harvest")[0].get("Amount"), 64, "收获保持真实数量")
	assert_false(manager.call("try_select_reincarnation_item", inventory, 0, 64).ok, "同一过期来源不能再次寄存")
	for biome: String in ["earth", "water", "fire", "gold"]:
		assert_true(run.call("add_harvest_item", load("res://resources/content/items/" + biome + "_essence.tres"), 64), "应填满五个真实收获格")
	inventory.call("AddItem", wood, 1)
	assert_false(manager.call("try_select_reincarnation_item", inventory, 0, 1).ok, "五格全满应拒绝额外遗珍")
	assert_eq(inventory.call("ItemCnt", wood), 1, "满格失败不得扣货")

## 无参数，无返回值；只开放开局商品，避免局外购买绕过后期材料和设施。
func test_shop_cannot_skip_biome_progression() -> void:
	var catalog: Resource = load("res://resources/shop/shop_catalog.tres")
	var manifest: Dictionary = _manifest()
	var stages: Dictionary = {}
	for data: Dictionary in manifest.items.values():
		stages[load("res://" + data.path)] = int(data.tier)
	assert_false(catalog.get("AlsoIncludeEveryPricedItem"), "不能把所有有价格的后期装备上架")
	for item: Resource in catalog.get("Goods"):
		assert_true(stages.get(item, 99) == 1, "开局商店不得出售高阶物品")

## 无参数，无返回值；真实物品索引与存档编解码往返必须保留新遗珍和随机装备属性。
func test_new_items_survive_save_codec_and_global_index() -> void:
	var index: Node = load("res://core/autoloads/ItemsControl.gd").new()
	track(index)
	index.set("items", index.call("load_all_items_from_items_folder"))
	var codec: GDScript = load("res://core/save/save_slot_codec.gd")
	for key: String in ["wood_essence", "gold_essence", "gold_relic_weapon", "wood_satchel"]:
		var item: Resource = load("res://resources/content/items/" + key + ".tres")
		assert_eq(index.call("get_item", StringName(key)), item, "生产索引必须包含新目录")
		var rolled: Dictionary = {0: 220, 2: 70, 7: 22} if key == "gold_relic_weapon" else {}
		var encoded: Variant = codec.call("encode_entry", item, 1, rolled)
		var decoded: Dictionary = codec.call("decode_entry", encoded, Callable(index, "get_item"))
		assert_eq(decoded.get("status"), "ok", "不能把新物品当作未知资源丢弃")
		assert_eq(decoded.get("item"), item, "读档后应保留资源身份")
		assert_eq(decoded.get("rolled"), rolled, "随机属性必须完整保留")
