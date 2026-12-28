## 五境探索的三维显示。只订阅房间和棋盘生命周期，不创建新局、结算或接管存档。
extends Node3D

const LAND = preload("res://scenes/map_scenes/previews/hd2d/terrain.gd")
const TRAVELLER = preload("res://scenes/map_scenes/previews/hd2d/traveller.png")
const TILT := LAND.PITCH
const SCALE := 1.0 / LAND.UNIT
# 将角色、立体景物和资源沿正交视线等量前移，保留投影和相互深度，避免底座伸入地面被裁掉。
const FRONT := Vector3(0, sin(deg_to_rad(TILT)), cos(deg_to_rad(TILT))) * 2.25
@onready var _camera := $Camera as Camera3D
@onready var _sun := $Sun as DirectionalLight3D
@onready var _player := $"../PlayerChar" as CharacterBody2D
@onready var _view := $"../MapSystem/MapInstantiator"
@onready var _map := $"../MapSystem" as Node2D
@onready var _flat := $"../PlayerChar/Camera2D" as Camera2D
@onready var _feet := $"../PlayerChar/CollisionShape2D" as CollisionShape2D
var _rooms := {}
var _atlases := {}
var _jobs := {}
# 仅保留几个最近离开的房间的静态地形，不持有原房间、卡片、碰撞或玩家状态。
var _recent := {}
const RECENT_LIMIT := 3
var _retired: Array[int] = []
var _ocean := MeshInstance3D.new()
var _sea := ShaderMaterial.new()
var _layer := CanvasLayer.new()
var _grove: Node2D
## 仅由独立试玩场景设置，正式探索始终跟随二维相机。
@export var preview_camera := false
var _hero := Sprite3D.new()
var _sky := Environment.new()
var _focus := Vector2(580,326)
var _clock := 0.0
var _night := 0.0
var _mode := 0
var _overview := false
var _zoom := 1.25
var _direction := 0
var _walk := 0.0
# 用原碰撞多边形的中线作为前后分界，贴图留白不参与遮挡判定。
var _occluders := {}
var _masks := {}
var _wind: Array[Sprite3D] = []
var _air := preload("res://scenes/map_scenes/previews/hd2d/air.gd").new()
var _lens := ShaderMaterial.new()
var _dusk := 0.0
var _spots := preload("res://scenes/map_scenes/previews/hd2d/gather_spots.gd").new()


func _ready() -> void:
	if _view.current_scene == null or not _view.current_scene.has_node("MapContainer/PixelScenery"):
		# 旧地图和不带五境资源的测试场景仍可单独打开。
		set_process(false)
		visible = false
		for unused in [_hero, _layer, _air, _spots, _ocean]:
			unused.free()
		return
	process_priority = 50
	_player.get_node("Visuals").hide()
	# 脚底宽度按角色靴子而非斗笠计算。复制一份形状，避免污染玩家预制体和别的场景。
	var boot := CapsuleShape2D.new()
	boot.radius = 6.0 / absf(_player.scale.y)
	boot.height = 20.0 / absf(_player.scale.x)
	_feet.shape = boot
	$"../DayNightFilterLayer".hide()
	if not preview_camera:
		_flat.zoom = Vector2(1.1, 1.1)
		_flat.offset = Vector2(0, -37)
		_flat.force_update_scroll()
	_setup_light()
	_setup_lens()
	_sea.shader = LAND.SEA
	var plane := PlaneMesh.new()
	plane.size = Vector2(160, 160)
	_ocean.mesh = plane
	_ocean.material_override = _sea
	_ocean.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ocean)
	add_child(_air)
	add_child(_spots)
	_hero.texture = TRAVELLER
	_hero.hframes = 3
	_hero.vframes = 3
	_hero.pixel_size = 0.0625
	_hero.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hero.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_hero.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_hero.render_priority = 4
	add_child(_hero)
	# 开局首间可能已经在树上，后续由原地图的加载窗口逐间挂载和释放。
	var contents: Array[Node] = []
	for key: Vector2i in _view.active_instances:
		var room: Node2D = _view.active_instances[key]
		_mount(key, room)
		if room.has_node("RoomContentRoot"):
			contents.append(room.get_node("RoomContentRoot"))
	_spots.depth_offset = FRONT
	_spots.bind_rooms(contents, $"../BoardSystem/BoardController", _player)
	_view.room_activated.connect(_mount)
	_view.room_deactivating.connect(_unmount)
	_view.on_entered_room.connect(_entered)
	_map.visibility_changed.connect(_sync_visibility)
	_entered(_view.current_position, _view.current_scene)
	_sync_visibility()
	_process(0.0)


