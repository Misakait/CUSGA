extends Node

## 仅在样板试玩中提供切图与倍率切换，不参与正式游戏。

## 本预览路线的地点总数，用于限制上一处和下一处的边界。
@export var location_count: int = 12

var _overview: bool = false
var _target_column: int = -1
var _target_site := Vector2.ZERO

@onready var _view := $"../MapSystem/MapInstantiator" as Node2D
@onready var _model := $"../MapSystem/MapWorldModel"
@onready var _controller := $"../MapSystem/MapWorldController"
@onready var _player := $"../PlayerChar" as Node2D
@onready var _camera := $"../PlayerChar/Camera2D" as Camera2D


func _ready() -> void:
	set_process(false)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or get_tree().paused:
		return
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
			_camera.zoom = Vector2.ONE if _overview else Vector2(1.5, 1.5)
			_camera.reset_smoothing()
			get_viewport().set_input_as_handled()
		KEY_3, KEY_4:
			# 提供直接站在遮挡后的验收落点，离开后仍可正常行走与过图。
			_jump_to(0 if event.keycode == KEY_3 else 1, Vector2(434, 150) if event.keycode == KEY_3 else Vector2(510, 145))
			get_viewport().set_input_as_handled()
		KEY_BRACKETLEFT, KEY_BRACKETRIGHT:
			# 快速连按会继续修改目标，第一间尚在加载时也不会丢掉第二次按键。
			var start: Vector2i = _model.get("start_position")
			var current: Vector2i = _model.get("current_position")
			var column := _target_column if _target_column >= 0 else current.y - start.y
			column = clampi(column + (-1 if event.keycode == KEY_BRACKETLEFT else 1), 0, location_count - 1)
			_jump_to(column)
			get_viewport().set_input_as_handled()


func _jump_to(column: int, site: Vector2 = Vector2(640, 360)) -> void:
	_target_column = clampi(column, 0, location_count - 1)
	_target_site = site
	set_process(true)


func _process(_delta: float) -> void:
	var start: Vector2i = _model.get("start_position")
	var target := start + Vector2i(0, _target_column)
	var current: Vector2i = _model.get("current_position")
	if current != target:
		var next := current + Vector2i(0, signi(target.y - current.y))
		# 只进入已经挂载的相邻房间，远处生态也能沿原有路线逐房收费。
		if not _view.call("is_room_active", next):
			if not _view.call("prioritize_room", next):
				_finish_jump()
			return
		if not _controller.call("request_room_transition", next):
			_finish_jump()
			return
		current = next
	var origin: Vector2 = _model.call("world_origin_for", current)
	var room_size: Vector2 = _model.get("room_size")
	var site := _target_site if current == target else room_size * 0.5
	# 每一步都要同步玩家位置，否则正式控制器会把仍留在上一间的玩家判作折返。
	_player.global_position = _view.to_global(origin + site)
	_camera.reset_smoothing()
	if current == target:
		_finish_jump()


func _finish_jump() -> void:
	_target_column = -1
	set_process(false)
