extends RefCounted

## 使用场景作者描出的景物区域生成资源位置，坐标始终限制在匹配区域内。

const CANDIDATES_PER_RESOURCE: int = 240
const LAYOUT_ATTEMPTS: int = 20
const CARD_GAP: float = 7.0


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
	var eligible: Array[Array] = []
	for placement: Dictionary in placements:
		var material_id := String(placement.TerrainData.CardId).trim_prefix(room_id + "_")
		var polygons: Array[PackedVector2Array] = []
		for area: Node in areas.get_children():
			if not area is Polygon2D or not area.get_meta("materials", []).has(material_id):
				continue
			var local_polygon := PackedVector2Array()
			for point: Vector2 in (area as Polygon2D).polygon:
				local_polygon.append(room.to_local((area as Polygon2D).to_global(point)))
			if local_polygon.size() >= 3:
				polygons.append(local_polygon)
		if polygons.is_empty():
			return false
		eligible.append(polygons)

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
				var polygon: PackedVector2Array = eligible[index][rng.randi_range(0, eligible[index].size() - 1)]
				var bounds := Rect2(polygon[0], Vector2.ZERO)
				for point: Vector2 in polygon:
					bounds = bounds.expand(point)
				var candidate := Vector2(
					rng.randf_range(bounds.position.x, bounds.end.x),
					rng.randf_range(bounds.position.y, bounds.end.y)
				).round()
				# 区域表示卡片脚下对应的景物，卡面向上延伸时也要避开相邻卡。
				if not Geometry2D.is_point_in_polygon(candidate, polygon):
					continue
				var rect := Rect2(candidate - size * 0.5, size).grow(CARD_GAP * 0.5)
				if not is_clear(room, candidate) or _overlaps(rect, occupied):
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
## @return 脚下有完整地面且避开边界、障碍与手绘树干时返回 true。
static func is_clear(room: Node2D, site: Vector2) -> bool:
	var ground := room.get_node("MapContainer/Ground/TileMapLayer") as TileMapLayer
	var boundary := room.get_node("MapContainer/Boundary/TileMapLayer") as TileMapLayer
	var obstacle := room.get_node("MapContainer/Obstack/TileMapLayer") as TileMapLayer
	var footprint := PackedVector2Array()
	for offset: Vector2 in [Vector2(-17, -15), Vector2(17, -15), Vector2(17, 22), Vector2(-17, 22)]:
		footprint.append(room.to_global(site + offset))
	for layer: TileMapLayer in [ground, boundary, obstacle]:
		var first := layer.local_to_map(layer.to_local(footprint[0]))
		var last := first
		for point: Vector2 in footprint:
			var cell := layer.local_to_map(layer.to_local(point))
			first = Vector2i(mini(first.x, cell.x), mini(first.y, cell.y))
			last = Vector2i(maxi(last.x, cell.x), maxi(last.y, cell.y))
		# 检查整个脚下矩形，防止只看四角而漏掉中间的一格阻挡。
		for y in range(first.y, last.y + 1):
			for x in range(first.x, last.x + 1):
				var occupied := layer.get_cell_source_id(Vector2i(x, y)) >= 0
				if (layer == ground and not occupied) or (layer != ground and occupied):
					return false
	var solid := room.get_node_or_null("MapContainer/PixelScenery/ArtSolids")
	if solid != null:
		for shape: Node in solid.get_children():
			if shape is CollisionPolygon2D:
				var local_footprint := PackedVector2Array()
				for point: Vector2 in footprint:
					local_footprint.append((shape as CollisionPolygon2D).to_local(point))
				if not Geometry2D.intersect_polygons(local_footprint, (shape as CollisionPolygon2D).polygon).is_empty():
					return false
	return true


static func _card_size(data: Resource) -> Vector2:
	var factor := clampf(float(data.get("WorldVisualScale")), 0.8, 1.4)
	return Vector2(124, 170) * 0.4 * factor


static func _overlaps(rect: Rect2, occupied: Array[Rect2]) -> bool:
	for other: Rect2 in occupied:
		if rect.intersects(other):
			return true
	return false
