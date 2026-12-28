extends CanvasLayer

## 全屏大地图协调器。
##
## 根节点只协调可配置输入动作、暂停所有权、当前房间聚焦和标记意图。拖拽缩放交给
## ViewportControl，标记选项交给 LegendUI，标记事实仍由 MapWorldModel 管理。

const CURRENT_ROOM_CHANGED_SIGNAL: StringName = &"current_room_changed"
const JELLY_MOTION: GDScript = preload("res://core/ui/transitions/ui_transition.gd")
const PAUSE_OWNERS_GROUP: StringName = &"ui_pause_owners"
const PAUSE_HANDOFF_METHOD: StringName = &"take_pause_release_ownership"
const ROOM_DETAILS := preload("res://scripts/map_scripts/large_map_room_details.gd")
const BIOME_STAMPS := preload("res://res/content/scenery/world_map/biome_stamps.png")
const BIOME_VIGNETTES := preload("res://res/content/scenery/world_map/biome_vignettes.png")
const RESOURCE_ROW := preload("res://scenes/map_scenes/map_view/AtlasResourceRow.tscn")
const STAMP_ORDER := ["wood", "earth", "water", "fire", "gold"]
const BIOME_TITLES := ["木境", "土境", "水境", "火境", "金境"]

## 打开与关闭大地图的输入动作，键位由项目设置控制。
@export var open_map_action: StringName = &"open_map"

## 右键删除玩家标记时允许命中的逻辑地图半径。
@export_range(0.01, 2.0, 0.01) var marker_delete_radius: float = 0.35

var _map_model: Node = null
## 打开前的暂停状态；从其它界面接手恢复责任时改为 false。
var _was_paused_before_open: bool = false
var _owns_open_state: bool = false
var _motion: JELLY_MOTION = null
var _rooms: Dictionary = {}
var _hovered: Dictionary = {}
var _sidebar_room: Variant = null
var _framed_first_open := false
var _biome_targets: Dictionary = {}

@onready var viewport_control: Control = $ViewportControl
@onready var map_canvas: Control = $ViewportControl/WorldMapCanvas
@onready var legend_ui: Control = $LegendUI
@onready var _overlay := $ViewportControl/WorldMapCanvas/RoomDetails
@onready var _tooltip: TooltipPanel = $MapTooltip
@onready var _resource_list: VBoxContainer = %ResourceList
@onready var _terrain_store: Node = get_node_or_null("../../RuntimeState/RoomTerrainStore")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(PAUSE_OWNERS_GROUP)
	visible = false
	_motion = JELLY_MOTION.new()
	_motion.name = "MapJellyTransition"
	add_child(_motion)
	# 大地图只淡入，避免外层缩放带动整张地图，影响阅读和拖拽定位。
	var motion_targets: Array[CanvasItem] = [$FrameBackground, viewport_control, legend_ui]
	_motion.setup(motion_targets, 0.0, 0.20, 0.0, JELLY_MOTION.MotionStyle.FADE)
	var resized_callable := Callable(self, "focus_current_room")
	if not viewport_control.is_connected(&"resized", resized_callable):
		viewport_control.connect(&"resized", resized_callable)
	if viewport_control.has_signal(&"canvas_left_clicked"):
		viewport_control.connect(&"canvas_left_clicked", _on_canvas_left_clicked)
	if viewport_control.has_signal(&"canvas_right_clicked"):
		viewport_control.connect(&"canvas_right_clicked", _on_canvas_right_clicked)
	viewport_control.connect(&"canvas_hovered", _on_canvas_hovered)
	viewport_control.connect(&"hover_ended", _clear_hover)
	viewport_control.connect(&"zoom_changed", _overlay.set_zoom)
	viewport_control.connect(&"zoom_changed", _update_zoom_controls)
	%ZoomOut.pressed.connect(_step_zoom.bind(-1))
	%ZoomIn.pressed.connect(_step_zoom.bind(1))
	%Recenter.pressed.connect(focus_current_room)
	%CloseMap.pressed.connect(hide_map)
	for index in STAMP_ORDER.size():
		var bookmark := Button.new()
		bookmark.name = STAMP_ORDER[index]
		bookmark.text = BIOME_TITLES[index]
		bookmark.icon = _biome_stamp(index)
		bookmark.expand_icon = true
		bookmark.toggle_mode = true
		bookmark.theme_type_variation = &"JourneyTab"
		bookmark.custom_minimum_size = Vector2(104, 40)
		bookmark.add_theme_font_size_override(&"font_size", 18)
		bookmark.add_theme_constant_override(&"icon_max_width", 20)
		bookmark.add_theme_constant_override(&"h_separation", 4)
		bookmark.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		bookmark.pressed.connect(_focus_biome.bind(STAMP_ORDER[index]))
		%BiomeIndex.add_child(bookmark)
	_update_zoom_controls(viewport_control.get_zoom())
	# 此提示只服务大地图，世界卡牌继续使用自己的提示面板。
	_tooltip.remove_from_group(&"tooltip_panel")


