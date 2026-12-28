## 在五境探索和试玩中为现有采集卡附加三维景物。卡片本身仍处理输入、采集与进度。
extends Node3D

const LAND = preload("res://scenes/map_scenes/previews/hd2d/terrain.gd")
const GLOW = preload("res://scenes/map_scenes/previews/hd2d/glow.png")
const REACH := 120.0
# 不改变接收长按的区域。松散材料、低矮植物和水面标记不应形成看不见的硬墙。
const SOFT := ["branch","berry","leaf","wood_fiber","wood_seed","wood_herb","wood_mushroom",
	"wood_honey","fish","earth_clay","earth_salt","water_kelp","water_silk","water_silverfish",
	"fire_flower","fire_ash","fire_ember","gold_sand","gold_wire"]
# 每种景物配一枚小木牌。图案按行保存，每行七个像素，最左位为最高位。
const PROPS := {
	"branch": preload("res://res/content/scenery/wood/fallen_branch.png"),
	"stone": preload("res://res/content/scenery/wood/moss_rock.png"),
	"wood_fiber": preload("res://res/content/scenery/wood/fiber_grass.png"),
	"berry": preload("res://res/content/scenery/wood/berry_bush.png"),
	"leaf": preload("res://res/content/scenery/wood/leaf_bush.png"),
	"wood_bark": preload("res://res/content/scenery/wood/hollow_stump.png"),
	"wood_resin": preload("res://res/content/scenery/wood/fallen_log.png"),
	"wood_bamboo": preload("res://res/content/scenery/wood/bamboo.png"),
	"wood_seed": preload("res://res/content/scenery/wood/grass_tuft.png"),
	"wood_herb": preload("res://res/content/scenery/wood/herb_patch.png"),
	"wood_mushroom": preload("res://res/content/scenery/wood/blue_mushrooms.png"),
	"wood_honey": preload("res://res/content/scenery/wood/honey_hive.png"),
	"fish": preload("res://res/content/scenery/water/silverfish_pool.png"),
	"earth_clay": preload("res://res/content/scenery/earth/clay_bank.png"),
	"earth_coal": preload("res://res/content/scenery/earth/coal_outcrop.png"),
	"earth_flint": preload("res://res/content/scenery/earth/flint_boulder.png"),
	"earth_salt": preload("res://res/content/scenery/earth/salt_crust.png"),
	"earth_ochre": preload("res://res/content/scenery/earth/ochre_crag.png"),
	"earth_ore": preload("res://res/content/scenery/earth/iron_seam.png"),
	"earth_bone": preload("res://res/content/scenery/earth/fossil_slab.png"),
	"earth_quartz": preload("res://res/content/scenery/earth/quartz_cluster.png"),
	"water_coral": preload("res://res/content/scenery/water/fan_coral.png"),
	"water_icejade": preload("res://res/content/scenery/water/ice_spires.png"),
	"water_silk": preload("res://res/content/scenery/water/silk_anemone.png"),
	"water_pearl": preload("res://res/content/scenery/water/pearl_clam.png"),
	"water_glue": preload("res://res/content/scenery/water/blue_shells.png"),
	"water_kelp": preload("res://res/content/scenery/water/kelp_tuft.png"),
	"water_driftwood": preload("res://res/content/scenery/water/driftwood.png"),
	"water_silverfish": preload("res://res/content/scenery/water/silverfish_pool.png"),
	"fire_obsidian": preload("res://res/content/scenery/fire/obsidian_spires.png"),
	"fire_ore": preload("res://res/content/scenery/fire/fire_ore.png"),
	"fire_ember": preload("res://res/content/scenery/fire/lava_bubbles.png"),
	"fire_flower": preload("res://res/content/scenery/fire/fire_bloom.png"),
	"fire_ash": preload("res://res/content/scenery/fire/ash_drift.png"),
	"fire_scale": preload("res://res/content/scenery/fire/scale_nest.png"),
	"fire_sulfur": preload("res://res/content/scenery/fire/sulfur_vent.png"),
	"fire_crystal": preload("res://res/content/scenery/fire/ember_crystal.png"),
	"gold_iron": preload("res://res/content/scenery/gold/iron_outcrop.png"),
	"gold_wire": preload("res://res/content/scenery/gold/wire_coil.png"),
	"gold_copper": preload("res://res/content/scenery/gold/copper_boulders.png"),
	"gold_magnet": preload("res://res/content/scenery/gold/magnet_spires.png"),
	"gold_silver": preload("res://res/content/scenery/gold/silver_crystal.png"),
	"gold_gear": preload("res://res/content/scenery/gold/gear_heap.png"),
	"gold_core": preload("res://res/content/scenery/gold/core_pedestal.png"),
	"gold_sand": preload("res://res/content/scenery/gold/gold_sand.png"),
}
const MARKS := {
	"branch": ["864525", [2, 20, 24, 8, 62, 32, 64]],
	"stone": ["455363", [0, 28, 62, 103, 127, 62, 0]],
	"wood_fiber": ["997122", [8, 42, 28, 42, 28, 8, 8]],
	"berry": ["b03445", [34, 28, 8, 54, 119, 119, 54]],
	"leaf": ["27734a", [3, 15, 29, 59, 55, 46, 64]],
	"wood_bark": ["84472d", [28, 62, 42, 42, 42, 62, 99]],
	"wood_resin": ["c16319", [8, 8, 28, 62, 46, 62, 28]],
	"wood_bamboo": ["387340", [4, 102, 52, 12, 54, 20, 20]],
	"wood_seed": ["697936", [8, 42, 28, 8, 62, 8, 8]],
	"wood_herb": ["117458", [8, 42, 28, 127, 28, 42, 8]],
	"wood_mushroom": ["315980", [28, 62, 127, 127, 8, 8, 28]],
	"wood_honey": ["b36713", [54, 73, 73, 54, 20, 20, 8]],
	"fish": ["266483", [0, 14, 95, 125, 95, 14, 0]],
	"earth_clay": ["a04f31", [0, 12, 30, 30, 63, 127, 0]],
	"earth_coal": ["3a3542", [0, 28, 62, 127, 127, 126, 0]],
	"earth_flint": ["5d5365", [4, 14, 22, 47, 95, 62, 0]],
	"earth_salt": ["736978", [0, 8, 28, 28, 54, 119, 127]],
	"earth_ochre": ["ad4121", [0, 28, 62, 99, 107, 62, 0]],
	"earth_ore": ["844e40", [0, 28, 54, 111, 123, 62, 0]],
	"earth_bone": ["805d38", [3, 7, 6, 8, 48, 112, 96]],
	"earth_quartz": ["815482", [8, 28, 42, 107, 107, 62, 8]],
	"water_coral": ["b7494d", [8, 73, 75, 62, 28, 8, 28]],
	"water_icejade": ["08797d", [8, 28, 42, 85, 42, 28, 8]],
	"water_silk": ["76538c", [0, 51, 76, 0, 51, 76, 0]],
	"water_pearl": ["4568a0", [28, 34, 73, 73, 65, 34, 28]],
	"water_glue": ["2e5e89", [8, 28, 62, 42, 107, 62, 28]],
	"water_kelp": ["18714f", [34, 84, 42, 21, 42, 28, 8]],
	"water_driftwood": ["764c35", [0, 3, 13, 54, 108, 48, 0]],
	"water_silverfish": ["277f95", [0, 56, 125, 95, 125, 56, 0]],
	"fire_obsidian": ["4a3549", [4, 14, 31, 55, 119, 127, 62]],
	"fire_ore": ["933327", [8, 28, 54, 99, 107, 62, 28]],
	"fire_ember": ["c44317", [4, 12, 30, 59, 119, 54, 28]],
	"fire_flower": ["c02d20", [8, 42, 127, 62, 8, 58, 8]],
	"fire_ash": ["68575c", [36, 0, 18, 8, 28, 127, 0]],
	"fire_scale": ["933629", [127, 93, 107, 62, 54, 28, 8]],
	"fire_sulfur": ["a06e11", [0, 8, 28, 54, 107, 127, 0]],
	"fire_crystal": ["c23d22", [8, 28, 62, 107, 54, 28, 8]],
	"gold_iron": ["435766", [0, 126, 66, 36, 66, 126, 0]],
	"gold_wire": ["956622", [28, 34, 93, 85, 89, 34, 28]],
	"gold_copper": ["a34b25", [28, 34, 65, 73, 65, 34, 28]],
	"gold_magnet": ["5a455e", [99, 0, 99, 99, 119, 62, 28]],
	"gold_silver": ["485e85", [8, 8, 28, 127, 28, 8, 8]],
	"gold_gear": ["865836", [42, 62, 119, 34, 119, 62, 42]],
	"gold_core": ["187873", [28, 34, 93, 85, 93, 34, 28]],
	"gold_sand": ["a67018", [4, 32, 10, 0, 20, 62, 127]],
}

