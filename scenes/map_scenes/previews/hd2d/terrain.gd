## 五境房间的地势、岩壁和木栈桥。沿用正式瓦片的边缘和世界坐标。
extends Node3D

const FLOOR := preload("res://scenes/map_scenes/previews/hd2d/grove.png")
const SEA := preload("res://scenes/map_scenes/previews/hd2d/water.gdshader")
const JOB = preload("res://scenes/map_scenes/hd2d/ground_job.gd")
const UNIT := JOB.UNIT
const PITCH := JOB.PITCH
const SEA_LEVEL := -1.55
const BRIDGE := JOB.BRIDGE
var water: ShaderMaterial
var _grove := false
var _materials := {}
var _stone_batches := {}
var _rng := RandomNumberGenerator.new()
var _creek := {}
var _cascade := ShaderMaterial.new()


## 参数为世界或房间的二维像素坐标，返回对应的三维地表点。
static func site(p: Vector2) -> Vector3:
	return JOB.site(p)


## 参数为源房间、生态、共享水材质和图集缓存。同步布置碰撞，返回只含地形数据的任务。
func capture(room: Node2D, biome: String, sea: ShaderMaterial, atlases: Dictionary) -> RefCounted:
	water = sea
	_grove = room.scene_file_path.get_file() == "ancient_tree.tscn"
	var job := JOB.new()
	if _grove:
		for cell in room.get_node("MapContainer/Ground/TileMapLayer").get_used_cells():
			if _stream_cell(cell):
				_creek[cell] = true
	reconnect_room(room)
	job.capture(room, biome, FLOOR.get_image() if _grove else null, _creek, atlases)
	return job


## 参数为重新挂载的二维房间，无返回值。碰撞只属于本次房间实例，不随静态网格缓存。
func reconnect_room(room: Node2D) -> void:
	if _grove and not room.has_node("StreamBanks"):
		_stream_banks(room)


## 参数为已完成的地形任务，返回值为空。只在主线程上传网格和创建渲染节点。
func display(job: RefCounted) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("e0e1d4")
	mat.albedo_texture = ImageTexture.create_from_image(job.image)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var paint := _paint()
	var labels := ["Meadow", "CutStone", "Grass"]
	for i in 3:
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, job.surfaces[i])
		var model := MeshInstance3D.new()
		model.name = labels[i]
		model.mesh = mesh
		model.material_override = mat if i == 0 else paint
		add_child(model)
	if _grove:
		_rng.seed = 71421
		_stream_water(job._ground)
		_crossing()
	_stone_batches = job.stones
	_batch_stones()
	_stone_batches = {}


func _stream_water(ground: Dictionary) -> void:
	var creek := SurfaceTool.new()
	creek.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell: Vector2i in _creek:
		var start := Vector2(cell)*16.0
		for v: Vector2 in [Vector2.ZERO, Vector2(16,0), Vector2(16,16), Vector2.ZERO, Vector2(16,16), Vector2(0,16)]:
			creek.set_normal(Vector3.UP)
			creek.add_vertex(site(start+v)+Vector3.DOWN*0.19)
		for dir: Vector2i in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			if ground.has(cell+dir) and _rng.randf() < 0.85:
				var p := site(start+Vector2(8,8)+Vector2(dir)*7.0)
				var extent := _rng.randf_range(0.12,0.32)
				_block(p+Vector3.DOWN*.12,Vector3(extent,.24,extent),Color("71827b"))
	_commit(creek,water,"Stream")
	var fall := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(1.52,1.48)
	fall.mesh = sheet
	fall.position = site(Vector2(744,640))+Vector3(0,-.91,.008)
	_cascade.shader = preload("res://scenes/map_scenes/previews/hd2d/cascade.gdshader")
	fall.material_override = _cascade
	add_child(fall)


func _paint() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	return mat


func _commit(st: SurfaceTool, mat: Material, label: String) -> void:
	var model := MeshInstance3D.new()
	model.name = label
	model.mesh = st.commit()
	model.material_override = mat
	add_child(model)