func _step_zoom(direction: int) -> void:
	viewport_control.set_zoom(viewport_control.get_zoom() + direction * viewport_control.zoom_step, viewport_control.size * 0.5)


func _biome_stamp(index: int) -> AtlasTexture:
	var stamp := AtlasTexture.new()
	stamp.atlas = BIOME_STAMPS
	stamp.region = Rect2(index * 64, 0, 64, 64)
	stamp.filter_clip = true
	return stamp


func _refresh_biome_index(current: Vector2i) -> void:
	_biome_targets.clear()
	# 索引优先带到离玩家最近的已探索地点，同距离按行列稳定选择。
	for pos: Vector2i in _rooms:
		# 侦察允许查看前方地点，首次实地进入该生态后才激活对应书签。
		if _rooms[pos].get("scouted", false):
			continue
		var biome: String = _rooms[pos].biome_id
		var previous: Vector2i = _biome_targets.get(biome, pos)
		var distance := current.distance_squared_to(pos)
		var best := current.distance_squared_to(previous)
		if distance < best or (distance == best and pos <= previous):
			_biome_targets[biome] = pos
	for button: Button in %BiomeIndex.get_children():
		button.disabled = not _biome_targets.has(String(button.name))
		button.set_pressed_no_signal(false)


func _focus_biome(biome: String) -> void:
	if not _biome_targets.has(biome):
		return
	var target: Vector2i = _biome_targets[biome]
	_clear_hover()
	viewport_control.focus_canvas_position(map_canvas.get_room_canvas_position(target))
	_show_room_summary(target)
	# 反复按当前书签时仍停在这一页。
	%BiomeIndex.get_node(biome).set_pressed_no_signal(true)


func _update_zoom_controls(zoom: float) -> void:
	%ScaleReadout.text = "%d%%" % roundi(zoom * 100.0)
	%ZoomOut.disabled = zoom <= viewport_control.minimum_zoom
	%ZoomIn.disabled = zoom >= viewport_control.maximum_zoom


func _exit_tree() -> void:
	if is_instance_valid(_motion):
		_motion.reset()
	_restore_pause_if_owned()
	_disconnect_model()


func _unhandled_input(event: InputEvent) -> void:
	var key_event := event as InputEventKey
	if key_event != null and key_event.echo:
		return
	if not event.is_action_pressed(open_map_action):
		return
	var map_owner := get_parent() as CanvasItem
	if map_owner != null and not map_owner.visible:
		return
	toggle_map()
	get_viewport().set_input_as_handled()


## 绑定地图 Model，并把同一 Model 传给内部 WorldMapCanvas。
##
## @param model 地图世界 Model。
## @return 画布与信号都绑定成功时返回 true。
func bind_model(model: Node) -> bool:
	if model == _map_model:
		if visible:
			_refresh_details()
		focus_current_room()
		return model != null
	_disconnect_model()
	if (
		model == null
		or not model.has_signal(CURRENT_ROOM_CHANGED_SIGNAL)
		or not model.has_method(&"add_player_marker")
		or not model.has_method(&"remove_nearest_player_marker")
	):
		push_error("UILargeMap 收到的 Model 缺少大地图交互协议。")
		return false
	if not map_canvas.has_method(&"bind_model") or not bool(map_canvas.call(&"bind_model", model)):
		push_error("UILargeMap 无法绑定内部 WorldMapCanvas。")
		return false
	_map_model = model
	var callable := Callable(self, "_on_current_room_changed")
	if not _map_model.is_connected(CURRENT_ROOM_CHANGED_SIGNAL, callable):
		_map_model.connect(CURRENT_ROOM_CHANGED_SIGNAL, callable)
	if visible:
		_refresh_details()
	return true


