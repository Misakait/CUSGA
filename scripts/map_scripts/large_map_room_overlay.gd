extends Node2D

## 绘制大地图上的岛屿、航路、地名及采集点，绘制和鼠标命中共用画布局部坐标。

const DETAIL_ZOOM := 2.0
const NAME_ZOOM := 1.25
## 侦察点沿用建筑牌图标，区别于探索后的真实采集图钉。
const WATCHTOWER := preload("res://res/content/icons/watchtower.svg")
## 侦察图案在画布局部的边长，保证缩小查看时仍可辨识。
const LOOKOUT_SIZE := 19.0
const ATLAS := preload("res://res/content/scenery/world_map/rooms.png")
const ATLAS_INDEX := preload("res://res/content/scenery/world_map/rooms.json")
const MAP_FONT := preload("res://res/font/Uranus_Pixel_11Px.ttf")
## 与暂停菜单共用地名底板样式；脚本被编辑器索引时不加载外部主题。
const MAP_THEME := "res://res/theme/pause_menu.tres"
const ITEM_SLOT := preload("res://res/UI/格子/格子1.png")
const INACTIVE_SLOT := preload("res://res/UI/背包格子-未选中-选中的样子.png")
const ATLAS_COLUMNS := 10
const ATLAS_CELL := Vector2(160, 90)
const PICTURE := Vector2(80, 45)
const INK := Color("#281d30")
const BRASS := Color("#b97c4f")
const PAPER := Color("#ffedc4")
const CURRENT_COLOR := Color("#ffcf78")
const BRIDGE_POLICY := preload("res://scripts/map_scripts/UIWorldMapBridgeVisibilityPolicy.gd")

## 小地图只保留房间缩略图、道路和当前位置旗帜，避免文字和资源图标挤占导航空间。
@export var compact_mode := false

## 地图节点实例化时读取一次，供每个地名重复绘制使用；主题改动不写回共享资源。
var _map_theme: Theme = load(MAP_THEME)
var _rooms: Dictionary = {}
var _current_room: Vector2i
var _step := Vector2(96, 72)
var _zoom := 1.5
var _badges: Dictionary = {}
var _resource_icons: Dictionary = {}
var _land_mask: BitMap
var _hover: Dictionary = {}
var _flag_anchor := Vector2(-23, -9)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## 替换已探索房间的只读快照并按房间步长重新安排图标。
## @param rooms 以行列坐标为键的房间详情字典。
## @param current_room 玩家当前房间的行列坐标。
## @param step 两间相邻房间中心的画布横纵间距。
## @return 无返回值。
func set_rooms(rooms: Dictionary, current_room: Vector2i, step: Vector2) -> void:
	_rooms = rooms
	_current_room = current_room
	_step = step
	_flag_anchor = _find_flag_anchor(_rooms.get(current_room, {}))
	_refresh_badges()


## 切换地图倍率，并以屏幕像素控制资源图标和文字的大小。
## @param zoom 大地图画布的实际缩放倍率。
## @return 无返回值。
func set_zoom(zoom: float) -> void:
	if not is_equal_approx(_zoom, zoom):
		_zoom = maxf(zoom, 0.05)
		_refresh_badges()


## 高亮鼠标命中的房间或资源。
## @param hit 为 hit_test 的结果，空字典清除高亮。
## @return 无返回值。
func set_hovered(hit: Dictionary) -> void:
	if hit != _hover:
		_hover = hit
		queue_redraw()


