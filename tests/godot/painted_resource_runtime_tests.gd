extends Node

## 实际加载手绘房间，验证随机抽样的全部资源始终位于其对应景物区域。

const AREAS := preload("res://scripts/map_scripts/painted_resource_areas.gd")
const GENERATOR := preload("res://core/map/room_terrain_layout_generator.gd")
const PLAYER := preload("res://scenes/player_scenes/PlayerChar.tscn")
const ITEM := preload("res://scenes/ItemTerrian/Item.tscn")
const INTERACTION := preload("res://core/gameflow/world_interaction_coordinator.gd")
## 固定首境房间的检查顺序；只在运行美术测试时载入场景与地形资源。
const ROOMS: Array[String] = [
	"res://scenes/map_scenes/map_env/wood/main/ancient_tree.tscn",
	"res://scenes/map_scenes/map_env/wood/main/spirit_bamboo_path.tscn",
	"res://scenes/map_scenes/map_env/wood/main/deep_forest.tscn",
	"res://scenes/map_scenes/map_env/wood/main/sea_of_flowers.tscn",
	"res://scenes/map_scenes/map_env/wood/main/vine_swamp.tscn",
	"res://scenes/map_scenes/map_env/wood/market/jade_abyss_exchange.tscn",
	"res://scenes/map_scenes/map_env/wood/secondary/ancient_root_tunnel.tscn",
	"res://scenes/map_scenes/map_env/wood/secondary/bamboo_wind_path.tscn",
	"res://scenes/map_scenes/map_env/wood/secondary/honey_meadow.tscn",
	"res://scenes/map_scenes/map_env/wood/secondary/mossy_valley.tscn",
	"res://scenes/map_scenes/map_env/wood/secondary/tree_shadow_path.tscn",
	"res://scenes/map_scenes/map_env/wood/transmitting/gate_of_jade_abyss.tscn",
]
var _checks: int = 0
var _failed: int = 0
var _player_foot: Rect2
var _item_foot: Rect2
var _interaction_range: float


