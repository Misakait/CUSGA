extends Node2D

## 地图世界 View。
##
## View 只把 MapWorldModel 提供的资源配置转换为场景树中的显示节点。
## Model 长期缓存 MapSceneResource/PackedScene，View 只保留当前房间周围
## 3×3 范围内的 Node2D，避免窗口外的完整瓦片地图长期占用场景树。
##
## 昼夜表现不在这里处理：本 View 曾按 IsNight 直接改写房间背景的 self_modulate，
## 那种做法只会压暗背景、且与战斗场景各写一份；现已统一交给
## core/ui/filters/day_night_filter.gd 这一层屏幕滤镜，View 不再触碰任何颜色。

const DEFAULT_ROOM_SIZE := Vector2(1280.0, 720.0)

signal on_entered_room(position: Vector2i, scene: Node2D)
## 新房间完成实例化后发出，供内容层补齐该房间的运行节点。
signal room_activated(position: Vector2i, scene: Node2D)
## 房间离开窗口、节点释放前发出，供内容层清理索引与输入。
signal room_deactivating(position: Vector2i, scene: Node2D)

@onready var map_position: Node = get_node_or_null("../MapPositionCreate")
@onready var map_types: Node = get_node_or_null("../MapTypes")
@onready var map_world_model: Node = get_node_or_null("../MapWorldModel")

## 玩家当前所在房间，供棋盘和背景解析器读取。
var current_scene: Node2D = null
## 玩家当前所在地图坐标。
var current_position: Vector2i = Vector2i.ZERO
## 地图坐标到场景路径的兼容查询表。
var map_road_in_map: Dictionary = {}
## 已挂载的房间；越界后按帧移除离开新窗口的实例。
var active_instances: Dictionary = {}
## 旧调用方仍使用 map_scene，指向同一份活跃实例字典。
var map_scene: Dictionary = active_instances
var _window: Array[Vector2i] = []
var _pending_rooms: Array[Vector2i] = []
var _staged_room: Node2D
var _staged_position: Vector2i

func _ready() -> void:
	if map_position == null or map_types == null or map_world_model == null:
		push_error("UIMapWorldView 缺少 MapPositionCreate、MapTypes 或 MapWorldModel，无法显示无缝地图。")
		return

	map_world_model.connect(&"current_room_changed", Callable(self, "_on_model_current_room_changed"))
	create_map_road()
	map_world_model.call(&"set_room_size", DEFAULT_ROOM_SIZE)

	var start_position: Vector2i = map_world_model.get(&"current_position")
	_activate_window(start_position)
	_set_current_scene(start_position, false)

func _exit_tree() -> void:
	# 已实例化但还未入树的房间没有父节点代为释放。
	if _staged_room != null:
		_staged_room.free()
		_staged_room = null
	if map_world_model != null and map_world_model.has_signal(&"current_room_changed"):
		var callable := Callable(self, "_on_model_current_room_changed")
		if map_world_model.is_connected(&"current_room_changed", callable):
			map_world_model.disconnect(&"current_room_changed", callable)

## 根据地图生成结果建立坐标到场景路径的查询表。
##
## @return 无返回值。
func create_map_road() -> void:
	map_road_in_map.clear()
	var map_grid: Array = map_position.get(&"map")
	for row in range(map_grid.size()):
		for column in range(map_grid[row].size()):
			var room_position := Vector2i(row, column)
			var scene_name := String(map_grid[row][column])
			if scene_name == "void":
				continue
			map_road_in_map[room_position] = String(map_types.call(&"from_name_get_road", scene_name))
	map_world_model.set(&"map_road_in_map", map_road_in_map)

## 预热所有有效坐标的资源，不实例化全部房间节点。
##
## @return 无返回值。
func load_all_rooms() -> void:
	for position_value in map_road_in_map.keys():
		map_world_model.call(&"get_scene_resource", position_value as Vector2i)

## 兼容旧调用方：预加载中心周围的 3×3 显示窗口。
##
## @param room_position 当前房间坐标。
## @return 无返回值。
func _preload_adjacent_rooms(room_position: Vector2i) -> void:
	_activate_window(room_position)

## 确保指定坐标有一个活跃房间实例，并返回该实例。
##
## @param room_position 地图坐标。
## @return 已缓存或新创建的房间节点；无效坐标或资源加载失败时返回 null。
func ensure_scene_at(room_position: Vector2i) -> Node2D:
	if is_room_active(room_position):
		return active_instances[room_position] as Node2D
	_pending_rooms.erase(room_position)
	var room: Node2D
	if _staged_room != null and _staged_position == room_position:
		room = _staged_room
		_staged_room = null
	else:
		room = _instantiate_room(room_position)
	if room != null:
		_mount_room(room_position, room)
	return room


## 查询房间场景、桥口和交互内容是否已挂载。
## @param room_position 要查询的地图坐标。
## @return 可以实际进入该房间时返回 true。
func is_room_active(room_position: Vector2i) -> bool:
	return is_instance_valid(active_instances.get(room_position))