## 在当前显示的卡面和图标中命中鼠标。
## @param canvas_position 大地图画布局部的鼠标位置。
## @return 命中时返回 room 坐标与 resource 数组下标；房间自身的下标为 -1，空白返回空字典。
func hit_test(canvas_position: Vector2) -> Dictionary:
	if _rooms.is_empty() or _step.x <= 0 or _step.y <= 0:
		return {}
	var pos := Vector2i(roundi(canvas_position.y / _step.y), roundi(canvas_position.x / _step.x))
	var local := canvas_position - _room_center(pos)
	if not _rooms.has(pos):
		return {}
	var badges: Array = _badges.get(pos, [])
	for index in badges.size():
		var rect: Rect2 = badges[index]
		if rect.has_point(local):
			return {"room": pos, "resource": index}
	var room: Dictionary = _rooms[pos]
	# 塔标可能正好覆盖岛内的水面镂空，标记本身仍应允许悬停查看情报。
	if room.get("scouted", false) and local.length() <= LOOKOUT_SIZE * 0.6:
		return {"room": pos, "resource": -1}
	if not compact_mode and _zoom >= NAME_ZOOM and _name_rect(str(room.get("name", ""))).has_point(local):
		return {"room": pos, "resource": -1}
	if pos == _current_room and _flag_rect().has_point(local):
		return {"room": pos, "resource": -1}
	var picture := Rect2(-PICTURE * 0.5, PICTURE)
	if not picture.has_point(local):
		return {}
	var source := _atlas_region(room)
	if source.has_area():
		# 镂空海面不触发地名，移动鼠标只查询缓存中的一个像素。
		var pixel := Vector2i(source.position + (local - picture.position) / PICTURE * ATLAS_CELL)
		if not _is_land(pixel):
			return {}
	return {"room": pos, "resource": -1}


func _room_center(pos: Vector2i) -> Vector2:
	return Vector2(pos.y, pos.x) * _step


func _atlas_region(room: Dictionary) -> Rect2:
	var key := str(room.get("atlas_id", room.get("id", "")))
	var index := int(ATLAS_INDEX.data.get(key, -1))
	if index < 0:
		return Rect2()
	var cell := Vector2(index % ATLAS_COLUMNS, floori(float(index) / ATLAS_COLUMNS)) * ATLAS_CELL
	return Rect2(cell, ATLAS_CELL)


func _refresh_badges() -> void:
	_badges.clear()
	if not compact_mode and _zoom >= DETAIL_ZOOM:
		for pos: Vector2i in _rooms:
			# 瞭望只知道岛上的资源种类，不能把未知坐标画成看似精确的图钉。
			if _rooms[pos].get("scouted", false):
				continue
			_badges[pos] = _layout_badges(_rooms[pos].get("resources", []))
	queue_redraw()


func _layout_badges(resources: Array) -> Array[Rect2]:
	var result: Array[Rect2] = []
	if resources.is_empty():
		return result
	var side := clampf(27.0 / _zoom, 8.0, 13.0)
	# 每格只容纳一个图标，优先选择离真实采集点最近的空格。
	# 地点内部资源非常密集时缩小图标，保证每个资源仍有独立的悬停范围。
	var interior := Rect2(-PICTURE * 0.5, PICTURE).grow(-1.0)
	var columns := maxi(1, floori(interior.size.x / (side + 1.0)))
	var rows := maxi(1, floori(interior.size.y / (side + 1.0)))
	while columns * rows < resources.size():
		if interior.size.x / columns > interior.size.y / rows:
			columns += 1
		else:
			rows += 1
	var cell_size := interior.size / Vector2(columns, rows)
	side = minf(side, minf(cell_size.x, cell_size.y) * 0.94)
	var badge_size := Vector2.ONE * side
	var free_slots: Array[Rect2] = []
	for row in rows:
		for col in columns:
			free_slots.append(Rect2(interior.position + Vector2(col, row) * cell_size, cell_size))
	for data: Dictionary in resources:
		# 图钉的尖端指向真实点，图标盘本体留在点位上方。
		var anchor := _resource_anchor(data) - Vector2(0, side * 0.5)
		var best := 0
		var best_distance := INF
		var best_center := Vector2.ZERO
		for index in free_slots.size():
			var slot := free_slots[index]
			var center := anchor.clamp(slot.position + badge_size * 0.5, slot.end - badge_size * 0.5)
			var distance := center.distance_squared_to(anchor)
			if distance < best_distance:
				best = index
				best_distance = distance
				best_center = center
		free_slots.remove_at(best)
		result.append(Rect2(best_center - badge_size * 0.5, badge_size))
	return result