func _ready() -> void:
	_player_foot = _shape_bounds(PLAYER, ^"CollisionShape2D")
	_item_foot = _shape_bounds(ITEM, ^"Collision")
	var interaction := INTERACTION.new()
	_interaction_range = interaction.InteractionRange
	interaction.free()
	# 保留首境固定样本，再追加清单中的后四境，避免重复检查。
	var rooms: Array[PackedScene] = []
	for path: String in ROOMS:
		rooms.append(load(path) as PackedScene)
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
	# 只看寻路图无法发现海面露底、旧障碍残留或桥板遮挡角色，单独核对绘制层。
	var old_blocks := room.get_node("MapContainer/Obstack/TileMapLayer") as TileMapLayer
	_check(old_blocks.get_used_cells().is_empty() and not old_blocks.collision_enabled, "%s 不得保留旧障碍瓦片" % room_id)
	var sea := room.get_node("MapContainer/PixelScenery/IslandWater") as Sprite2D
	var extent: Rect2 = sea.transform * sea.get_rect()
	_check(extent.encloses(Rect2(-640, -360, 2560, 1440)), "%s 岛外海面没有覆盖镜头边缘" % room_id)
	var cliff := room.get_node("MapContainer/IslandFace") as TileMapLayer
	var south := room.get_node("MapContainer/BridgeWithBoundary/DownBridgeWithBoundary") as TileMapLayer
	for cell in south.get_used_cells():
		var below: Vector2i = cell + Vector2i.DOWN
		var base := room.get_node("MapContainer/Ground/TileMapLayer") as TileMapLayer
		_check(base.get_cell_source_id(below) >= 0 or cliff.get_cell_source_id(below) >= 0, "%s 南桥封口下方缺少断面" % room_id)
	var names: Array[String] = ["Up", "Right", "Down", "Left"]
	for mask_value in range(16):
		context.connection_mask = mask_value
		_check(room.configure_room_context(context), "桥口连接组合配置失败")
		for direction in range(4):
			var connected := (mask_value & (1 << direction)) != 0
			var bridge: TileMapLayer = room.get_node("MapContainer/BridgeContainer/%sBridge" % names[direction])
			var closed: TileMapLayer = room.get_node("MapContainer/BridgeWithBoundary/%sBridgeWithBoundary" % names[direction])
			_check(bridge.visible == connected, "桥口地面与连接状态不符")
			var floorboards := bridge.get_node("Planks") as TileMapLayer
			var cap := closed.get_node("EndCap") as TileMapLayer
			_check(floorboards.is_visible_in_tree() == connected and cap.is_visible_in_tree() != connected,
				"%s 的木桥与封口未随房间连接切换" % room_id)
			_check(floorboards.z_as_relative and floorboards.z_index == 0 and not floorboards.collision_enabled and not cap.collision_enabled,
				"%s 的木桥必须继承地面层且没有额外碰撞" % room_id)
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
	var geometry := AREAS.RoomGeometry.new(room)
	var navigation := _walk_graph(room)
	var static_reach := _flood(navigation, [])
	_check(not static_reach.is_empty(), "%s 没有可供玩家站立的道路" % room_id)
	var landings := _bridge_landings(room, navigation)
	_check_landings(room_id, landings, static_reach, 0)
	if room_id == "ancient_tree":
		_check_mirrored_footprint(room, navigation)
	for seed_value in range(1, 257):
		var placements: Array = GENERATOR.new(seed_value).Generate(profile)
		var old := placements.duplicate(true)
		var arranged := AREAS.arrange(room, placements, seed_value)
		_check(arranged, "%s 随机种子 %d 没有找到完整布局" % [room_id, seed_value])
		if not arranged:
			print("PAINTED_BAD_SEED ", seed_value, " ", placements.map(func(p: Dictionary) -> String: return p.TerrainData.CardId))
			continue
		var reach := static_reach
		if seed_value in [1, 128, 256]:
			# 用三组完整摆放额外遮住资源实体，验证靠近目标时其他卡也不会封死通道。
			var blockers: Array[Rect2] = []
			for data: Dictionary in placements:
				blockers.append(Rect2(data.BoardPosition + _item_foot.position, _item_foot.size))
			reach = _flood(navigation, blockers)
			_check_landings(room_id, landings, reach, seed_value)
		for index in range(placements.size()):
			var placement: Dictionary = placements[index]
			var material_id := String(placement.TerrainData.CardId).trim_prefix(room_id + "_")
			var matched := false
			for area: Polygon2D in room.get_node("MapContainer/PixelScenery/ResourceAreas").get_children():
				if area.get_meta("materials").has(material_id):
					matched = matched or Geometry2D.is_point_in_polygon(placement.BoardPosition, area.polygon)
			_check(matched, "%s 落在对应区域之外" % material_id)
			var site: Vector2 = placement.BoardPosition
			_check(geometry.fits(Rect2(site + AREAS.CARD_FOOT.position, AREAS.CARD_FOOT.size)), "资源落在阻挡或没有地面的地方")
			_check(_can_gather_from(site, navigation, reach),
				"%s 的 %s 无法从道路步行到采集范围，种子 %d" % [room_id, material_id, seed_value])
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


func _shape_bounds(scene: PackedScene, path: NodePath) -> Rect2:
	var instance := scene.instantiate() as Node2D
	var shape := instance.get_node(path) as CollisionShape2D
	# 正式角色和资源都有根节点缩放、碰撞节点偏移和旋转，包住胶囊的矩形给出保守通行空间。
	var bounds := (instance.transform * shape.transform) * shape.shape.get_rect()
	instance.free()
	return bounds