## 显示大地图、取得暂停所有权并淡入，同时聚焦当前房间。
##
## @return 无返回值。
func show_map() -> void:
	if _motion.is_open_requested():
		return
	var tree := get_tree()
	# 收起尚未完成时重新打开，继续沿用这一轮暂停记录，不能把自己的暂停记成外部暂停。
	if not _owns_open_state:
		_was_paused_before_open = tree.paused
		_owns_open_state = true
	tree.paused = true
	visible = true
	_refresh_details()
	if not _framed_first_open and not _rooms.is_empty():
		_framed_first_open = true
		# 出生岛独占整张图纸时，以能看清采集点的倍率开场。后续保留玩家自行调整的比例。
		if _rooms.size() == 1:
			viewport_control.set_zoom(3.0, viewport_control.size * 0.5)
	call_deferred("focus_current_room")
	_motion.play_open(_refresh_hover_after_open)


## 塔下按 F 时聚焦前方整片区域，按 T 打开地图仍然以玩家为中心。
## @param forward_rooms 塔揭示的主路列数。无返回值。
func show_lookout(forward_rooms: int) -> void:
	show_map()
	# 等待普通开图的聚焦和界面尺寸计算完成，再让塔覆盖默认视角。
	call_deferred(&"_focus_lookout", forward_rooms)


func _focus_lookout(forward_rooms: int) -> void:
	if not visible or not is_instance_valid(_map_model):
		return
	# 对应列内的支路也要完整入画，避免近处只看到两座岛。
	var current: Vector2i = _map_model.current_position
	# 从玩家所在地向前包围所有有情报的房间，实际有人抵达的房间也保留。
	var bounds := Rect2(map_canvas.get_room_canvas_position(current), Vector2.ZERO)
	# 优先展示前方最近一座还未去过的岛，当前列外的塔不能抢占焦点。
	var first := current
	for pos: Vector2i in _rooms:
		if pos.y <= current.y or pos.y - current.y > forward_rooms:
			continue
		bounds = bounds.expand(map_canvas.get_room_canvas_position(pos))
		if not _rooms[pos].get("scouted", false):
			continue
		if (
			first == current or pos.y < first.y
			or (pos.y == first.y and pos.x == _map_model.start_position.x)
		):
			first = pos
	if first == current:
		return
	# 四周分别留半个房间，玩家已缩小时不强制放大。
	var extent: Vector2 = bounds.size + map_canvas.get_room_step()
	# 视口和格距同为画布局部单位，宽高取较小比例。
	var fit: float = minf(viewport_control.size.x / extent.x, viewport_control.size.y / extent.y)
	viewport_control.set_zoom(minf(viewport_control.get_zoom(), fit), viewport_control.size * 0.5)
	viewport_control.focus_canvas_position(bounds.get_center())
	_show_room_summary(first)


## 开始收起大地图；动画完成后才隐藏并归还本次打开造成的暂停。
##
## @return 无返回值。
func hide_map() -> void:
	if not _owns_open_state or not _motion.is_open_requested():
		return
	_clear_hover()
	_motion.play_close(_finish_map_close)


func _finish_map_close() -> void:
	visible = false
	_restore_pause_if_owned()


## 切换大地图显示状态。
##
## @return 无返回值。
func toggle_map() -> void:
	# 退场期间仍可见，因此快捷键要依据目标状态，才能反向接续当前动画。
	if _motion.is_open_requested():
		hide_map()
	else:
		show_map()


## 把当前房间移动到大地图可视区域中心。
##
## @return 无返回值。
func focus_current_room() -> void:
	if _map_model == null or not map_canvas.has_method(&"get_room_canvas_position"):
		return
	var current_value: Variant = _map_model.get(&"current_position")
	if not current_value is Vector2i:
		return
	var room_position: Vector2 = map_canvas.call(&"get_room_canvas_position", current_value)
	if viewport_control.has_method(&"focus_canvas_position"):
		if visible and _rooms.has(current_value):
			_show_room_summary(current_value)
		viewport_control.call(&"focus_canvas_position", room_position)


