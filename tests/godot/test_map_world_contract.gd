@tool
extends McpTestSuite

## 无缝地图的数据、状态信号、资源缓存和视图窗口契约。
const MODEL: GDScript = preload("res://core/map/map_world_model.gd")
const VIEW: GDScript = preload("res://scripts/map_scripts/UIMapWorldView.gd")
const CONTROLLER: GDScript = preload("res://scripts/map_scripts/UIMapWorldController.gd")
const ROOM: String = "res://scenes/map_scenes/map_env/wood/main/ancient_tree.tscn"
const OUTER_ROOM: String = "res://scenes/map_scenes/map_env/wood/main/spirit_bamboo_path.tscn"
const OFFSETS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1)]
const MARKER_CONFIG: GDScript = preload("res://resources/map/map_marker_config.gd")

## 为隔离测试中的真实地图模型提供固定的五行五列布局。
class TestMapLayout extends Node:
	var map: Array
	var scene_to_scene: Dictionary
	var start_position: Vector2i


## 东侧最外一列使用第二种真实场景，以覆盖折返时后台仍在读取的情形。
class TestMapTypes extends Node:
	## @param scene_name 测试网格中的房间名称。
	## @return 测试房间的场景路径。
	func from_name_get_road(scene_name: String) -> String:
		return OUTER_ROOM if scene_name == "spirit_bamboo_path" else ROOM


## 返回编辑器测试入口名称。
## @return 无缝地图契约套件名称。
func suite_name() -> String:
	return "map_world_contract"


func _model() -> Node:
	var model: Node = track(MODEL.new()) as Node
	var grid: Array = []
	var roads: Dictionary = {}
	var connections: Dictionary = {}
	for row in range(5):
		grid.append(["room", "room", "room", "room", "room"])
		for column in range(5):
			var position := Vector2i(row, column)
			roads[position] = ROOM
			connections[position] = [int(row > 0), int(column < 4), int(row < 4), int(column > 0)]
	model.set("map", grid)
	model.set("map_road_in_map", roads)
	model.set("scene_to_scene", connections)
	model.set("current_position", Vector2i(2, 2))
	model.set("start_position", Vector2i(2, 2))
	return model


func _runtime_view() -> Node2D:
	# 独立世界避免测试瓦片参与主场景的碰撞；开局选择界面暂停时也能推进测试。
	var viewport := track(SubViewport.new()) as SubViewport
	viewport.world_2d = World2D.new()
	viewport.process_mode = Node.PROCESS_MODE_ALWAYS
	var model := _model()
	var generator := TestMapLayout.new()
	generator.name = "MapPositionCreate"
	generator.map = model.get("map")
	for row: Array in generator.map:
		row[4] = "spirit_bamboo_path"
	generator.scene_to_scene = model.get("scene_to_scene")
	generator.start_position = model.get("start_position")
	viewport.add_child(generator)
	var types := TestMapTypes.new()
	types.name = "MapTypes"
	viewport.add_child(types)
	model.name = "MapWorldModel"
	viewport.add_child(model)
	var view := VIEW.new() as Node2D
	view.name = "MapInstantiator"
	viewport.add_child(view)
	(Engine.get_main_loop() as SceneTree).root.add_child(viewport)
	return view


func _wait_for_window(view: Node2D, center: Vector2i) -> bool:
	var model: Node = view.get("map_world_model")
	var expected: Array = model.call("get_window_positions", center)
	expected.sort()
	var tree := Engine.get_main_loop() as SceneTree
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		var active: Array = view.call("get_active_positions")
		active.sort()
		if active == expected:
			return true
		await tree.process_frame
	return false


## 四个方向掩码、双向连接和坐标轴必须沿用地图生成器约定。
## @return 无返回值。
func test_direction_masks_and_negative_world_coordinates() -> void:
	var model: Node = _model()
	for direction in range(4):
		var context: RoomContext = model.call("get_room_context", Vector2i(2, 2))
		assert_true(context.has_connection(direction))
		var neighbor: Vector2i = Vector2i(2, 2) + OFFSETS[direction]
		assert_true(bool(model.call("are_rooms_connected", Vector2i(2, 2), neighbor)))
		assert_eq(
			model.call("world_origin_for", neighbor),
			Vector2(OFFSETS[direction].y * 1280, OFFSETS[direction].x * 720)
		)
	assert_eq(model.call("map_position_for_world", Vector2(-0.01, -0.01)), Vector2i(1, 1))
	assert_eq(model.call("map_position_for_world", Vector2(1279.99, 719.99)), Vector2i(2, 2))
	assert_eq(model.call("map_position_for_world", Vector2(1280, 720)), Vector2i(3, 3))
	var context := RoomContext.new()
	assert_false(context.has_connection(-1))
	assert_false(context.has_connection(4))


