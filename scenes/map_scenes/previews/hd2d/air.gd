## 五境共用的灯火、飘叶、光点和角色脚影。
extends Node3D

const LAND = preload("res://scenes/map_scenes/previews/hd2d/terrain.gd")
const GLOW := preload("res://scenes/map_scenes/previews/hd2d/glow.png")
var _rng := RandomNumberGenerator.new()
var _lanterns: Array[OmniLight3D] = []
var _halos: Array[Sprite3D] = []
var _motes: Array[Sprite3D] = []
var _seeds: Array[Vector3] = []
var _leaves: Array[MeshInstance3D] = []
var _leaf_mat: Array[StandardMaterial3D] = []
var _shadow: Sprite3D
var _poles: Array[Node3D] = []
var _grounded: Array[bool] = []
var _posts: Array[Node3D] = []
const SITES := [Vector2(562,551),Vector2(685,631),Vector2(355,275),Vector2(509,293),Vector2(860,390),Vector2(209,413),Vector2(749,189),Vector2(562,130)]


func _ready() -> void:
	_rng.seed = 9897
	for color in ["f2ad46","ce6f2c","a8bf4d","f8db71"]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(color)
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_leaf_mat.append(material)
	for k in 33:
		var leaf := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(_rng.randf_range(.115,.235),.068)
		leaf.mesh = mesh
		leaf.material_override = _leaf_mat[k%4]
		leaf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(leaf)
		_leaves.append(leaf)
	for k in 76:
		var p := Vector3(_rng.randf_range(-14,14),_rng.randf_range(.2,3.6),_rng.randf_range(-10,10))
		_seeds.append(p)
		_motes.append(_glow(p,0.011))
	for p in SITES:
		_lamp(LAND.site(p))
	_shadow = Sprite3D.new()
	_shadow.texture = GLOW
	_shadow.pixel_size = 0.044
	_shadow.rotation.x = -PI/2
	_shadow.scale.y = 0.64
	_shadow.modulate = Color(0.035,0.04,0.08,0.95)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)


func _glow(p: Vector3, size: float) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = GLOW
	s.pixel_size = size
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.position = p
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.render_priority = 2
	add_child(s)
	return s


func _lamp(p: Vector3) -> void:
	var pole := Node3D.new()
	add_child(pole)
	_poles.append(pole)
	var light := OmniLight3D.new()
	light.position = p+Vector3.UP*1.7
	light.light_color = Color("ffac53")
	light.omni_range = 5.7
	light.omni_attenuation = 1.22
	pole.add_child(light)
	_lanterns.append(light)
	var glow := _glow(light.position,0.079)
	glow.reparent(pole, false)
	_halos.append(glow)
	var post := Node3D.new()
	pole.add_child(post)
	_posts.append(post)
	for n in 5:
		var model := MeshInstance3D.new()
		var block := BoxMesh.new()
		var size: Vector3 = [Vector3(.12,1.54,.12),Vector3(.43,.11,.43),Vector3(.33,.46,.33),Vector3(.52,.10,.52),Vector3(.22,.12,.22)][n]
		var y: float = [0.77,1.42,1.7,1.98,2.08][n]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("553025") if n!=2 else Color("ffdc80")
		if n==2:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		model.mesh = block
		block.size = size
		model.material_override = mat
		model.position = p+Vector3.UP*y
		post.add_child(model)


## 参数为玩家本次进入的房间和生态标识。灯火只落在实地，返回值为空。
func follow_room(room: Node2D, biome: String) -> void:
	position = LAND.site(room.global_position) - LAND.site(Vector2.ZERO)
	var tiles := room.get_node("MapContainer/Ground/TileMapLayer") as TileMapLayer
	_grounded.clear()
	for i in _poles.size():
		_grounded.append(tiles.get_cell_source_id(tiles.local_to_map(SITES[i])) >= 0)
	for leaf in _leaves:
		leaf.visible = biome == "wood" or biome == "fire"


## t 为未暂停的秒数，night 为夜色强度，foot 为角色双脚的模型位置，无返回值。
func animate(t: float, night: float, foot: Vector3) -> void:
	_shadow.global_position = foot + Vector3.UP*0.023
	for i in _lanterns.size():
		# 木柱是装饰，不应遮住恰好从它后方经过的角色，光源仍然照亮脚下。
		var relative := to_local(foot) - LAND.site(SITES[i])
		var overlaps := absf(relative.x) < 0.86 and relative.z > -2.0 and relative.z < 0.42
		_poles[i].visible = _grounded[i]
		_posts[i].visible = not overlaps
		_halos[i].visible = not overlaps
		var pulse := 1.0+sin(t*4.9+i)*.04+sin(t*8.2+i)*.03
		_lanterns[i].light_energy = (0.14+night*3.2)*pulse
		_halos[i].modulate = Color(1.0,0.58,0.13,(0.35+night*.55)*pulse)
	for i in _motes.size():
		var pulse := (1+sin(t*1.86+i*9.2))*.5
		_motes[i].position = _seeds[i]+Vector3(sin(t*.48+i),pulse*.74,cos(t*.72+i)*.62)
		_motes[i].modulate = Color(1,0.97,0.45).lerp(Color(0.41,1.0,0.81),night*float(i%2))
		_motes[i].modulate.a = (0.21+0.74*night)*pulse
		_motes[i].pixel_size = .006+night*.011
	for i in _leaves.size():
		var p := _seeds[i]
		var k := t+float(i)*5.2
		var h := fposmod(p.y-k*0.66,6.8)
		_leaves[i].position = Vector3(p.x+sin(k)*0.4+(6.8-h)*0.37,h,p.z+sin(k*.55))
		_leaves[i].rotation = Vector3(k, k*.64, k*.43)