func _sync_visibility() -> void:
	# 正式战斗在切换相机前隐藏地图。同步停掉后处理，避免战斗画面被探索景深覆盖。
	visible = _map.is_visible_in_tree()
	_layer.visible = visible
	set_process(visible)


func _mount(key: Vector2i, room: Node2D) -> void:
	if _rooms.has(key) or not room.has_node("MapContainer/PixelScenery"):
		return
	var biome := room.scene_file_path.get_base_dir().get_base_dir().get_file()
	var land := _recent.get(key) as LAND
	if land != null:
		_recent.erase(key)
		land.reconnect_room(room)
		land.show()
	else:
		land = LAND.new()
		land.name = room.name
		land.position = LAND.site(room.global_position) - LAND.site(Vector2.ZERO)
		add_child(land)
		var job := land.capture(room, biome, _sea, _atlases)
		if key == _view.current_position:
			# 出生房首帧就要有地面。邻房在接近桥口前异步准备，原房间碰撞同步生效。
			job.prepare()
			land.display(job)
		else:
			land.visible = false
			var task := WorkerThreadPool.add_task(job.prepare)
			_jobs[key] = {"task": task, "job": job}
	_spawn_props(room, land, biome)
	_rooms[key] = land
	room.get_node("MapContainer").hide()
	if room.scene_file_path.get_file() == "ancient_tree.tscn":
		_grove = room
		var falls := LAND.site(room.global_position + Vector2(744, 646))
		_sea.set_shader_parameter("falls", Vector2(falls.x, falls.z))
		_sea.set_shader_parameter("has_falls", 1.0)


func _unmount(key: Vector2i, room: Node2D) -> void:
	if not _rooms.has(key):
		return
	var land := _rooms[key] as LAND
	# 先摘掉每帧更新的引用，避免下一帧继续访问已经卸载的树冠。
	_occluders.erase(land)
	_wind = _wind.filter(func(prop: Sprite3D) -> bool: return prop.get_parent() != land)
	if _jobs.has(key):
		# 立刻折返时允许旧任务结束，不把它的结果安装到同坐标的新实例上。
		_retired.append(_jobs[key].task)
		_jobs.erase(key)
		land.queue_free()
	else:
		# 仅重用已完成的网格和材质，避免折返时沿用上次的遮挡透明度或景物引用。
		land.hide()
		for child in land.get_children():
			if child is Sprite3D:
				child.queue_free()
		_recent[key] = land
		if _recent.size() > RECENT_LIMIT:
			var oldest: Vector2i = _recent.keys()[0]
			_recent[oldest].queue_free()
			_recent.erase(oldest)
	_rooms.erase(key)
	if _grove == room:
		_grove = null
		_sea.set_shader_parameter("has_falls", 0.0)


func _finish_ground(key: Vector2i) -> void:
	var pending: Dictionary = _jobs[key]
	WorkerThreadPool.wait_for_task_completion(pending.task)
	_rooms[key].display(pending.job)
	_rooms[key].visible = true
	_jobs.erase(key)


func _flush_ground() -> void:
	for task in _retired.duplicate():
		if WorkerThreadPool.is_task_completed(task):
			WorkerThreadPool.wait_for_task_completion(task)
			_retired.erase(task)
	# 同帧有多间房完成时只上传一间，避免把后台工作又集中到一个渲染帧中。
	for key: Vector2i in _jobs.keys():
		if WorkerThreadPool.is_task_completed(_jobs[key].task):
			_finish_ground(key)
			break