## 无效坐标、非相邻、单向连接和资源缺失均不得改变状态或成功信号。
## @return 无返回值。
func test_rejected_moves_preserve_state_and_signal_count() -> void:
	var model: Node = _model()
	var observed: Array[Vector2i] = []
	var discovered: Array[Vector2i] = []
	model.connect(
		"current_room_changed", func(position: Vector2i) -> void: observed.append(position)
	)
	model.connect("room_discovered", func(position: Vector2i) -> void: discovered.append(position))
	for invalid in [Vector2i(-1, 2), Vector2i(5, 2), Vector2i(0, 0), Vector2i(3, 3)]:
		assert_false(bool(model.call("try_enter_room", invalid)))
	var grid: Array = model.get("map")
	grid[1][2] = "void"
	assert_false(bool(model.call("try_enter_room", Vector2i(1, 2))))
	var connections: Dictionary = model.get("scene_to_scene")
	connections[Vector2i(2, 3)] = [1, 1, 1, 0]
	assert_false(bool(model.call("try_enter_room", Vector2i(2, 3))), "单向连接不得开放。")
	var roads: Dictionary = model.get("map_road_in_map")
	roads[Vector2i(3, 2)] = "res://missing_room_for_contract.tscn"
	assert_false(bool(model.call("try_enter_room", Vector2i(3, 2))))
	assert_eq(model.get("current_position"), Vector2i(2, 2))
	assert_eq(observed.size(), 0)
	assert_eq(discovered.size(), 0, "失败请求不得提前揭示目标房间。")
	assert_true(bool(model.call("try_enter_room", Vector2i(2, 1))))
	assert_eq(observed, [Vector2i(2, 1)])
	assert_eq(discovered, [Vector2i(2, 1)])
	assert_true(bool(model.call("try_enter_room", Vector2i(2, 1))))
	assert_eq(observed.size(), 1, "重复进入当前房间不得重发成功信号。")
	assert_eq(discovered.size(), 1, "重复进入当前房间不得重发探索信号。")


## 探索集合必须幂等、可查询，并按行列稳定排序返回副本。
## @return 无返回值。
func test_discovered_room_collection_is_stable_and_read_only() -> void:
	var model: Node = _model()
	assert_true(bool(model.call("discover_room", Vector2i(3, 2))))
	assert_true(bool(model.call("discover_room", Vector2i(1, 4))))
	assert_false(bool(model.call("discover_room", Vector2i(3, 2))))
	assert_false(bool(model.call("discover_room", Vector2i(-1, 0))))
	assert_true(bool(model.call("is_room_discovered", Vector2i(1, 4))))
	var positions: Array[Vector2i] = model.call("get_discovered_positions")
	assert_eq(positions, [Vector2i(1, 4), Vector2i(3, 2)])
	positions.clear()
	assert_eq((model.call("get_discovered_positions") as Array).size(), 2)


## 玩家与来源标记必须共享逻辑坐标协议，并按稳定 ID 去重或删除。
## @return 无返回值。
func test_marker_model_supports_source_deduplication_and_player_removal() -> void:
	var model: Node = _model()
	var config: Resource = MARKER_CONFIG.new()
	config.set("marker_type", &"contract_marker")
	config.set("icon", load("res://res/room_icon/room_marker/Room_Marker.png"))
	var changed_count: Array[int] = [0]
	model.connect("markers_changed", func() -> void: changed_count[0] += 1)
	assert_true(
		bool(model.call("register_source_marker", &"scene:one", config, Vector2(2.25, 3.5)))
	)
	assert_false(
		bool(model.call("register_source_marker", &"scene:one", config, Vector2(2.25, 3.5)))
	)
	assert_eq(changed_count[0], 1)
	var player_id: StringName = model.call("add_player_marker", config, Vector2(4.0, 1.0))
	assert_ne(player_id, &"")
	assert_eq((model.call("get_marker_snapshot") as Array).size(), 2)
	assert_false(
		bool(model.call("remove_nearest_player_marker", Vector2(2.25, 3.5), 0.2)), "来源标记不可被右键删除。"
	)
	assert_true(bool(model.call("remove_nearest_player_marker", Vector2(4.1, 1.0), 0.2)))
	assert_eq((model.call("get_marker_snapshot") as Array).size(), 1)


