extends Node

## 用真实物理进出检测区，验证独立景物的淡化、动画、暂停和快速折返。

var _checks: int = 0
var _failed: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.world_2d = World2D.new()
	viewport.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(viewport)
	var player := CharacterBody2D.new()
	player.collision_layer = 16
	player.collision_mask = 0
	player.add_to_group(&"Player")
	var collider := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 6
	collider.shape = circle
	player.add_child(collider)
	player.position = Vector2(1100, 650)
	viewport.add_child(player)
	var names: Array[String] = []
	for file_name: String in DirAccess.get_files_at("res://scenes/map_scenes/decorations/props"):
		if file_name.ends_with(".tscn"):
			names.append(file_name.get_basename())
	_check(names.size() == 95, "五生态应有95个独立景物场景")
	for prop_name: String in names:
		var packed := load("res://scenes/map_scenes/decorations/props/%s.tscn" % prop_name) as PackedScene
		var prop := packed.instantiate() as Node2D
		prop.position = Vector2(400, 400)
		prop.scale = Vector2(2, 2)
		viewport.add_child(prop)
		var sprite := prop.get_node("Sprite2D") as Sprite2D
		var animation := prop.get_node("AnimationPlayer") as AnimationPlayer
		var area := prop.get_node("Proximity") as Area2D
		var center := (area.get_node("CollisionShape2D") as Node2D).global_position
		_check(sprite.material == null, "%s 不应依赖着色器" % prop_name)
		player.position = center
		await get_tree().create_timer(0.3).timeout
		_check(is_equal_approx(prop.modulate.a, 0.35), "%s 靠近时未淡化" % prop_name)
		if animation.has_animation(&"sway"):
			var before := sprite.rotation
			await get_tree().create_timer(0.1).timeout
			_check(not is_equal_approx(before, sprite.rotation), "%s 动画没有运行" % prop_name)
			_check(prop.get_node("Base").rotation == 0.0, "%s 根部不应随动画旋转" % prop_name)
			var paused_rotation := sprite.rotation
			get_tree().paused = true
			await get_tree().create_timer(0.08).timeout
			_check(is_equal_approx(paused_rotation, sprite.rotation), "%s 暂停时动画应停止" % prop_name)
			get_tree().paused = false
		player.position = Vector2(1100, 650)
		await get_tree().create_timer(0.3).timeout
		_check(is_equal_approx(prop.modulate.a, 1.0), "%s 离开后未恢复" % prop_name)
		_check(prop.position == Vector2(400, 400) and prop.scale == Vector2(2, 2), "%s 动画不应移动根节点" % prop_name)
		if prop_name == "bamboo":
			player.position = center
			await get_tree().create_timer(0.06).timeout
			player.position = Vector2(1100, 650)
			await get_tree().create_timer(0.06).timeout
			player.position = center
			await get_tree().create_timer(0.3).timeout
			_check(is_equal_approx(prop.modulate.a, 0.35), "快速折返不能残留错误透明度")
			player.position = Vector2(1100, 650)
		prop.queue_free()
		await get_tree().process_frame
	viewport.queue_free()
	print("SCENERY_PROP_RESULT checks=%d failed=%d scenes=%d" % [_checks, _failed, names.size()])


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(message)