func _exit_tree() -> void:
	# 所有已提交的任务都必须回收，包括切到主菜单时仍在准备的邻房。
	for pending: Dictionary in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(pending.task)
	for task in _retired:
		WorkerThreadPool.wait_for_task_completion(task)
	_jobs.clear()
	_retired.clear()


func _entered(key: Vector2i, room: Node2D) -> void:
	# 显式传送可能早于邻房准备完毕，只有目的地需要立即可见。
	if _jobs.has(key):
		_finish_ground(key)
	_air.follow_room(room, room.scene_file_path.get_base_dir().get_base_dir().get_file())


func _setup_light() -> void:
	_sky.background_mode = Environment.BG_COLOR
	_sky.background_color = Color("256769")
	_sky.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_sky.ambient_light_color = Color("aacaca")
	_sky.ambient_light_energy = 0.54
	$Sky.environment = _sky
	_sun.rotation_degrees = Vector3(-42,-38,0)
	_sun.light_color = Color("fff0c8")
	_sun.light_energy = 1.2
	_sun.shadow_opacity = 0.70


func _spawn_props(room: Node2D, land: Node3D, biome: String) -> void:
	var decor := room.get_node("MapContainer/PixelScenery")
	_occluders[land] = []
	# 场景中的二维景物仍负责碰撞，隐藏的摆动动画和接近提示无需重复运行。
	for node in decor.get_children():
		if node.has_node("AnimationPlayer"):
			node.get_node("AnimationPlayer").stop()
		if node.has_node("Proximity"):
			node.get_node("Proximity").set_deferred("monitoring", false)
	for prop in decor.get_children():
		if not prop is Node2D or prop.scene_file_path.is_empty():
			continue
		var id: String = prop.scene_file_path.get_file().get_basename()
		# 读取场景已加载的原图，避免在每间房里再次按字符串加载同一资源。
		var visual := prop.get_node_or_null("Sprite2D") as Sprite2D
		var texture := visual.texture if visual != null else null
		if texture == null:
			var path := "res://res/content/scenery/%s/%s.png" % [biome, id]
			if not ResourceLoader.exists(path):
				continue
			texture = load(path) as Texture2D
		var point: Vector2 = prop.position
		var is_tree := id.ends_with("tree")
		var flat := id in ["tree_roots","fallen_leaves","fallen_branch","forest_pool","hot_spring",
			"lava_basin","lava_bubbles","tidal_pool","silverfish_pool","sinkhole","lotus_leaves","ash_drift","gold_sand"]
		var base_y := 0.0 if flat else _base_line(prop)
		var sprite := Sprite3D.new()
		sprite.name = prop.name
		sprite.texture = texture
		sprite.pixel_size = absf(prop.scale.y) / SCALE
		sprite.flip_h = prop.transform.determinant() < 0.0
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		sprite.shaded = true
		sprite.double_sided = true
		sprite.offset = Vector2(0,texture.get_height()*0.5)
		if flat:
			# 平铺后补偿俯角压缩，池岸与原地图描出的实体轮廓重合。
			sprite.rotation.x = -PI * 0.5
			sprite.scale.y = 1.0 / sin(deg_to_rad(TILT))
			sprite.position = LAND.site(point) + Vector3.UP * 0.025
			sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			# 与正交成像面平行，使同一景物的顶部和底部共享深度，角色不会穿入树干中间。
			sprite.rotation.x = -deg_to_rad(TILT)
			sprite.position = LAND.site(point + Vector2(0,base_y))
			sprite.position -= sprite.basis.y * base_y / SCALE
			sprite.position += FRONT + Vector3.UP * 0.025
		land.add_child(sprite)
		if not flat and (prop.has_node("Footprint") or texture.get_height() >= 28):
			_register_cover(land, sprite, prop.global_position, base_y)
		if id=="ancient_tree":
			_crown(sprite, prop.global_position, base_y)
		if is_tree or id in ["bamboo","grass_tuft","fiber_grass","fern","leaf_bush","herb_patch","sea_grass","kelp_tuft","fire_bloom","cable_reeds","dry_shrub"]:
			_wind.append(sprite)


## 仅供单房试玩切换光照和镜头，参数为光照模式和是否全景，无返回值。
func preview_view(mode: int, overview: bool) -> void:
	_mode = mode
	_overview = overview