## 保存一个资源点的显示节点和短时动画状态，不持有采集规则。
class Spot:
	var card: Node2D
	var face: Sprite2D
	var hit: CollisionShape2D
	var sparks: CPUParticles3D
	var terrain: RefCounted
	var root: Node3D
	var prop: Sprite3D
	var sign: Sprite3D
	var kind: String
	var side := 1.0
	var maximum := 3
	var remaining := -2
	var lift := 0.0
	var alpha := 0.0
	var pulse := 0.0

## 与角色和立体景物共用的视线偏移，保证不同物体的投影仍贴合原二维碰撞。
var depth_offset := Vector3.ZERO
var _walker: CharacterBody2D
var _spots: Dictionary = {}
var _signs: Dictionary = {}
var _hover: Node2D
var _held: Node2D
var _original := false
var _pointer := Vector2.INF


## 参数为已经挂载的房间内容层、棋盘控制器和探索角色，无返回值。后续相邻房间由棋盘的新增信号接入。
func bind_rooms(contents: Array[Node], board: Node, walker: CharacterBody2D) -> void:
	_walker = walker
	for content in contents:
		for card in content.get_children():
			_attach(card)
	board.CardSpawned.connect(_attach)
	get_window().mouse_exited.connect(_clear_pointer)
	board.CardHoverStarted.connect(func(card: Node2D) -> void: _hover = card)
	board.CardHoverEnded.connect(_leave)
	board.CardPressed.connect(func(card: Node2D) -> void: _held = card)
	board.CardReleased.connect(_release)