func _resource_anchor(data: Dictionary) -> Vector2:
	var uv: Vector2 = data.get("uv", Vector2(0.5, 0.5))
	return (uv.clamp(Vector2.ZERO, Vector2.ONE) - Vector2(0.5, 0.5)) * PICTURE


func _draw() -> void:
	_draw_connections()
	for pos: Vector2i in _rooms:
		var center := _room_center(pos)
		var room: Dictionary = _rooms[pos]
		draw_set_transform(center)
		_draw_room(pos, room)
		if not compact_mode and _zoom >= NAME_ZOOM:
			_draw_name(center, str(room.get("name", "")), pos == _current_room, _hover.get("room") == pos)
	draw_set_transform(Vector2.ZERO)


func _draw_connections() -> void:
	var picture := Rect2(-PICTURE * 0.5, PICTURE)
	for pos: Vector2i in _rooms:
		var mask := int(_rooms[pos].get("bridge_mask", 0))
		for index in BRIDGE_POLICY.DIRECTION_OFFSETS.size():
			if (mask & (1 << index)) == 0:
				continue
			var neighbor: Vector2i = pos + BRIDGE_POLICY.DIRECTION_OFFSETS[index]
			var delta := _room_center(neighbor) - _room_center(pos)
			var axis := delta.normalized()
			# 桥从岛沿向海面伸出，图层在岛与地名之下，航线不会压在路面或文字上。
			var start := _room_center(pos) + _bridge_edge(picture, axis) - axis * 2.0
			var end := _room_center(neighbor) + _bridge_edge(picture, -axis) + axis * 2.0
			var full := _rooms.has(neighbor)
			if not full:
				end = (start + end) * 0.5
			draw_set_transform(start - axis, axis.angle())
			var length := start.distance_to(end) + (2.0 if full else 1.0)
			draw_rect(Rect2(0, -2.5, length, 5), INK)
			draw_rect(Rect2(0, -1.7, length, 3.4), BRASS)
			draw_rect(Rect2(0, -0.75, length, 1.5), PAPER)
			for x in range(2, floori(length) - 1, 4):
				draw_rect(Rect2(x, -2.4, 0.8, 4.8), Color("#856842"))
			if not full:
				draw_rect(Rect2(length - 2, -3.5, 2, 7), INK)
				draw_rect(Rect2(length - 1.5, -2.5, 1, 5), Color("#e8cf94"))


func _bridge_edge(card: Rect2, axis: Vector2) -> Vector2:
	if axis.x != 0.0:
		return Vector2(card.end.x if axis.x > 0 else card.position.x, 0.0)
	return Vector2(0.0, card.end.y if axis.y > 0 else card.position.y)