func _on_canvas_left_clicked(canvas_position: Vector2) -> void:
	if not _motion.is_open_requested() or _motion.is_animating():
		return
	if _map_model == null or not map_canvas.has_method(&"canvas_position_to_logical"):
		return
	var selected_config: Resource = null
	if legend_ui.has_method(&"get_selected_config"):
		selected_config = legend_ui.call(&"get_selected_config") as Resource
	if selected_config == null:
		return
	var logical_position: Vector2 = map_canvas.call(&"canvas_position_to_logical", canvas_position)
	_map_model.call(&"add_player_marker", selected_config, logical_position)


func _on_canvas_right_clicked(canvas_position: Vector2) -> void:
	if not _motion.is_open_requested() or _motion.is_animating():
		return
	if _map_model == null or not map_canvas.has_method(&"canvas_position_to_logical"):
		return
	var logical_position: Vector2 = map_canvas.call(&"canvas_position_to_logical", canvas_position)
	_map_model.call(&"remove_nearest_player_marker", logical_position, marker_delete_radius)


func _on_current_room_changed(_position: Vector2i) -> void:
	if visible:
		_refresh_details()
		focus_current_room()


func _refresh_details() -> void:
	_clear_hover()
	_rooms = {}
	if not is_instance_valid(_map_model):
		return
	# 世界在打开地图时暂停，一次读取实际地形仓库即可覆盖缩放、拖拽和查看远处房间。
	for pos: Vector2i in _map_model.call(&"get_discovered_positions"):
		var detail := ROOM_DETAILS.describe(_map_model, _terrain_store, pos)
		if not detail.is_empty():
			detail.bridge_mask = map_canvas.call(&"get_room_bridge_mask", pos)
			_rooms[pos] = detail
	# 屏幕统计只计脚步到达的房间。瞭望信息单独汇入大地图绘制层，不改变小地图和探索门禁。
	var visited_count := _rooms.size()
	if _map_model.has_method(&"get_scouted_rooms"):
		# 一次打开只读取一份快照，鼠标悬停不加载地图场景或改动原仓库。
		var forecasts: Dictionary = _map_model.get_scouted_rooms()
		for pos: Vector2i in forecasts:
			# 舆图共用地点名、生态色和轮廓，侦察房间只预报保证种类。
			var detail := ROOM_DETAILS.describe(_map_model, null, pos, forecasts[pos])
			if not detail.is_empty():
				detail.bridge_mask = _map_model.get_connection_mask(pos)
				_rooms[pos] = detail
	var current: Vector2i = _map_model.get(&"current_position")
	_refresh_biome_index(current)
	%ExplorationCount.text = "已探索　%d 处" % visited_count
	_overlay.set_rooms(_rooms, current, map_canvas.call(&"get_room_step"))
	_overlay.set_zoom(viewport_control.call(&"get_zoom"))
	_sidebar_room = null
	_show_room_summary(current)


func _refresh_hover_after_open() -> void:
	if get_viewport().gui_get_hovered_control() == viewport_control:
		_on_canvas_hovered(viewport_control.call(&"viewport_to_canvas", viewport_control.get_local_mouse_position()))


func _on_canvas_hovered(canvas_position: Vector2) -> void:
	if not _motion.is_open_requested() or _motion.is_animating():
		return
	var hit: Dictionary = _overlay.hit_test(canvas_position)
	var pointer: Vector2 = map_canvas.get_global_transform_with_canvas() * canvas_position
	if hit == _hovered:
		if not hit.is_empty():
			_tooltip.set_fixed_anchor(pointer)
		return
	if hit.is_empty():
		_clear_hover()
		return
	_hovered = hit
	_overlay.set_hovered(hit)
	var position: Vector2i = hit.room
	var room: Dictionary = _rooms[position]
	_show_room_summary(position)
	if hit.resource >= 0:
		var point: Dictionary = room.resources[hit.resource]
		_tooltip.show_tooltip(point.name, "%s\n%s" % [point.status, room.name])
	elif room.get("scouted", false):
		_tooltip.show_tooltip(room.name, "瞭望 · %d 种物资" % room.resources.size())
	else:
		_tooltip.show_tooltip(room.name, "%s · %d 处采集点" % [room.biome, room.resources.size()])
	_tooltip.set_fixed_anchor(pointer)


func _clear_hover() -> void:
	if _hovered.is_empty():
		return
	_hovered = {}
	_overlay.set_hovered({})
	_tooltip.hide_tooltip()


