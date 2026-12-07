extends Control

## 大地图书封的墨绿底、黄铜压线和四角装订花纹。布局按视口尺寸绘制。

func _draw() -> void:
	var outer := Rect2(Vector2.ZERO, size)
	draw_rect(outer, Color("#152923"))
	draw_rect(outer.grow(-8), Color("#21352e"))
	draw_rect(outer.grow(-12), Color("#796b44"), false, 1)
	draw_rect(outer.grow(-16), Color("#425043"), false, 1)
	for corner in [Vector2(13, 13), Vector2(size.x - 13, 13),
			Vector2(13, size.y - 13), size - Vector2(13, 13)]:
		var inward := Vector2(signf(size.x * 0.5 - corner.x), signf(size.y * 0.5 - corner.y))
		var x := Vector2(inward.x, 0)
		var y := Vector2(0, inward.y)
		draw_polyline(PackedVector2Array([corner + x * 36, corner + x * 10, corner + y * 10,
			corner + y * 36]), Color("#b29a60"), 2)
		draw_colored_polygon(PackedVector2Array([corner + inward * 4, corner + x * 12 + y * 4,
			corner + x * 4 + y * 12]), Color("#d7bc79"))
	draw_line(Vector2(36, 78), Vector2(size.x - 36, 78), Color("#657054"), 1)
