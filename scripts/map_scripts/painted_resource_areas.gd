extends RefCounted

## 使用场景作者描出的景物区域生成资源位置，坐标始终限制在匹配区域内。

const CANDIDATES_PER_RESOURCE: int = 240
const LAYOUT_ATTEMPTS: int = 20
const CARD_GAP: float = 7.0
# 卡面保留原有脚下空地，下沿延伸到 Item 场景的胶囊底端 (45 + 15) × 0.4。
const CARD_FOOT := Rect2(-17, -15, 34, 39)


## 一次选址共用一份房间几何；坐标均相对房间，镜像和缩放只换算一次。
class RoomGeometry:
	var _layers: Array[TileMapLayer] = []
	var _to_layers: Array[Transform2D] = []
	var _polygons: Array[PackedVector2Array] = []
	var _bounds: Array[Rect2] = []
	var _open_decks: Dictionary
	var _rails: Dictionary

	# 资源只能生成在房间原地面。检验玩家步行时，可额外提供开启的桥面与桥栏格。
	func _init(room: Node2D, open_decks: Dictionary = {}, rails: Dictionary = {}) -> void:
		_open_decks = open_decks
		_rails = rails
		for path in ["Ground", "Boundary", "Obstack"]:
			var layer: TileMapLayer = room.get_node("MapContainer/%s/TileMapLayer" % path)
			_layers.append(layer)
			_to_layers.append(layer.global_transform.affine_inverse() * room.global_transform)
		var scenery := room.get_node_or_null("MapContainer/PixelScenery")
		if scenery == null:
			return
		var to_room := room.global_transform.affine_inverse()
		for node in scenery.find_children("*", "CollisionPolygon2D", true, false):
			var shape := node as CollisionPolygon2D
			var solid := shape.get_parent() as StaticBody2D
			if shape.disabled or solid == null or (solid.collision_layer & 32) == 0 or shape.polygon.size() < 3:
				continue
			var polygon := (to_room * shape.global_transform) * shape.polygon
			_polygons.append(polygon)
			_bounds.append(polygon_bounds(polygon))

	## 检查房间内的占地矩形。参数 rect 为房间坐标，返回是否有完整可用地面。
	func fits(rect: Rect2) -> bool:
		for i in _layers.size():
			var layer := _layers[i]
			# 矩形经仿射变换后取包围盒，倾斜图层也不会漏掉角落的格子。
			var local_rect := _to_layers[i] * rect
			var first := layer.local_to_map(local_rect.position)
			var last := layer.local_to_map(local_rect.end)
			for y in range(first.y, last.y + 1):
				for x in range(first.x, last.x + 1):
					var cell := Vector2i(x, y)
					var occupied := layer.get_cell_source_id(cell) >= 0
					if i == 0:
						occupied = (occupied or _open_decks.has(cell)) and not _rails.has(cell)
					if (i == 0) != occupied:
						return false
		var corners := PackedVector2Array()
		for i in _bounds.size():
			if not rect.intersects(_bounds[i], true):
				continue
			if corners.is_empty():
				corners = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
					rect.end, Vector2(rect.position.x, rect.end.y)])
			if not Geometry2D.intersect_polygons(corners, _polygons[i]).is_empty():
				return false
		return true

	## 参数 polygon 为非空多边形，返回能容纳所有顶点的矩形。
	static func polygon_bounds(polygon: PackedVector2Array) -> Rect2:
		var bounds := Rect2(polygon[0], Vector2.ZERO)
		for point in polygon:
			bounds = bounds.expand(point)
		return bounds


## 根据资源种类在对应景物区域内选址，并一次性更新摆放结果。
## @param room 包含 MapContainer/PixelScenery/ResourceAreas 多边形节点的房间。
## @param placements 已抽样的资源、数量、格子身份及遭遇数据。
## @param seed_value 非零时使用指定测试种子，零时随机。
## @return 全部找到合法位置返回 true；配置不足时返回 false 且保留输入坐标。
static func arrange(room: Node2D, placements: Array, seed_value: int = 0) -> bool:
	var areas := room.get_node_or_null("MapContainer/PixelScenery/ResourceAreas")
	if areas == null:
		return false
	var room_id := room.scene_file_path.get_file().get_basename()
	var geometry := RoomGeometry.new(room)
	var regions: Dictionary = {}
	for node in areas.get_children():
		var area := node as Polygon2D
		if area == null or area.polygon.size() < 3:
			continue
		var polygon := (room.global_transform.affine_inverse() * area.global_transform) * area.polygon
		var region := {"polygon": polygon, "bounds": RoomGeometry.polygon_bounds(polygon)}
		for material in area.get_meta("materials", []):
			if not regions.has(material):
				regions[material] = []
			regions[material].append(region)
	var eligible: Array[Array] = []
	for placement: Dictionary in placements:
		var material_id := String(placement.TerrainData.CardId).trim_prefix(room_id + "_")
		if not regions.has(material_id):
			return false
		eligible.append(regions[material_id])

	var rng := RandomNumberGenerator.new()
	if seed_value == 0:
		rng.randomize()
	else:
		rng.seed = seed_value
	for attempt in range(LAYOUT_ATTEMPTS):
		var positions: Array[Vector2] = []
		var occupied: Array[Rect2] = []
		for index in range(placements.size()):
			var found := false
			var size := _card_size(placements[index].TerrainData)
			for sample in range(CANDIDATES_PER_RESOURCE):
				var region: Dictionary = eligible[index][rng.randi_range(0, eligible[index].size() - 1)]
				var bounds: Rect2 = region.bounds
				var candidate := Vector2(
					rng.randf_range(bounds.position.x, bounds.end.x),
					rng.randf_range(bounds.position.y, bounds.end.y)
				).round()
				# 区域表示卡片脚下对应的景物，卡面向上延伸时也要避开相邻卡。
				if not Geometry2D.is_point_in_polygon(candidate, region.polygon):
					continue
				var rect := Rect2(candidate - size * 0.5, size).grow(CARD_GAP * 0.5)
				if _overlaps(rect, occupied) or not geometry.fits(Rect2(candidate + CARD_FOOT.position, CARD_FOOT.size)):
					continue
				positions.append(candidate)
				occupied.append(rect)
				found = true
				break
			if not found:
				break
		if positions.size() != placements.size():
			continue
		for index in range(placements.size()):
			placements[index].BoardPosition = positions[index]
		return true
	return false


## 检查候选位置脚下的地面和阻挡，使用各图层真实的坐标变换。
## @param room 房间根节点。
## @param site 房间内资源中心位置。
## @return 脚下有完整地面且避开边界、障碍与景物实体时返回 true。
static func is_clear(room: Node2D, site: Vector2) -> bool:
	return RoomGeometry.new(room).fits(Rect2(site + CARD_FOOT.position, CARD_FOOT.size))


static func _card_size(data: Resource) -> Vector2:
	var factor := clampf(float(data.get("WorldVisualScale")), 0.8, 1.4)
	return Vector2(124, 170) * 0.4 * factor


static func _overlaps(rect: Rect2, occupied: Array[Rect2]) -> bool:
	for other: Rect2 in occupied:
		if rect.intersects(other):
			return true
	return false