func _draw_room(pos: Vector2i, room: Dictionary) -> void:
	var picture := Rect2(-PICTURE * 0.5, PICTURE)
	var source := _atlas_region(room)
	var hovered: bool = _hover.get("room") == pos
	if source.has_area():
		# 斜下方同轮廓的暗墨构成岸线投影，海水可以从不规则岛形之间透出。
		var shade := Rect2(picture.position + Vector2(0.5, 1), picture.size)
		draw_texture_rect_region(ATLAS, shade, source, Color("#26192eb8"))
		# 淡蓝罩色和塔标在真正到达该地点时一并消失。
		var tint := Color("#a4cce2") if room.get("scouted", false) else Color.WHITE
		draw_texture_rect_region(ATLAS, picture, source, tint)
	else:
		# 旧地点仍以手绘地形符号显示，有资料时照常绘制据点和地名。
		var diamond := PackedVector2Array([Vector2(0, -10), Vector2(16, 0), Vector2(0, 10), Vector2(-16, 0)])
		draw_colored_polygon(diamond, room.get("color", BRASS))
	if room.get("scouted", false):
		draw_circle(Vector2.ZERO, LOOKOUT_SIZE * 0.6, INK)
		draw_circle(Vector2.ZERO, LOOKOUT_SIZE * 0.53, PAPER)
		draw_texture_rect(
			WATCHTOWER,
			Rect2(-Vector2.ONE * LOOKOUT_SIZE * 0.5, Vector2.ONE * LOOKOUT_SIZE),
			false
		)
	if pos == _current_room:
		_draw_flag()
	var badges: Array = _badges.get(pos, [])
	var resources: Array = room.get("resources", [])
	for index in badges.size():
		var anchor := _resource_anchor(resources[index])
		var rect: Rect2 = badges[index]
		var tip := Vector2(rect.get_center().x, rect.end.y)
		if tip.distance_to(anchor) > rect.size.x * 0.3:
			draw_line(anchor, tip, INK, 1.35)
			draw_line(anchor, tip, Color("#e5cca0"), 0.55)
			draw_circle(anchor, 0.7, PAPER)
	for index in badges.size():
		_draw_badge(badges[index], resources[index], hovered and _hover.get("resource") == index)


func _flag_rect() -> Rect2:
	# 小地图允许继续缩小，旗帜保持固定屏幕高度，玩家仍能找回当前房间。
	var factor := 1.1 / _zoom if compact_mode else clampf(1.7 / _zoom, 0.65, 1.2)
	return Rect2(_flag_anchor - Vector2(1.4, 12) * factor, Vector2(10, 12) * factor)


func _is_land(pixel: Vector2i) -> bool:
	if _land_mask == null:
		# 轮廓与插旗共用整张图集的单比特掩码，只在首次查看时读取一次纹理。
		_land_mask = BitMap.new()
		_land_mask.create_from_image_alpha(ATLAS.get_image())
	return _land_mask.get_bitv(pixel)


func _find_flag_anchor(room: Dictionary) -> Vector2:
	var source := _atlas_region(room)
	if source.has_area():
		# 每个岛的海岸线不同。从西北侧选择连续的不透明像素，让旗杆在任何倍率下都插在岛上。
		for x in range(32, 81, 4):
			for y in range(12, 61, 2):
				var pixel := Vector2i(source.position) + Vector2i(x, y)
				if _is_land(pixel) and _is_land(pixel + Vector2i(0, 2)):
					return (Vector2(x, y + 2) / ATLAS_CELL - Vector2(0.5, 0.5)) * PICTURE
	return Vector2(-4, -3)


func _draw_flag() -> void:
	var flag := _flag_rect()
	var unit := flag.size.x / 10.0
	var pole := flag.position + Vector2(unit * 1.4, 0)
	draw_line(pole, pole + Vector2(0, flag.size.y), INK, 2.35 * unit)
	draw_line(pole, pole + Vector2(0, flag.size.y - unit), CURRENT_COLOR, unit)
	# 金色三角旗顺着旗杆向外飘，保持足够的留白以免盖住岛上图标。
	var outline := PackedVector2Array([pole, pole + Vector2(9.3, 3.2) * unit, pole + Vector2(0, 6.6) * unit])
	draw_colored_polygon(outline, INK)
	draw_colored_polygon(PackedVector2Array([
		pole + Vector2(0.75, 1.0) * unit, pole + Vector2(7.25, 3.2) * unit,
		pole + Vector2(0.75, 5.3) * unit]), CURRENT_COLOR)
	draw_circle(pole, 1.1 * unit, PAPER)