func _check_mirrored_footprint(room: Node2D, navigation: Dictionary) -> void:
	var scenery := room.get_node("MapContainer/PixelScenery") as Node2D
	for cell: Vector2i in navigation.road:
		var site: Vector2 = navigation.points[cell]
		if not AREAS.is_clear(room, site):
			continue
		# 选一块本来能放卡的路面，加入镜像放大的门柱，能区分漏读单件场景和原地图碰撞。
		var prop := Node2D.new()
		scenery.add_child(prop)
		prop.global_position = room.to_global(site + Vector2(40, 0))
		prop.scale = Vector2(-2, 2)
		var solid := StaticBody2D.new()
		solid.name = "Footprint"
		solid.collision_layer = 32
		prop.add_child(solid)
		var shape := CollisionPolygon2D.new()
		shape.polygon = PackedVector2Array([Vector2(17,-3), Vector2(23,-3), Vector2(23,3), Vector2(17,3)])
		solid.add_child(shape)
		_check(not AREAS.is_clear(room, site), "卡脚应避开独立景物镜像缩放后的实体")
		shape.disabled = true
		_check(AREAS.is_clear(room, site), "停用的景物碰撞不应挡住选址")
		prop.free()
		return
	_check(false, "找不到可验证镜像景物占地的道路位置")


func _walk_graph(room: Node2D) -> Dictionary:
	var ground := room.get_node("MapContainer/Ground/TileMapLayer") as TileMapLayer
	var roads := room.get_node("MapContainer/Ground/TileMapLayer2") as TileMapLayer
	var decks := _bridge_cells(room.get_node("MapContainer/BridgeContainer"), ground)
	var rails := _bridge_cells(room.get_node("MapContainer/BridgeBoundary"), ground)
	var geometry := AREAS.RoomGeometry.new(room, decks, rails)
	var points: Dictionary[Vector2i, Vector2] = {}
	var edges: Dictionary = {}
	var road_cells: Array[Vector2i] = []
	var spawn_cells: Array[Vector2i] = []
	var spawn := Vector2(640, 360)
	var spawn_foot := Rect2(spawn + _player_foot.position, _player_foot.size)
	var available := decks.duplicate()
	for cell in ground.get_used_cells():
		available[cell] = true
	for cell: Vector2i in available:
		var site := room.to_local(ground.to_global(ground.map_to_local(cell)))
		if not geometry.fits(Rect2(site + _player_foot.position, _player_foot.size)):
			continue
		points[cell] = site
		edges[cell] = []
		if site.distance_squared_to(spawn) <= 16.0 * 16.0:
			if geometry.fits(spawn_foot.merge(Rect2(site + _player_foot.position, _player_foot.size))):
				spawn_cells.append(cell)
		if roads.get_cell_source_id(cell) >= 0 and roads.get_cell_atlas_coords(cell).y < 16:
			road_cells.append(cell)
	for cell: Vector2i in points:
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var next := cell + step
			if not points.has(next):
				continue
			# 对相邻两点之间的整段平移作检查，小石柱不能从网格点间的缝隙漏过去。
			var swept := Rect2(points[cell] + _player_foot.position, _player_foot.size)
			swept = swept.merge(Rect2(points[next] + _player_foot.position, _player_foot.size))
			if geometry.fits(swept):
				edges[cell].append(next)
				edges[next].append(cell)
	road_cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return points[a].distance_squared_to(spawn) < points[b].distance_squared_to(spawn))
	# 正式出生点能落脚时，从它能直接走到的格子出发。中心原本是水洞的房间采用最近一段主路。
	return {"points": points, "edges": edges, "road": spawn_cells if not spawn_cells.is_empty() else road_cells,
		"layer": ground, "room": room}


func _bridge_cells(container: Node, ground: TileMapLayer) -> Dictionary:
	var cells := {}
	for layer: TileMapLayer in container.get_children():
		if not layer.visible:
			continue
		for cell in layer.get_used_cells():
			cells[ground.local_to_map(ground.to_local(layer.to_global(layer.map_to_local(cell))))] = true
	return cells