func _attach(card: Node) -> void:
	if not card is Node2D or not card.has_method("GetTerrainInstanceOrNull") or _spots.has(card):
		return
	var terrain := card.call("GetTerrainInstanceOrNull") as RefCounted
	if terrain == null:
		return
	var data := terrain.get("TerrainData") as TerrainCardData
	if data == null:
		return
	# 从所属地点去掉完整前缀，不能按最后一个下划线切分，否则不同生态的矿石会混淆。
	var room := card.get_parent().get_parent() as Node2D
	if room == null or not room.has_node("MapContainer/PixelScenery") or not data.InteractionBehavior is ReusableGatheringInteraction:
		return
	var location := room.scene_file_path.get_file().get_basename()
	var kind := String(data.CardId).trim_prefix(location + "_")
	var face := card.get_node_or_null("Visuals") as Sprite2D
	if not PROPS.has(kind) or face == null:
		return
	var spot := Spot.new()
	spot.card = card
	spot.face = face
	spot.hit = card.get_node("Interaction/CollisionShape2D") as CollisionShape2D
	spot.terrain = terrain
	spot.kind = kind
	spot.maximum = data.InteractionBehavior.MaxHarvestCount
	var solid := card.get_node("Collision") as CollisionShape2D
	if kind in SOFT:
		# 只有玩家可穿过低矮材料。建筑占地仍能查到原有实体。
		_walker.add_collision_exception_with(card)
	else:
		# 原胶囊针对竖直卡框底栏。硬物只挡住贴图底部，角色能从其后经过。
		var block := CapsuleShape2D.new()
		block.radius = 5.0 / absf(card.scale.y)
		block.height = 26.0 / absf(card.scale.x)
		solid.shape = block
		solid.position = Vector2(0, 12.0 / absf(card.scale.y))
	# 南侧采集带靠近桥头灯，在草丛左侧插牌，留出灯光和通行空间。
	if location == "ancient_tree" and Rect2(496, 486, 84, 234).has_point(card.position):
		spot.side = -1.0
	spot.root = Node3D.new()
	add_child(spot.root)
	var shade := _sprite(spot.root, GLOW, 0.046)
	shade.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	shade.rotation.x = -PI / 2
	shade.scale.y = 0.60
	shade.position.y = 0.02
	shade.modulate = Color(0.04, 0.08, 0.05, 0.95)
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tex: Texture2D = PROPS[kind]
	var biome := room.scene_file_path.get_base_dir().get_base_dir().get_file()
	if kind == "stone":
		tex = {"earth": PROPS.earth_flint, "water": PROPS.water_icejade, "fire": PROPS.fire_obsidian, "gold": PROPS.gold_iron}.get(biome, tex)
	elif kind == "branch" and biome == "fire":
		tex = preload("res://res/content/scenery/fire/charred_log.png")
	elif kind == "branch" and biome == "water":
		tex = PROPS.water_driftwood
	var size := minf(62.0 / tex.get_width(), 61.0 / tex.get_height()) * LAND.UNIT
	spot.prop = _sprite(spot.root, tex, size)
	spot.prop.shaded = true
	spot.prop.offset.y = tex.get_height() * 0.5
	spot.prop.rotation.x = -deg_to_rad(LAND.PITCH)
	# 把显示深度放在底座中心，贴图底缘仍在卡中心下方 18 像素。
	spot.prop.position = LAND.site(Vector2(0,-6)) - LAND.site(Vector2.ZERO) - spot.prop.basis.y * (6.0 * LAND.UNIT)
	spot.prop.position.x = -0.12 * spot.side
	spot.prop.position += depth_offset
	spot.prop.flip_h = int(card.position.x) % 3 == 0
	if kind == "branch" and tex == PROPS.branch:
		# 两枝交叠，避免单根细枝在泥路上看不清。
		var twig := spot.prop.duplicate() as Sprite3D
		twig.position = Vector3(-0.12, 0.04, -0.26)
		twig.flip_h = not spot.prop.flip_h
		spot.prop.add_child(twig)
	spot.sign = _sprite(spot.root, null, 1.53 * LAND.UNIT)
	spot.sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	spot.sign.offset.y = 11.0
	spot.sign.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spot.face.visible = _original
	spot.sign.rotation.z = -0.09 * spot.side
	_spots[card] = spot
	card.tree_exiting.connect(_detach.bind(card), CONNECT_ONE_SHOT)