## 优先准备即将进入的房间，允许玩家在后台读取期间改变方向。
## @param room_position 当前九宫格内的目标坐标。
## @return 已激活或在准备队列中时返回 true，失效或失败时返回 false。
func prioritize_room(room_position: Vector2i) -> bool:
	if is_room_active(room_position) or (_staged_room != null and _staged_position == room_position):
		return true
	var index := _pending_rooms.find(room_position)
	if index > 0:
		_pending_rooms.remove_at(index)
		_pending_rooms.push_front(room_position)
	return index >= 0


func _instantiate_room(room_position: Vector2i) -> Node2D:
	var context := map_world_model.call(&"get_room_context", room_position) as RoomContext
	if context == null or context.scene_resource == null:
		push_warning("UIMapWorldView 收到没有资源配置的房间坐标：%s。" % str(room_position))
		return null
	var resource: MapSceneResource = context.scene_resource
	var packed_scene := resource.packed_scene
	if packed_scene == null:
		push_error("UIMapWorldView 的房间资源缺少 PackedScene：%s" % str(room_position))
		return null

	var instance := packed_scene.instantiate()
	var room_scene := instance as Node2D
	if room_scene == null:
		push_error("UIMapWorldView 加载的房间根节点不是 Node2D：%s" % resource.get("scene_path"))
		if instance != null:
			instance.free()
		return null

	room_scene.position = map_world_model.call(&"world_origin_for", room_position)
	if not room_scene.has_method(&"configure_room_context"):
		push_error("房间根节点缺少 configure_room_context(context)：%s" % resource.scene_path)
		room_scene.free()
		return null
	# 子模块先收到统一连接数据，旧初始化与观察者才会看到一致的桥口状态。
	# 配置失败的实例不能进入场景树，避免残缺桥口产生一帧可穿透空隙。
	if not bool(room_scene.call(&"configure_room_context", context)):
		push_error("房间模块配置失败：%s" % resource.scene_path)
		room_scene.free()
		return null
	return room_scene


func _mount_room(room_position: Vector2i, room_scene: Node2D) -> void:
	active_instances[room_position] = room_scene
	add_child(room_scene)
	if room_scene.has_method(&"initialize_scene"):
		room_scene.call(&"initialize_scene")
	room_activated.emit(room_position, room_scene)

## 兼容旧门和按钮的进入房间入口；真正的状态修改交给 Controller/Model。
##
## @param room_position 目标地图坐标。
## @return 目标是有效房间并完成请求时返回 true。
func load_scene_at(room_position: Vector2i) -> bool:
	var controller := get_node_or_null("../UIMapWorldController")
	if controller == null:
		controller = get_node_or_null("../MapWorldController")
	if controller != null and controller.has_method(&"request_room_transition"):
		return bool(controller.call(&"request_room_transition", room_position))
	return bool(map_world_model.call(&"try_enter_room", room_position))

## 返回目前实际挂载的房间坐标，窗口切换期间会随装卸逐帧变化。
##
## @return 活跃房间坐标数组。
func get_active_positions() -> Array[Vector2i]:
	var positions: Array[Vector2i] = []
	for position_value in active_instances.keys():
		positions.append(position_value as Vector2i)
	return positions

func _on_model_current_room_changed(room_position: Vector2i) -> void:
	_activate_window(room_position)
	_set_current_scene(room_position, true)

func _activate_window(center: Vector2i) -> void:
	# 出生、读档和显式传送需要立即可用的中心。步行只会提交已经激活的房间。
	ensure_scene_at(center)
	_window = map_world_model.call(&"get_window_positions", center)
	_pending_rooms.clear()
	for room_position in _window:
		if is_room_active(room_position) or (_staged_room != null and _staged_position == room_position):
			continue
		if map_world_model.call(&"are_rooms_connected", center, room_position):
			_pending_rooms.push_front(room_position)
		else:
			_pending_rooms.append(room_position)
		map_world_model.call(&"request_room_scene", room_position)
	set_process(true)


func _process(_delta: float) -> void:
	# 实例化、接入场景树（会建立瓦片碰撞与资源卡）和释放各占不同帧。
	if _staged_room != null:
		var room := _staged_room
		_staged_room = null
		if _window.has(_staged_position):
			_mount_room(_staged_position, room)
		else:
			room.free()
		return
	for position_value in active_instances.keys():
		var position_outside := position_value as Vector2i
		if not _window.has(position_outside):
			var room := active_instances[position_outside] as Node2D
			active_instances.erase(position_outside)
			room_deactivating.emit(position_outside, room)
			room.queue_free()
			return
	for room_position in _pending_rooms:
		var status: int = map_world_model.call(&"get_room_load_status", room_position)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		_pending_rooms.erase(room_position)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_staged_position = room_position
			_staged_room = _instantiate_room(room_position)
		else:
			push_error("地图邻房加载失败：%s，路径 %s" % [room_position, map_road_in_map.get(room_position, "")])
		return
	if _pending_rooms.is_empty():
		set_process(false)

func _set_current_scene(room_position: Vector2i, emit_room_signal: bool) -> void:
	var room_scene := active_instances.get(room_position, null) as Node2D
	if room_scene == null or not is_instance_valid(room_scene):
		return
	current_scene = room_scene
	current_position = room_position
	if emit_room_signal:
		emit_signal(&"on_entered_room", room_position, room_scene)