## 无参数，无返回值。单房试玩的原卡对比开关。
func toggle_cards() -> void:
	_spots.toggle_original()


func _update_view(delta: float) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var foot := _feet.global_position
	if preview_camera:
		var goal := Vector2(640,330) if _overview else foot.lerp(Vector2(475,265),0.24)+Vector2(0,-53)
		_focus = _focus.lerp(goal,1.0-exp(-delta*10.0))
		_zoom = lerpf(_zoom,0.84 if _overview else 1.10,1.0-exp(-delta*6.0))
		get_viewport().canvas_transform = Transform2D(Vector2.RIGHT*_zoom,Vector2.DOWN*_zoom,viewport_size*0.5-_focus*_zoom)
	else:
		# 以正式相机的画布变换为准，保留过桥、读档和战斗返回时的坐标。
		var canvas := get_viewport().canvas_transform
		_focus = canvas.affine_inverse() * (viewport_size * 0.5)
		_zoom = canvas.x.length()
	var target := LAND.site(_focus)
	_ocean.position = target + Vector3.UP * LAND.SEA_LEVEL
	_camera.position = target+Vector3(0,sin(deg_to_rad(TILT)),cos(deg_to_rad(TILT)))*58.0
	_camera.look_at(target)
	_camera.size = viewport_size.y/(_zoom*SCALE)
	_hero.position = LAND.site(foot) + FRONT + Vector3.UP*0.06 + _camera.global_basis.y*1.13
	if is_instance_valid(_grove) and LAND.BRIDGE.has_point(_grove.to_local(foot)):
		_hero.position.y += 0.18
	var velocity := _player.velocity
	if velocity.length()>2:
		_walk += delta*10.0
		_direction = 1 if absf(velocity.x)>absf(velocity.y) else (2 if velocity.y<0 else 0)
		_hero.flip_h = velocity.x<0 and _direction==1
		_hero.frame = _direction*3+1+int(_walk)%2
	else:
		_hero.frame = _direction*3
	_update_cover(foot, delta)


func _base_line(prop: Node2D) -> float:
	var body := prop.get_node_or_null("Footprint")
	if body == null:
		return 0.0
	var top := INF
	var bottom := -INF
	for polygon in body.get_children():
		if polygon is CollisionPolygon2D and not polygon.disabled:
			for vertex: Vector2 in polygon.polygon:
				var y: float = polygon.to_global(vertex).y - prop.global_position.y
				top = minf(top, y)
				bottom = maxf(bottom, y)
	return (top + bottom) * 0.5 if top <= bottom else 0.0


func _register_cover(land: Node3D, sprite: Sprite3D, origin: Vector2, base_y: float) -> void:
	_occluders[land].append([sprite, origin.y + base_y])


func _update_cover(foot: Vector2, delta: float) -> void:
	var eye := foot - Vector2(0, 48)
	for group: Array in _occluders.values():
		for entry: Array in group:
			var sprite: Sprite3D = entry[0]
			var overlaps := foot.y < float(entry[1]) and _covers_body(sprite, eye)
			var opacity := move_toward(sprite.modulate.a, 0.30 if overlaps else 1.0, delta * 6.0)
			if not is_equal_approx(opacity, sprite.modulate.a):
				sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if opacity < 1.0 else SpriteBase3D.ALPHA_CUT_DISCARD
				sprite.modulate.a = opacity