func _make_sparks(parent: Node3D) -> CPUParticles3D:
	var burst := CPUParticles3D.new()
	burst.emitting = false
	burst.one_shot = true
	burst.amount = 8
	burst.lifetime = 0.42
	burst.explosiveness = 1.0
	burst.direction = Vector3.UP
	burst.spread = 65.0
	burst.initial_velocity_min = 2.5
	burst.initial_velocity_max = 4.6
	burst.gravity = Vector3(0, -10, 0)
	var chip := BoxMesh.new()
	chip.size = Vector3(0.08, 0.11, 0.08)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ffe293")
	chip.material = mat
	burst.mesh = chip
	burst.position = Vector3(0, 0.54, 0.4)
	parent.add_child(burst)
	return burst


func _sprite(parent: Node3D, tex: Texture2D, size: float) -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.texture = tex
	sprite.pixel_size = size
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	parent.add_child(sprite)
	return sprite


func _clear_pointer() -> void:
	_pointer = Vector2.INF
	_hover = null


func _input(event: InputEvent) -> void:
	# 移动经过界面时先清空旧目标。只有未被界面消费的事件才会在下方重新选中。
	if event is InputEventMouseMotion:
		_pointer = Vector2.INF


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_pointer = event.position


func _pointed_card() -> Node2D:
	# 镜头移动时按原卡的实际矩形重新投影，不扩大采集区域，也不转发或消耗输入。
	if _pointer.is_finite():
		for spot: Spot in _spots.values():
			if not spot.card.is_visible_in_tree() or spot.hit.disabled:
				continue
			var local := spot.hit.get_global_transform_with_canvas().affine_inverse() * _pointer
			if spot.hit.shape.get_rect().has_point(local):
				return spot.card
		return null
	return _hover


func _leave(card: Node2D) -> void:
	if _hover == card:
		_hover = null


func _release(card: Node2D) -> void:
	if _held == card:
		_held = null


func _detach(card: Node2D) -> void:
	_leave(card)
	_release(card)
	var spot: Spot = _spots.get(card)
	if spot != null:
		if spot.kind in SOFT and is_instance_valid(_walker):
			_walker.remove_collision_exception_with(card)
		if is_instance_valid(spot.root):
			spot.root.queue_free()
		_spots.erase(card)


## 无参数，无返回值。原地切换展示方式，保留当前随机布局和资源剩余次数。
func toggle_original() -> void:
	_original = not _original