func _draw_badge(rect: Rect2, resource: Dictionary, highlighted: bool) -> void:
	var unit := rect.size.x
	var head := Rect2(rect.position + Vector2(0, unit * 0.02), Vector2(unit, unit * 0.84))
	var center := head.get_center()
	var available: bool = resource.get("available", true)
	var accent: Color = resource.get("color", BRASS)
	var tip := Vector2(center.x, rect.end.y)
	var ends := PackedVector2Array([center + Vector2(-unit * 0.24, 0), tip, center + Vector2(unit * 0.24, 0)])
	draw_colored_polygon(ends, INK)
	if highlighted:
		draw_rect(head.grow(unit * 0.07), CURRENT_COLOR)
	if available:
		draw_texture_rect(ITEM_SLOT, head, false)
	else:
		draw_texture_rect_region(INACTIVE_SLOT, head, Rect2(0, 0, 32, 32))
	var icon := get_resource_icon(resource.get("icon") as Texture2D)
	if icon != null:
		var max_size := head.size * Vector2(0.74, 0.76)
		var size := icon.get_size() * minf(max_size.x / icon.get_width(), max_size.y / icon.get_height())
		draw_texture_rect(icon, Rect2(center - size * 0.5, size), false, Color.WHITE if available else Color("#abb3bf"))
	else:
		draw_circle(center, unit * 0.17, accent.darkened(0.18))
	if not available:
		# 刻一道横线区分恢复态，为难以辨别灰色的玩家保留形状提示。
		draw_line(tip - Vector2(unit * 0.14, unit * 0.10), tip + Vector2(unit * 0.14, -unit * 0.10), Color("#d2dcd4"), unit * 0.055)


## @param texture 地形卡原有的资源图标，可以为空。
## @return 裁掉透明留白的图标，供图钉和资源列表复用；没有有效纹理时返回空值。
func get_resource_icon(texture: Texture2D) -> Texture2D:
	if texture == null or texture.get_width() <= 0 or texture.get_height() <= 0:
		return null
	if not _resource_icons.has(texture):
		# 有些图标为卡面预留了很宽的透明边；每种纹理只读取一次，悬停和缩放共用结果。
		var pixels := texture.get_image()
		var used := Rect2i() if pixels == null or pixels.is_empty() else pixels.get_used_rect()
		if used.has_area() and used.size != Vector2i(texture.get_size()):
			var cropped := AtlasTexture.new()
			cropped.atlas = texture
			cropped.region = Rect2(used)
			cropped.filter_clip = true
			_resource_icons[texture] = cropped
		else:
			_resource_icons[texture] = texture
	return _resource_icons[texture]


func _name_font_size() -> int:
	return clampi(roundi(10.0 * _zoom), 14, 22)


func _name_rect(title: String) -> Rect2:
	var font_size := _name_font_size()
	var text_width := MAP_FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var size := Vector2(minf(PICTURE.x * _zoom, text_width + 18), font_size + 10) / _zoom
	var center := Vector2(0, PICTURE.y * 0.5 + 4.0)
	return Rect2(center - size * 0.5, size)


func _draw_name(center: Vector2, title: String, current: bool, hovered: bool) -> void:
	var plate := _name_rect(title)
	# 用屏幕像素绘制九宫格，缩放地图时木边和字的笔画仍然等宽。
	draw_set_transform(center + plate.position, 0.0, Vector2.ONE / _zoom)
	var plate_px := Rect2(Vector2.ZERO, plate.size * _zoom)
	var selected := current or hovered
	var style := (
		_map_theme.get_stylebox(&"normal", &"PauseQuiet")
		if selected
		else _map_theme.get_stylebox(&"panel", &"TooltipPanel")
	)
	draw_style_box(style, plate_px)
	var font_size := _name_font_size()
	var baseline := (plate_px.size.y + MAP_FONT.get_ascent(font_size) - MAP_FONT.get_descent(font_size)) * 0.5
	draw_string(MAP_FONT, Vector2(0, roundf(baseline)), title, HORIZONTAL_ALIGNMENT_CENTER, plate_px.size.x, font_size, INK if selected else PAPER)
