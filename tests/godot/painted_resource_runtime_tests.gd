extends Node

## 实际加载手绘房间，验证随机抽样的全部资源始终位于其对应景物区域。

const AREAS := preload("res://scripts/map_scripts/painted_resource_areas.gd")
const GENERATOR := preload("res://core/map/room_terrain_layout_generator.gd")
const ROOMS: Array[PackedScene] = [
	preload("res://scenes/map_scenes/map_env/wood/main/ancient_tree.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/main/spirit_bamboo_path.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/main/deep_forest.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/main/sea_of_flowers.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/main/vine_swamp.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/market/jade_abyss_exchange.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/secondary/ancient_root_tunnel.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/secondary/bamboo_wind_path.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/secondary/honey_meadow.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/secondary/mossy_valley.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/secondary/tree_shadow_path.tscn"),
	preload("res://scenes/map_scenes/map_env/wood/transmitting/gate_of_jade_abyss.tscn"),
]
var _checks: int = 0
var _failed: int = 0


func _ready() -> void:
	var rooms: Array[PackedScene] = ROOMS.duplicate()
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resources/content/content_manifest.json"))
	for data: Dictionary in manifest.maps:
		if int(data.tier) > 1:
			rooms.append(load("res://" + String(data.scene)) as PackedScene)
	for packed: PackedScene in rooms:
		_check_room(packed)
		print("PAINTED_ROOM_DONE ", packed.resource_path.get_file(), " failed=", _failed)
		await get_tree().process_frame
	print("PAINTED_RESOURCE_RESULT checks=%d failed=%d seeds=256 rooms=%d" % [_checks, _failed, rooms.size()])


func _check_room(packed: PackedScene) -> void:
	var room := packed.instantiate() as Node2D
	var room_id := packed.resource_path.get_file().get_basename()
	var context := RoomContext.new()
	context.connection_mask = 15
	context.scene_resource = MapSceneResource.new()
	context.scene_resource.scene_path = packed.resource_path
	_check(room.configure_room_context(context), "原有房间模块配置失败")
	add_child(room)
	# 地面重铺后仍由原有四向模块决定开口，逐个组合检查隐藏桥口也关闭碰撞。
	var names: Array[String] = ["Up", "Right", "Down", "Left"]
	for mask_value in range(16):
		context.connection_mask = mask_value
		_check(room.configure_room_context(context), "桥口连接组合配置失败")
		for direction in range(4):
			var connected := (mask_value & (1 << direction)) != 0
			var bridge: TileMapLayer = room.get_node("MapContainer/BridgeContainer/%sBridge" % names[direction])
			var closed: TileMapLayer = room.get_node("MapContainer/BridgeWithBoundary/%sBridgeWithBoundary" % names[direction])
			_check(bridge.visible == connected, "桥口地面与连接状态不符")
			_check(closed.visible != connected and closed.collision_enabled != connected, "封口显示和碰撞必须一起开关")
	context.connection_mask = 15
	room.configure_room_context(context)
	var profile: Resource = room.get("terrain_profile")
	for layer: TileMapLayer in room.get_node("MapContainer/Ground").get_children():
		if layer.name in [&"TileMapLayer", &"TileMapLayer2", &"WaterBasin"]:
			_check(layer.visible, "原生瓦片地面必须可见")
	_check(not room.has_node("MapContainer/Ground/Landscape"), "场景不能添加整图地表覆盖")
	var scenery: Node2D = room.get_node("MapContainer/PixelScenery")
	_check(scenery.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST, "像素景物必须使用最近邻采样")
	_check_road_layout(room)
	for seed_value in range(1, 257):
		var placements: Array = GENERATOR.new(seed_value).Generate(profile)
		var old := placements.duplicate(true)
		var arranged := AREAS.arrange(room, placements, seed_value)
		_check(arranged, "%s 随机种子 %d 没有找到完整布局" % [room_id, seed_value])
		if not arranged:
			print("PAINTED_BAD_SEED ", seed_value, " ", placements.map(func(p: Dictionary) -> String: return p.TerrainData.CardId))
			continue
		for index in range(placements.size()):
			var placement: Dictionary = placements[index]
			var material_id := String(placement.TerrainData.CardId).trim_prefix(room_id + "_")
			var matched := false
			for area: Polygon2D in room.get_node("MapContainer/PixelScenery/ResourceAreas").get_children():
				if area.get_meta("materials").has(material_id):
					matched = matched or Geometry2D.is_point_in_polygon(placement.BoardPosition, area.polygon)
			_check(matched, "%s 落在对应区域之外" % material_id)
			_check(AREAS.is_clear(room, placement.BoardPosition), "资源落在阻挡或没有地面的地方")
			_check(placement.LocalGridPos == old[index].LocalGridPos, "原有格子身份被改写")
			_check(placement.TerrainData == old[index].TerrainData, "资源种类被改写")
			_check(placement.Variance == old[index].Variance, "原有遭遇数据被改写")
			var size := Vector2(124, 170) * 0.4 * float(placement.TerrainData.WorldVisualScale)
			var rect := Rect2(placement.BoardPosition - size * 0.5, size).grow(3.5)
			for earlier in range(index):
				var other: Dictionary = placements[earlier]
				var other_size := Vector2(124, 170) * 0.4 * float(other.TerrainData.WorldVisualScale)
				_check(not rect.intersects(Rect2(other.BoardPosition - other_size * 0.5, other_size).grow(3.5)), "卡片互相遮挡")
	_check(not room.get_node("MapContainer/PixelScenery/ResourceAreas").visible, "生成区域不能在游戏画面中显示")
	var bad: Array = GENERATOR.new(27).Generate(profile)
	var original := bad.duplicate(true)
	for area: Polygon2D in room.get_node("MapContainer/PixelScenery/ResourceAreas").get_children():
		area.set_meta("materials", [])
	_check(not AREAS.arrange(room, bad, 27), "缺少匹配区域时应报告失败")
	_check(bad == original, "布局失败后不应留下部分改写的坐标")
	room.queue_free()


