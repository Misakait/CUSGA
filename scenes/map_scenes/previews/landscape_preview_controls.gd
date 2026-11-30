extends Node

## 仅在样板试玩中提供切图与倍率切换，不参与正式游戏。

## 本预览路线的地点总数，用于限制上一处和下一处的边界。
@export var location_count: int = 12

var _overview: bool = false


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or get_tree().paused:
		return
	var main := get_parent()
	var camera := main.get_node("PlayerChar/Camera2D") as Camera2D
	match event.keycode:
		KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5:
			if location_count == 60:
				_jump_to((event.keycode - KEY_F1) * 12)
				get_viewport().set_input_as_handled()
		KEY_1, KEY_2:
			var column := 0 if event.keycode == KEY_1 else 1
			_jump_to(column)
			get_viewport().set_input_as_handled()
		KEY_V:
			_overview = not _overview
			camera.zoom = Vector2.ONE if _overview else Vector2(1.5, 1.5)
			camera.reset_smoothing()
			get_viewport().set_input_as_handled()
		KEY_3, KEY_4:
			# 提供直接站在遮挡后的验收落点，离开后仍可正常行走与过图。
			_jump_to(0 if event.keycode == KEY_3 else 1, Vector2(434, 150) if event.keycode == KEY_3 else Vector2(510, 145))
			get_viewport().set_input_as_handled()
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			var view := main.get_node("MapSystem/MapInstantiator") as Node2D
			var model := main.get_node("MapSystem/MapWorldModel")
			var origin: Vector2 = model.call("world_origin_for", view.current_position)
			var column := floori(origin.x / 1280.0)
			column = clampi(column + (-1 if event.keycode == KEY_BRACKETLEFT else 1), 0, location_count - 1)
			_jump_to(column)
			get_viewport().set_input_as_handled()


func _jump_to(column: int, site: Vector2 = Vector2(640, 360)) -> void:
	var main := get_parent()
	var view := main.get_node("MapSystem/MapInstantiator") as Node2D
	var model := main.get_node("MapSystem/MapWorldModel")
	var controller := main.get_node("MapSystem/MapWorldController")
	var target: Vector2i = model.call("map_position_for_world", Vector2(column * 1280 + 640, 360))
	var current: Vector2i = model.current_position
	# 预览也按相邻房间逐步进入，不能把角色扔到尚未激活的远处地图。
	while current != target:
		var next := current + Vector2i(0, signi(target.y - current.y))
		if not controller.call("request_room_transition", next):
			return
		current = model.current_position
	(main.get_node("PlayerChar") as Node2D).global_position = view.to_global(Vector2(column * 1280, 0) + site)
	(main.get_node("PlayerChar/Camera2D") as Camera2D).reset_smoothing()