func _show_room_summary(position: Vector2i) -> void:
	if _sidebar_room == position:
		return
	_sidebar_room = position
	var room: Dictionary = _rooms.get(position, {})
	for child in _resource_list.get_children():
		_resource_list.remove_child(child)
		child.queue_free()
	%ResourceScroll.scroll_vertical = 0
	%BiomeStamp.hide()
	%Vignette.hide()
	%Available.text = ""
	if room.is_empty():
		%PlaceName.text = ""
		%Region.text = ""
		%ResourceCount.text = ""
		return
	%PlaceName.text = room.name
	# 预报只显示种类，实地进入后自动改用真实点数和刷新状态。
	var scouted := bool(room.get("scouted", false))
	%Region.text = "%s　·　%s" % [room.biome, "瞭望" if scouted else (
		"当前位置" if position == _map_model.get(&"current_position") else "已探索")]
	var stamp_index := STAMP_ORDER.find(room.biome_id)
	for button: Button in %BiomeIndex.get_children():
		button.set_pressed_no_signal(String(button.name) == room.biome_id)
	if stamp_index >= 0:
		%BiomeStamp.texture = %BiomeIndex.get_child(stamp_index).icon
		%BiomeStamp.show()
		var landscape := AtlasTexture.new()
		landscape.atlas = BIOME_VIGNETTES
		landscape.region = Rect2(0, stamp_index * 76, 272, 76)
		landscape.filter_clip = true
		%Vignette.texture = landscape
		%Vignette.show()
	%ResourceCount.text = ("物资 · %d 种" if scouted else "采集点 · %d 处") % room.resources.size()
	var available := 0
	var groups := {}
	for point: Dictionary in room.resources:
		if point.available:
			available += 1
		if not groups.has(point.name):
			groups[point.name] = {"icon": point.icon, "count": 0}
		groups[point.name].count += 1
	if groups.is_empty():
		%Available.text = "暂无情报" if scouted else "暂无采集点"
		return
	%Available.text = "尚未到达" if scouted else "%d 处可用" % available
	# 同名资源只占一行，保留数量列的对齐；图上仍可逐一查询每个落点。
	for point_name: String in groups:
		var entry: Dictionary = groups[point_name]
		var row := RESOURCE_ROW.instantiate()
		row.get_node("Slot/Icon").texture = _overlay.get_resource_icon(entry.icon)
		row.get_node("ResourceName").text = point_name
		row.get_node("Count").text = "必有" if scouted else "× %d" % entry.count
		_resource_list.add_child(row)


## 接过最后一个界面关闭时恢复游戏的责任，保留其它暂停界面的展开状态。
## 参数无；仅本地图仍占有暂停时返回 true，否则返回 false。
func take_pause_release_ownership() -> bool:
	if not _owns_open_state:
		return false
	_was_paused_before_open = false
	return true


func _restore_pause_if_owned() -> void:
	if not _owns_open_state:
		return
	_owns_open_state = false
	var tree := get_tree()
	if tree != null and not _was_paused_before_open:
		var settlement: Node = get_node_or_null("/root/SettlementManager")
		if settlement != null and bool(settlement.call("is_run_ending")):
			return
		# 先退出占有状态，再把恢复责任交给仍开着或仍在退场的暂停界面。
		# 否则两个界面的关闭动画交叠时，会提前恢复游戏或永久留下暂停。
		for value: Variant in tree.get_nodes_in_group(PAUSE_OWNERS_GROUP):
			if not is_instance_valid(value) or value == self:
				continue
			var pause_owner: Node = value as Node
			if pause_owner.has_method(PAUSE_HANDOFF_METHOD) and bool(pause_owner.call(PAUSE_HANDOFF_METHOD)):
				return
		tree.paused = false


func _disconnect_model() -> void:
	if _map_model == null or not is_instance_valid(_map_model):
		_map_model = null
		return
	var callable := Callable(self, "_on_current_room_changed")
	if (
		_map_model.has_signal(CURRENT_ROOM_CHANGED_SIGNAL)
		and _map_model.is_connected(CURRENT_ROOM_CHANGED_SIGNAL, callable)
	):
		_map_model.disconnect(CURRENT_ROOM_CHANGED_SIGNAL, callable)
	_map_model = null