func _bridge_landings(room: Node2D, graph: Dictionary) -> Dictionary:
	var landings := {}
	var ground := graph.layer as TileMapLayer
	# 同一格用脚部中心定位，角色原点在脚上方约17像素，直接拿原点会错开一排。
	var feet_to_actor: Dictionary = {}
	for cell: Vector2i in graph.points:
		var feet: Vector2 = graph.points[cell] + _player_foot.get_center()
		var feet_cell := ground.local_to_map(ground.to_local(room.to_global(feet)))
		feet_to_actor[feet_cell] = cell
	for side: String in ["Up", "Right", "Down", "Left"]:
		var bridge := room.get_node("MapContainer/BridgeContainer/%sBridge" % side) as TileMapLayer
		var inward: Vector2i = {"Up": Vector2i.DOWN, "Right": Vector2i.LEFT,
			"Down": Vector2i.UP, "Left": Vector2i.RIGHT}[side]
		var outer_depth := 2147483647
		var shore_depth := 2147483647
		var deck_rows: Dictionary = {}
		var shore_rows: Dictionary = {}
		for cell in bridge.get_used_cells():
			var at := cell.x * inward.x + cell.y * inward.y
			outer_depth = mini(at, outer_depth)
			var tile := ground.local_to_map(ground.to_local(bridge.to_global(bridge.map_to_local(cell))))
			if not feet_to_actor.has(tile):
				continue
			if not deck_rows.has(at):
				deck_rows[at] = []
			deck_rows[at].append(feet_to_actor[tile])
			if ground.get_cell_source_id(tile) >= 0:
				shore_depth = mini(at, shore_depth)
				if not shore_rows.has(at):
					shore_rows[at] = []
				shore_rows[at].append(feet_to_actor[tile])
		# 取桥实际越过岸线处的整个可站横断面，以及距地图边界一格的实际桥面。
		# 桥的内段常继续作为彩色路纹伸进房内，其尖部不代表玩家要经过的桥口。
		landings[side + "靠岸"] = shore_rows.get(shore_depth, [])
		landings[side + "外侧"] = deck_rows.get(outer_depth + 1, [])
	return landings


func _check_landings(room_id: String, landings: Dictionary, reached: Dictionary, seed_value: int) -> void:
	for side: String in landings:
		var arrived := false
		for cell: Vector2i in landings[side]:
			if reached.has(cell):
				arrived = true
				break
		_check(arrived, "%s 的 %s 桥面无法从房间内抵达，种子 %d" % [room_id, side, seed_value])


func _flood(graph: Dictionary, blockers: Array[Rect2]) -> Dictionary:
	var blocked_edges: Dictionary = {}
	var blocked: Dictionary = {}
	var ground := graph.layer as TileMapLayer
	var room := graph.room as Node2D
	for obstacle in blockers:
		# 只检查卡脚周围的格子和步长；房间中其余通路复用已算好的连接。
		var search := obstacle.grow(_player_foot.position.length() + _player_foot.size.length() + 32.0)
		var first := ground.local_to_map(ground.to_local(room.to_global(search.position)))
		var last := ground.local_to_map(ground.to_local(room.to_global(search.end)))
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var cell := Vector2i(x, y)
				if not graph.points.has(cell):
					continue
				var from := Rect2(graph.points[cell] + _player_foot.position, _player_foot.size)
				if from.intersects(obstacle, true):
					blocked[cell] = true
				for next: Vector2i in graph.edges[cell]:
					var to := Rect2(graph.points[next] + _player_foot.position, _player_foot.size)
					if from.merge(to).intersects(obstacle, true):
						blocked_edges[Vector4i(cell.x, cell.y, next.x, next.y)] = true
	var pending: Array[Vector2i] = []
	var reached: Dictionary = {}
	for entry: Vector2i in graph.road:
		if not blocked.has(entry):
			pending.append(entry)
			reached[entry] = true
			break
	while not pending.is_empty():
		var cell: Vector2i = pending.pop_back()
		for next: Vector2i in graph.edges[cell]:
			if reached.has(next) or blocked.has(next):
				continue
			if not blocked_edges.is_empty() and blocked_edges.has(Vector4i(cell.x, cell.y, next.x, next.y)):
				continue
			reached[next] = true
			pending.append(next)
	return reached


