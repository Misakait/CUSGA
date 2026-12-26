extends RefCounted

## 为大地图读取已探索房间的名称和本局资源快照，房间卸载后仍可查看。

const NAMES: RoomTransitionConfig = preload("res://resources/map/room_transition_config.tres")
const CARD_STYLE := preload("res://scripts/item_scripts/resource_card_style.gd")


## @param model 当前地图模型，提供探索记录、地图网格及房间尺寸。
## @param terrain_store 当前局的地形仓库；为空时只返回地点资料。
## @param pos 要查询的行列坐标。
## @param forecast 瞭望情报可传入保证物资的数组。普通调用仍不返回未探索房间。
## @return 未探索或无效房间返回空字典；其余房间返回名称、生态、颜色和资源点数组。
static func describe(
	model: Node, terrain_store: Node, pos: Vector2i, forecast: Variant = null
) -> Dictionary:
	if not is_instance_valid(model) or not model.has_method(&"is_room_discovered"):
		return {}
	# 只有 Model 登记过的地点可显示侦察情报，不能靠传入任意数组解锁整张地图。
	var scouted: bool = (
		forecast is Array
		and model.has_method(&"is_room_scouted")
		and model.is_room_scouted(pos)
	)
	if not scouted and not model.call(&"is_room_discovered", pos):
		return {}
	if not model.has_method(&"has_room") or not model.call(&"has_room", pos):
		return {}
	# 网格本身就包含房间标识。查询场景资源会让读档后尚未回访的房间触发磁盘读取。
	var grid: Array = model.get(&"map")
	var id := String(grid[pos.x][pos.y])
	var paths: Dictionary = model.get(&"map_road_in_map")
	var path := String(paths.get(pos, ""))
	var name_key := id
	var suffix := id.rsplit("_t", true, 1)
	if suffix.size() == 2 and suffix[1].is_valid_int() and not NAMES.room_names.has(id):
		# 旧版二、三级过渡房与一级共用同一地点、场景和地形图。
		if NAMES.room_names.has(suffix[0] + "_t1"):
			name_key = suffix[0] + "_t1"
	var biome_id := ""
	var map_types := model.get_node_or_null(^"../MapTypes") if model.get_parent() != null else null
	var biome_lookup: Variant = map_types.get(&"scene_biome") if map_types != null else null
	if biome_lookup is Dictionary:
		biome_id = String(biome_lookup.get(name_key, ""))
	if biome_id.is_empty():
		# 原野等旧存档地点可能只存在于兼容路径表，读取现有路径即可确定生态。
		if path.begins_with("res://scenes/map_scenes/map_env/"):
			biome_id = path.trim_prefix("res://scenes/map_scenes/map_env/").get_slice("/", 0)
	var fallback_name := suffix[0] if suffix.size() == 2 and suffix[1].is_valid_int() else id
	var points: Array[Dictionary] = []
	var room_size: Vector2 = model.get(&"room_size")
	if scouted:
		# 这里没有可用次数和精确坐标。预加载过的邻房也遵守同一条情报边界。
		for card: Resource in forecast:
			points.append({"name": card.CardName, "icon": card.CardIcon, "available": false,
				"status": "瞭望 · 保证出现"})
	elif (is_instance_valid(terrain_store) and terrain_store.has_method(&"GetRoomTerrainsOrEmpty")
		and room_size.x > 0 and room_size.y > 0):
		var terrains: Dictionary = terrain_store.call(&"GetRoomTerrainsOrEmpty", pos)
		var time := model.get_node_or_null(^"/root/TimeSystem") if model.is_inside_tree() else null
		var now := int(time.get(&"TotalTimePassed")) if time != null else 0
		for instance: RefCounted in terrains.values():
			if instance == null or bool(instance.get(&"IsHarvested")):
				continue
			var card := instance.get(&"TerrainData") as TerrainCardData
			if card != null:
				points.append(_resource_point(instance, card, room_size, now))
	return {
		"scouted": scouted,
		"id": id, "atlas_id": path.get_file().get_basename(),
		"name": NAMES.room_names.get(name_key, fallback_name.capitalize()),
		"biome": NAMES.biome_names.get(biome_id, biome_id.capitalize()), "biome_id": biome_id,
		"color": NAMES.biome_colors.get(biome_id, NAMES.text_color), "resources": points,
	}


static func _resource_point(instance: RefCounted, card: TerrainCardData, room_size: Vector2, now: int) -> Dictionary:
	var position: Vector2 = instance.get(&"BoardPosition")
	var behavior := card.InteractionBehavior
	var available := behavior != null
	var status := "可交互" if available else "不可用"
	if behavior is ReusableGatheringInteraction:
		var maximum: int = behavior.get_max_harvest_count()
		var count := int(instance.get(&"RemainingGatheringCount"))
		var ready := int(instance.get(&"RefreshReadyTotalTime"))
		# 离开窗口后，采集逻辑会在回访时才写回恢复状态。预览按同一时刻推算，避免开地图改变存档。
		if count < 0 or (count == 0 and ready > 0 and ready <= now):
			count = maximum
		available = count > 0
		if available:
			status = "可采集 · %d/%d 次" % [count, maximum]
		elif ready > now:
			status = "恢复中 · 还需 %d 行动值" % (ready - now)
		else:
			status = "已耗尽"
	elif behavior is GatheringInteraction:
		status = "可采集"
	return {
		"name": card.CardName if not card.CardName.is_empty() else String(card.CardId),
		"icon": card.CardIcon, "color": CARD_STYLE.BrightTint(_card_tint(card)),
		"uv": position / room_size, "available": available, "status": status,
	}


static func _card_tint(card: TerrainCardData) -> Color:
	if card.WorldTint != Color.WHITE:
		return card.WorldTint
	# 旧卡片没有材质色，沿用世界里石材、水产、木材和普通植被的配色。
	var behavior := card.InteractionBehavior
	if behavior is GatheringInteraction or behavior is ReusableGatheringInteraction:
		match String(behavior.get(&"GatheringTag")):
			"stone", "earth", "ore": return Color("b6a18b")
			"fishing", "water": return Color("63c6de")
			"wood": return Color("b69262")
	return Color("83b86d")