## 参数为中心、完整尺寸和颜色，返回创建的像素块。重复材质按颜色共享。
func _block(center: Vector3,extent: Vector3,ink: Color) -> MeshInstance3D:
	if not _materials.has(ink):
		var material := StandardMaterial3D.new()
		material.albedo_color = ink
		material.roughness = 1.0
		_materials[ink] = material
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = extent
	box.mesh = mesh
	box.material_override = _materials[ink]
	box.position = center
	add_child(box)
	return box


func _crossing() -> void:
	# 栈桥跨过南侧溪沟。以既有道路中线为准，前后两端仍落在可走瓦片上。
	for i in 12:
		var z := BRIDGE.position.y + 4.0 + i * 8.0
		var p := site(Vector2(BRIDGE.get_center().x, z))
		_block(p+Vector3.UP*0.085,Vector3(2.5,0.17,0.315),Color("be7942") if i%3 else Color("935331"))
		for sign_x: float in [-1.0,1.0]:
			var edge := p+Vector3(sign_x*1.16,0,0)
			_block(edge+Vector3.UP*0.18,Vector3(0.075,0.025,0.079),Color("57352d"))
			if i%4==0 or i==11:
				_block(edge+Vector3.DOWN*0.42,Vector3(0.18,2.74,0.18),Color("70402b"))
				_block(edge+Vector3.UP*0.94,Vector3(0.24,0.09,0.24),Color("e0a867"))
	for sign_x: float in [-1.0,1.0]:
		_block(site(BRIDGE.get_center())+Vector3(sign_x*1.16,0.66,0),Vector3(0.09,0.12,4.04),Color("99582f"))


func _batch_stones() -> void:
	# 同色岩脚合批，环岛的数百个岩块只发起两批绘制。
	for tint: Color in _stone_batches:
		var stones: Array = _stone_batches[tint]
		var mesh := BoxMesh.new()
		var mat := StandardMaterial3D.new()
		mat.albedo_color = tint
		mesh.material = mat
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = mesh
		batch.instance_count = stones.size()
		for i in stones.size():
			batch.set_instance_transform(i,stones[i])
		var model := MultiMeshInstance3D.new()
		model.multimesh = batch
		add_child(model)


func _stream_cell(cell: Vector2i) -> bool:
	# 源头留在纤维采集带以东，沿着路面穿过栈桥，再从南岸落入外海。
	if cell.x == 35:
		return cell.y == 37
	if cell.x>=36 and cell.x<=41:
		return cell.y in [36,37]
	if cell.x>=42 and cell.x<=43:
		return cell.y in [35,36,37]
	if cell.x in [44,45]:
		return cell.y in [35,36,37,38] or (cell.x==45 and cell.y==39)
	return cell.x in [46,47] and cell.y in [37,38,39]


func _stream_banks(room: Node2D) -> void:
	# 渲染、边缘碰撞和桥面使用同一格集合。桥面横跨第 36～40 列，行走时不换控制器。
	var body := StaticBody2D.new()
	body.name = "StreamBanks"
	body.collision_layer = 32
	body.collision_mask = 16
	for cell: Vector2i in _creek:
		var center := Vector2(cell) * 16.0 + Vector2(8, 8)
		if not BRIDGE.has_point(center):
			_add_barrier(body, center, Vector2(16, 16))
	# 栏杆比桥面各缩进约三像素，留出南北两个入口，避免角色从侧面穿过木栏。
	for side: float in [-1.0, 1.0]:
		_add_barrier(body, BRIDGE.get_center() + Vector2(37 * side, 0), Vector2(4, 92))
	room.add_child(body)


func _add_barrier(body: StaticBody2D, center: Vector2, extent: Vector2) -> void:
	var box := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = extent
	box.shape = shape
	box.position = center
	body.add_child(box)


## 参数为活动秒数和夜色强度，无返回值。公共海面由世界节点统一更新时间。
func animate(seconds: float, night: float) -> void:
	if _grove:
		_cascade.set_shader_parameter("clock", seconds)
		_cascade.set_shader_parameter("night", night)