func _can_gather_from(site: Vector2, graph: Dictionary, reached: Dictionary) -> bool:
	var layer := graph.layer as TileMapLayer
	var room := graph.room as Node2D
	var center := layer.local_to_map(layer.to_local(room.to_global(site)))
	var step := layer.tile_set.tile_size.x
	# 先试最近的格子，只有被景物围住时才向外交替扩大搜索半径。
	for radius in range(ceili(_interaction_range / step) + 2):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var cell := center + Vector2i(dx, dy)
				if reached.has(cell) and site.distance_squared_to(graph.points[cell]) <= _interaction_range * _interaction_range:
					return true
	return false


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
	_check(_connected_road(road, first).size() == road.size(), "道路不能被原水洞或障碍截断")
	var ground := room.get_node("MapContainer/Ground/TileMapLayer") as TileMapLayer
	var boundary := room.get_node("MapContainer/Boundary/TileMapLayer") as TileMapLayer
	var obstacle := room.get_node("MapContainer/Obstack/TileMapLayer") as TileMapLayer
	for cell: Vector2i in road:
		_check(ground.get_cell_source_id(cell) >= 0, "道路不能填到原地面之外")
		_check(boundary.get_cell_source_id(cell) < 0 and obstacle.get_cell_source_id(cell) < 0, "道路不能画在原实体障碍下")
	# 桥图层盖在室内地面上，按实际绘制顺序计算玩家看到的道路。
	for bridge: TileMapLayer in room.get_node("MapContainer/BridgeContainer").get_children():
		for cell: Vector2i in bridge.get_used_cells():
			if bridge.get_cell_atlas_coords(cell).y < 16:
				road[cell] = true
			else:
				road.erase(cell)
	for rail: TileMapLayer in room.get_node("MapContainer/BridgeBoundary").get_children():
		for cell in rail.get_used_cells():
			road.erase(cell)
	# 从离地图中心最近的一段路出发，只沿画出来的路走；即使草地能走也不能掩盖画面断开。
	var center := Vector2i(40, 22)
	first = road.keys()[0]
	for cell: Vector2i in road:
		if cell.distance_squared_to(center) < first.distance_squared_to(center):
			first = cell
	var reached := _connected_road(road, first)
	var sides := ["Up", "Right", "Down", "Left"]
	var outer: Array[int] = [0, 79, 44, 0]
	for direction in range(4):
		var layer := room.get_node("MapContainer/BridgeContainer/%sBridge" % sides[direction]) as TileMapLayer
		var vertical := direction % 2 == 0
		for lane in range(80 if vertical else 45):
			var cell := Vector2i(lane, outer[direction]) if vertical else Vector2i(outer[direction], lane)
			var on_road := (lane >= 37 and lane <= 39) if vertical else (lane >= 20 and lane <= 23)
			var tile := layer.get_cell_atlas_coords(cell)
			_check((layer.get_cell_source_id(cell) >= 0 and tile.y < 16) == on_road,
				"%s/%s 拼接缝两侧的路面宽度不匹配" % [room.name, sides[direction]])
			if on_road:
				_check(reached.has(cell), "%s/%s 桥端路面没有连到房内" % [room.name, sides[direction]])
				_check((tile.x & (1 << direction)) != 0, "%s/%s 桥端错误地画了封头" % [room.name, sides[direction]])


func _connected_road(road: Dictionary, first: Vector2i) -> Dictionary:
	var pending: Array[Vector2i] = [first]
	var reached: Dictionary = {first: true}
	while not pending.is_empty():
		var cell: Vector2i = pending.pop_back()
		for step: Vector2i in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next := cell + step
			if road.has(next) and not reached.has(next):
				reached[next] = true
				pending.append(next)
	return reached


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(message)
