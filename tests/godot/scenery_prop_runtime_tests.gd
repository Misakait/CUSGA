extends Node

## 使用正式玩家的脚部碰撞体，验证景物淡化、动画、实体阻挡和可通行区域。

var _checks: int = 0
var _failed: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.world_2d = World2D.new()
	viewport.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(viewport)
	# 直接使用正式玩家的横向胶囊、偏移和缩放，只让测试驱动移动。
	var player_scene := preload("res://scenes/player_scenes/PlayerChar.tscn")
	var player := player_scene.instantiate() as CharacterBody2D
	player.get_node("PlayerState").process_mode = Node.PROCESS_MODE_DISABLED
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
		await _check_walkable_space(player, prop, prop_name)
		prop.queue_free()
		await get_tree().process_frame
	viewport.queue_free()
	print("SCENERY_PROP_RESULT checks=%d failed=%d scenes=%d" % [_checks, _failed, names.size()])


func _check_walkable_space(player: CharacterBody2D, prop: Node2D, prop_name: String) -> void:
	var solid := prop.get_node_or_null("Footprint") as StaticBody2D
	var feet := player.get_node("CollisionShape2D") as CollisionShape2D
	var foot_offset := feet.global_position - player.global_position
	if prop_name in ["ancient_tree", "moss_rock", "market_stall", "root_arch",
			"sandstone_stack", "reef_pillar", "basalt_stack", "iron_pillar"]:
		_check(solid != null, "%s 应在根脚处提供实体" % prop_name)
		if solid == null:
			return
		_check(solid.collision_layer == 32 and solid.collision_mask == 16, "%s 实体的物理层应与正式玩家配对" % prop_name)
		for facing: int in [1, -1]:
			prop.transform = Transform2D(0.0, Vector2(2 * facing, 2), 0.0, prop.position)
			await get_tree().physics_frame
			await get_tree().physics_frame
			# 从图上看得见的脚部向北走；拱门测左门柱，翻面后还要命中同一根柱。
			var local_foot_x := -40.0 if prop_name == "root_arch" else 0.0
			var center := prop.to_global(Vector2(local_foot_x, 0))
			player.global_position = center + Vector2(0, 70) - foot_offset
			var hit := player.move_and_collide(Vector2(0, -150))
			_check(hit != null and hit.get_collider() == solid, "%s 朝向%d正面行走应被脚部挡住" % [prop_name, facing])
			# 从命中位置稍退一步，沿外侧真正走完三段绕行路线。
			player.move_and_collide(Vector2(0, 18))
			var texture := (prop.get_node("Sprite2D") as Sprite2D).texture
			var side := Vector2(texture.get_width() * 2 + 36, 0)
			var around := player.move_and_collide(side)
			var beyond := player.move_and_collide(Vector2(0, -110))
			var behind := player.move_and_collide(-side)
			_check(around == null and beyond == null and behind == null, "%s 朝向%d应能从侧面绕至背后" % [prop_name, facing])
		prop.transform = Transform2D(0.0, Vector2(2, 2), 0.0, prop.position)
		await get_tree().physics_frame
		await get_tree().physics_frame
	if prop_name == "root_arch" or prop_name == "grass_tuft":
		player.global_position = prop.global_position + Vector2(0, 65) - foot_offset
		_check(player.move_and_collide(Vector2(0, -140)) == null, "%s 中央应允许角色穿行" % prop_name)
	if prop_name == "ancient_tree":
		# 在树冠高度水平穿过，即使淡化区域已触发也允许从树后横穿。
		player.global_position = prop.global_position + Vector2(-108, -128) - foot_offset
		_check(player.move_and_collide(Vector2(216, 0)) == null, "树冠下应能横穿")
	player.position = Vector2(1100, 650)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		push_error(message)