## 参数依次为帧间隔、玩家脚点、夜色强度和镜头朝向，返回值为空。
func animate(delta: float, foot: Vector2, night: float, camera_basis: Basis) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_held = null
	var pointed := _pointed_card()
	for spot: Spot in _spots.values():
		var card := spot.card
		spot.root.visible = not _original and card.is_visible_in_tree()
		if not spot.root.visible:
			spot.face.visible = true
			spot.face.modulate.a = 1.0
			spot.alpha = 0.0
			continue
		var active := card == (_held if _held != null else pointed)
		spot.alpha = move_toward(spot.alpha, 1.0 if active else 0.0, delta * 9.0)
		# 只收起显示子树，鼠标区域、阻挡、抖动和进度锚点仍在正式卡牌的原位。
		spot.face.visible = spot.alpha > 0.0
		spot.face.modulate.a = spot.alpha
		var pos := card.global_position
		var near := 1.0 - smoothstep(40.0, REACH, foot.distance_to(pos))
		spot.lift = lerpf(spot.lift, near, 1.0 - exp(-delta * 9.0))
		spot.root.position = LAND.site(pos + Vector2(0, 18))
		var count := int(spot.terrain.get("RemainingGatheringCount"))
		if count < 0:
			count = spot.maximum
		if count != spot.remaining:
			if count < spot.remaining:
				spot.pulse = 1.0
				if spot.sparks == null:
					spot.sparks = _make_sparks(spot.root)
					spot.sparks.position += depth_offset
				spot.sparks.restart()
			spot.remaining = count
			spot.sign.texture = _sign(spot.kind, count)
		spot.pulse = maxf(0.0, spot.pulse - delta * 3.2)
		spot.prop.rotation.z = sin(spot.pulse * 18.0) * spot.pulse * 0.15
		spot.prop.scale.y = 0.52 if count == 0 else 1.0
		spot.prop.modulate = Color("907e68") if count == 0 else Color.WHITE
		# 远离时保持木牌可读。与角色轮廓相交时让出前景，避免牌子压住斗笠和脸。
		spot.sign.position = depth_offset + Vector3(0.30 * spot.side, 0.0, 0.10) + camera_basis.z * 2.0 + camera_basis.y * (spot.lift * 0.34 - 0.15)
		var relative := foot - pos
		var behind := relative.y < 12.0 and relative.y > -32.0 and absf(relative.x) < 24.0
		var dx := absf(relative.x - spot.side * 9.6)
		var dy := relative.y + spot.lift * 10.88
		var covers := (dx < 27 and dy > -11 and dy < 77) or (dx < 40 and dy >= 32 and dy < 94)
		spot.sign.visible = spot.alpha < 0.5 and not covers
		spot.prop.alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED if behind else SpriteBase3D.ALPHA_CUT_DISCARD
		spot.prop.modulate.a = 0.42 if behind else 1.0
		spot.sign.modulate = Color.WHITE.lerp(Color("d0bb9f"), night)
		if count == 0:
			spot.sign.modulate *= Color("958d88")


func _sign(kind: String, count: int) -> Texture2D:
	var key := kind + str(count)
	if _signs.has(key):
		return _signs[key]
	var im := Image.create(15, 22, false, Image.FORMAT_RGBA8)
	var ink := Color("412517")
	im.fill_rect(Rect2i(5, 15, 5, 7), ink)
	im.fill_rect(Rect2i(6, 15, 2, 7), Color("bb7840"))
	im.fill_rect(Rect2i(1, 0, 13, 18), ink)
	im.fill_rect(Rect2i(0, 1, 15, 16), ink)
	im.fill_rect(Rect2i(1, 1, 13, 15), Color("bf7837"))
	im.fill_rect(Rect2i(2, 1, 11, 11), Color("ffe2a1"))
	im.fill_rect(Rect2i(2, 12, 11, 4), Color("623622"))
	var icon: Array = MARKS[kind]
	for y in 7:
		for x in 7:
			if int(icon[1][y]) & (64 >> x):
				im.set_pixel(x + 4, y + 3, Color(icon[0]))
	for i in 3:
		im.fill_rect(Rect2i(3 + i * 4, 13, 2, 2), Color("ffe377") if i < count else ink)
	_signs[key] = ImageTexture.create_from_image(im)
	return _signs[key]