func _check_road_layout(room: Node2D) -> void:
	var surface := room.get_node("MapContainer/Ground/TileMapLayer2") as TileMapLayer
	var road: Dictionary = {}
	for cell: Vector2i in surface.get_used_cells():
		if surface.get_cell_atlas_coords(cell).y < 16:
			road[cell] = true
	_check(surface.has_meta("road_style"), "每张地图应明确记录道路形状")
	_check(road.size() > 50, "道路瓦片数量不足")
	if road.is_empty():
		return
	var first: Vector2i = road.keys()[0]
	var pending: Array[Vector2i] = [first]
	var reached: Dictionary = {first: true}
	while not pending.is_empty():
		var cell: Vector2i = pending.pop_back()
		for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + direction
			if road.has(next) and not reached.has(next):
				reached[next] = true
				pending.append(next)
	_check(reached.size() == road.size(), "道路不能被原水洞或障碍截断")
	var ground := room.get_node("MapContainer/Ground/TileMapLayer") as TileMapLayer
	var boundary := room.get_node("MapContainer/Boundary/TileMapLayer") as TileMapLayer
	var obstacle := room.get_node("MapContainer/Obstack/TileMapLayer") as TileMapLayer
	for cell: Vector2i in road:
		_check(ground.get_cell_source_id(cell) >= 0, "道路不能填到原地面之外")
		_check(boundary.get_cell_source_id(cell) < 0 and obstacle.get_cell_source_id(cell) < 0, "道路不能画在原实体障碍下")
	for bridge: TileMapLayer in room.get_node("MapContainer/BridgeContainer").get_children():
		var connected := false
		for cell: Vector2i in bridge.get_used_cells():
			if bridge.get_cell_atlas_coords(cell).y >= 16:
				continue
			connected = connected or road.has(cell)
			for direction: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				connected = connected or road.has(cell + direction)
		_check(connected, "弯路必须衔接原四向桥口")


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(message)