## 标记 Resource 默认值必须可安全创建，并由 Inspector 覆盖表现字段。
## @return 无返回值。
func test_marker_config_has_safe_defaults() -> void:
	var config: Resource = MARKER_CONFIG.new()
	assert_eq(config.get("marker_type"), &"marker")
	assert_eq(config.get("display_name"), "地图标记")
	assert_true(bool(config.get("allow_map_display")))
	assert_true(bool(config.get("active")))
	assert_eq(float(config.get("marker_scale")), 1.0)
	assert_true(bool(config.get("player_placeable")))


## 每个坐标只创建一个资源；同路径跨坐标共享 PackedScene，上下文不包含节点。
## @return 无返回值。
func test_resource_identity_and_context_data_boundary() -> void:
	var model: Node = _model()
	var first: MapSceneResource = model.call("get_scene_resource", Vector2i(2, 2))
	var other: MapSceneResource = model.call("get_scene_resource", Vector2i(2, 3))
	assert_eq(first, model.call("get_scene_resource", Vector2i(2, 2)))
	assert_ne(first, other)
	assert_eq(first.packed_scene, other.packed_scene)
	var context: RoomContext = model.call("get_room_context", Vector2i(2, 2))
	assert_eq(context.scene_resource, first)
	assert_eq(context.room_position, Vector2i(2, 2))
	assert_eq(context.room_size, Vector2(1280, 720))
	for property in context.get_property_list():
		assert_false(context.get(property["name"]) is Node, "上下文不得含运行时节点。")
	assert_eq((model.call("get_window_positions", Vector2i.ZERO) as Array).size(), 4)
	assert_eq((model.call("get_window_positions", Vector2i(2, 2)) as Array).size(), 9)


## 窗口外节点实际释放，回访创建新节点并复用原场景资源。
## @return 无返回值。
func test_window_releases_nodes_and_reuses_resources_on_return() -> void:
	# 编辑器测试器同步回收夹具，不会等待下一帧；必须在游戏中 await 调用本用例。
	if Engine.is_editor_hint():
		skip("节点释放需要跨帧；请在运行中的游戏通过 game_eval await 执行本用例。")
		return
	var view := _runtime_view()
	var model: Node = view.get("map_world_model")
	var start := Vector2i(2, 2)
	var east := Vector2i(2, 3)
	assert_true(view.get("current_scene") != null, "出生点必须立即有真实房间。")
	assert_true((view.call("get_active_positions") as Array).size() < 9, "邻房应分帧装入。")
	var activation_frames: Array[int] = []
	view.connect("room_activated", func(_position: Vector2i, _scene: Node2D) -> void:
		activation_frames.append(Engine.get_process_frames()))
	var ready := await _wait_for_window(view, start)
	assert_true(ready, "出生点的完整窗口必须能就绪。")
	if not ready:
		return
	assert_eq(activation_frames.size(), 8, "启动后应逐步激活其余八间邻房。")
	for index in range(1, activation_frames.size()):
		assert_gt(activation_frames[index], activation_frames[index - 1], "同一帧不能集中挂载多间邻房。")
	var instances: Dictionary = view.get("active_instances")
	var old_room: Node2D = instances[Vector2i(1, 1)]
	var old_id: int = old_room.get_instance_id()
	var old_resource: Resource = model.call("get_scene_resource", Vector2i(1, 1))
	assert_true(bool(model.call("try_enter_room", east)))
	assert_true(await _wait_for_window(view, east), "向东进入房间后应收敛至新的窗口。")
	assert_false(instances.has(Vector2i(1, 1)))
	await (Engine.get_main_loop() as SceneTree).process_frame
	assert_false(is_instance_valid(old_room), "窗口外旧房间必须真正释放。")
	assert_true(bool(model.call("try_enter_room", start)))
	ready = await _wait_for_window(view, start)
	assert_true(ready, "折返后原窗口必须重新就绪。")
	if not ready:
		return
	assert_ne((instances[Vector2i(1, 1)] as Node).get_instance_id(), old_id)
	assert_eq(model.call("get_scene_resource", Vector2i(1, 1)), old_resource)
	assert_eq((view.get("map_scene") as Dictionary).size(), 9)
	assert_eq(view.get("current_position"), Vector2i(2, 2))
	assert_true(view.get("current_scene") != null)