func _covers_body(sprite: Sprite3D, eye: Vector2) -> bool:
	# 先做便宜的横向排除，再把头、肩和腰投回原图。镂空拱门与透明边角不会误触发。
	var p := sprite.global_position
	var local_x := eye.x - (p.x * SCALE + 640.0)
	var pixel := sprite.pixel_size * SCALE
	var rect := sprite.region_rect if sprite.region_enabled else Rect2(Vector2.ZERO, sprite.texture.get_size())
	if absf(local_x) > rect.size.x * pixel * 0.5 + 11.0:
		return false
	var center_y := 360.0 + SCALE * (p.z * sin(deg_to_rad(TILT)) - p.y * cos(deg_to_rad(TILT)))
	var uv := Vector2(local_x, eye.y - center_y) / pixel + rect.size * 0.5 + Vector2(0,sprite.offset.y)
	for offset: Vector2 in [Vector2.ZERO,Vector2(-10,5),Vector2(10,5),Vector2(0,23),Vector2(0,-12)]:
		var point := uv + offset / pixel
		if point.y < 0 or point.y >= rect.size.y or point.x < 0 or point.x >= rect.size.x:
			continue
		if sprite.flip_h:
			point.x = rect.size.x - 1 - floorf(point.x)
		if not _masks.has(sprite.texture):
			var mask := BitMap.new()
			mask.create_from_image_alpha(sprite.texture.get_image(), 0.45)
			_masks[sprite.texture] = mask
		if _masks[sprite.texture].get_bitv(Vector2i(rect.position + point)):
			return true
	return false


func _process(delta: float) -> void:
	_flush_ground()
	_clock += delta
	_update_view(delta)
	for sprite in _wind:
		sprite.rotation.z = sin(_clock*1.7+sprite.position.x*0.54+sprite.position.z)*0.02
	var time := get_node("/root/TimeSystem")
	var dusk := 0.0
	var night := 1.0 if time.get("IsNight") else 0.0
	if _mode == 0:
		var phase := float(time.get("PhaseProgress")) / TimeSystem.PhaseLength
		dusk = 0.0 if night>0 else phase
		night *= 1.0-phase*0.8
	else:
		dusk = 1.0 if _mode==1 else 0.0
		night = 1.0 if _mode==2 else 0.0
	_night = lerpf(_night,night,1-exp(-delta*3.5))
	_dusk = lerpf(_dusk,dusk,1-exp(-delta*3.5))
	dusk = _dusk
	_sun.rotation_degrees = Vector3(-43+dusk*17,-42+dusk*92+sin(_clock*0.15)*4.0,0)
	_sun.light_color = Color("fff0bf").lerp(Color("ff9552"),dusk).lerp(Color("7fbaff"),_night)
	_sun.light_energy = 0.78-_night*0.44
	_sky.ambient_light_color = Color("9abac5").lerp(Color("bc8879"),dusk).lerp(Color("5169a9"),_night)
	_hero.modulate = Color.WHITE.lerp(Color("b4caed"),_night)
	_sea.set_shader_parameter("clock", _clock)
	_sea.set_shader_parameter("night", _night)
	for land in _rooms.values():
		land.animate(_clock, _night)
	_spots.animate(delta, _feet.global_position, _night, _camera.global_basis)
	_air.animate(_clock,_night,_hero.position - FRONT - _camera.global_basis.y * 1.13)
	_lens.set_shader_parameter("clock",_clock)
	_lens.set_shader_parameter("night",_night)
	_lens.set_shader_parameter("dusk",dusk)


func _setup_lens() -> void:
	# 在默认二维画布之前处理三维颜色，保持所有卡片、文字、采集环的原始分辨率。
	var layer := _layer
	layer.layer = -1
	add_child(layer)
	var glass := ColorRect.new()
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lens.shader = preload("res://scenes/map_scenes/previews/hd2d/lens.gdshader")
	glass.material = _lens
	layer.add_child(glass)
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _crown(tree: Sprite3D, origin: Vector2, base_y: float) -> void:
	# 单独切出外层树冠，在树干前后形成错层。按原图下缘来定位，摆动不移动树脚。
	for index in 2:
		var branch := Sprite3D.new()
		branch.texture = tree.texture
		branch.region_enabled = true
		branch.region_rect = Rect2(2,0,140,75)
		branch.pixel_size = tree.pixel_size*(0.60 if index==0 else 0.48)
		branch.position = tree.position + Vector3.RIGHT * (-1.65 if index == 0 else 1.65)
		branch.position += tree.basis.y * (5.15 if index == 0 else 6.72)
		branch.position -= tree.basis.z * 0.04
		branch.rotation.x = -deg_to_rad(TILT)
		branch.shaded = true
		branch.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		branch.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		tree.get_parent().add_child(branch)
		_register_cover(tree.get_parent(), branch, origin, base_y)
		_wind.append(branch)
