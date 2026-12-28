## 探索状态牌在鼠标下暂时淡出，让玩家看清被遮住的采集目标。
extends PanelContainer

const PEEK_ALPHA := 0.24


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# 状态牌和子控件需要透传点击，不能靠拦截鼠标的悬停信号判断。
		var local: Vector2 = get_global_transform_with_canvas().affine_inverse() * event.position
		modulate.a = PEEK_ALPHA if Rect2(Vector2.ZERO, size).has_point(local) else 1.0


func _notification(what: int) -> void:
	# 鼠标从窗口左上角直接离开时没有后续移动事件。
	if what == NOTIFICATION_WM_MOUSE_EXIT or what == NOTIFICATION_VISIBILITY_CHANGED:
		modulate.a = 1.0