## Controller 只观察连续位置：有效跨界更新地图，无连接方向拒绝且不回写玩家。
## @return 无返回值。
func test_controller_observes_player_without_teleporting() -> void:
	var model: Node = _model()
	var controller: Node = track(CONTROLLER.new()) as Node
	var player := track(Node2D.new()) as Node2D
	controller.set("_map_world_model", model)
	controller.set("_player", player)
	player.position = Vector2(1281, 352)
	controller.call("_process", 0.016)
	assert_eq(model.get("current_position"), Vector2i(2, 3))
	assert_eq(player.position, Vector2(1281, 352))
	player.position = Vector2(1281, -1)
	var connections: Dictionary = model.get("scene_to_scene")
	connections[Vector2i(2, 3)] = [0, 1, 1, 1]
	controller.call("_process", 0.016)
	assert_eq(model.get("current_position"), Vector2i(2, 3))
	assert_eq(player.position, Vector2(1281, -1))


## Model 的真实信号必须刷新 View 兼容字段，并向已有消费者广播一次。
## @return 无返回值。
func test_model_signal_updates_current_room_compatibility_surface() -> void:
	# 信号会触发真实房间配置，编辑器中的非工具脚本占位实例不能执行该链路。
	if Engine.is_editor_hint():
		skip("信号兼容需要真实房间实例；请在运行中的游戏通过 game_eval await 执行本用例。")
		return
	var view := _runtime_view()
	var model: Node = view.get("map_world_model")
	var start := Vector2i(2, 2)
	var east := Vector2i(2, 3)
	var notifications: Array = []
	view.connect(
		"on_entered_room",
		func(position: Vector2i, scene: Node2D) -> void: notifications.append([position, scene])
	)
	var ready := await _wait_for_window(view, start)
	assert_true(ready, "离开前要有已准备好的相邻房间。")
	if not ready:
		return
	assert_eq(notifications.size(), 0, "预加载邻房不能广播进入房间。")
	assert_eq(model.call("get_discovered_positions"), [start], "预加载不能在大地图提前揭示邻房。")
	assert_true(bool(model.call("try_enter_room", east)))
	assert_eq(view.get("current_position"), east)
	assert_eq(notifications.size(), 1)
	if notifications.size() != 1:
		return
	assert_eq(notifications[0][0], east)
	assert_eq(notifications[0][1], view.get("current_scene"))
	assert_eq((view.get("map_scene") as Dictionary)[east], view.get("current_scene"))
	assert_eq((view.get("current_scene") as Node2D).position, Vector2(1280, 0))
	# 同帧折返时，东侧最外一列只属于刚取消的窗口，迟到的加载结果不能激活它。
	var activated_after_return: Array[Vector2i] = []
	view.connect("room_activated", func(position: Vector2i, _scene: Node2D) -> void:
		activated_after_return.append(position))
	var outer := Vector2i(2, 4)
	model.call("request_room_scene", outer)
	assert_true(bool(model.call("try_enter_room", start)))
	assert_true(await _wait_for_window(view, start))
	var tree := Engine.get_main_loop() as SceneTree
	var deadline := Time.get_ticks_msec() + 5000
	while model.call("get_room_load_status", outer) == ResourceLoader.THREAD_LOAD_IN_PROGRESS and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	assert_eq(model.call("get_room_load_status", outer), ResourceLoader.THREAD_LOAD_LOADED)
	await tree.process_frame
	assert_false(view.call("is_room_active", outer), "资源留在缓存时，过期窗口也不能产生房间。")
	for position: Vector2i in activated_after_return:
		assert_true(position.y < 4, "折返后仍激活了旧窗口的房间 %s。" % str(position))
	assert_eq(view.get("current_position"), start)
	assert_eq(notifications.size(), 2, "每次真正换房只广播一次。")
	assert_eq(model.call("get_discovered_positions"), [start, east], "只有实际进入过的房间应被揭示。")


## 用户确认的初始出生点写在 Main 场景；跨房 Controller 仍不改玩家位置。
## @return 无返回值。
func test_main_authors_initial_spawn_inside_start_room() -> void:
	var packed := load("res://scenes/Main.tscn") as PackedScene
	assert_true(packed != null, "Main 必须可加载。")
	if packed == null:
		return
	var state: SceneState = packed.get_state()
	var found: bool = false
	for index in range(state.get_node_count()):
		if String(state.get_node_path(index)).trim_prefix("./") != "PlayerChar":
			continue
		for property_index in range(state.get_node_property_count(index)):
			if state.get_node_property_name(index, property_index) == &"position":
				found = true
				assert_eq(state.get_node_property_value(index, property_index), Vector2(640, 360))
	assert_true(found, "Main 必须显式配置初始出生点。")
