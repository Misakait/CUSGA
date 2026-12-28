## 每个房间独占一份地形数据。主线程收集瓦片，后台只处理像素和顶点，不接触场景树。
extends RefCounted

const UNIT := 1.0 / 32.0
const PITCH := 48.0
const BRIDGE := Rect2(576, 544, 80, 96)
const PALETTES := {
	"wood": ["659445","885d39","67462f","514039","383646","284854","6f9d42","c6d852"],
	"earth": ["c59257","b17545","945737","714636","583941","323947","b57336","e4bf66"],
	"water": ["6fbcaf","517f97","3b617c","315075","344467","283753","4f9c9c","9fe7bd"],
	"fire": ["7c4546","aa5042","6d3943","543444","382d41","242438","863338","ee8634"],
	"gold": ["aa8c52","856246","5e5651","434652","323749","293844","b68b43","fcce74"],
}
var _layers: Array[Dictionary] = []
var _roads := {}
var _base: Image
var _palette: Array
var _ground := {}
var _bridge_cells := {}
var _rng := RandomNumberGenerator.new()
var _cliff := SurfaceTool.new()
var _grass := SurfaceTool.new()
var _floor := SurfaceTool.new()
var stones := {}
var image: Image
var surfaces: Array[Array] = []


## 将二维逻辑位置转成三维地面点。参数为房间局部像素坐标，返回米制模型坐标。
static func site(p: Vector2) -> Vector3:
	# 用纵深抵消俯视角带来的压缩，保证正交镜头下屏幕卡牌和二维拾取位置重合。
	return Vector3((p.x-640.0)*UNIT, 0.0, (p.y-360.0)*UNIT/sin(deg_to_rad(PITCH)))


## 参数为原房间、生态名、可选的古树底图、溪沟格和当前探索共享的只读图集。无返回值。
func capture(room: Node2D, biome: String, base: Image, creek: Dictionary, atlases: Dictionary) -> void:
	_base = base
	_palette = PALETTES[biome]
	var container := room.get_node("MapContainer")
	var ground := container.get_node("Ground/TileMapLayer") as TileMapLayer
	var road := container.get_node("Ground/TileMapLayer2") as TileMapLayer
	for cell in ground.get_used_cells():
		if not creek.has(cell):
			_ground[cell] = true
	for cell in road.get_used_cells():
		if road.get_cell_atlas_coords(cell).y < 16:
			_roads[cell] = true
	if base == null:
		_read_layer(ground, atlases)
		_read_layer(road, atlases)
		var basin := container.get_node_or_null("Ground/WaterBasin") as TileMapLayer
		if basin != null:
			_read_layer(basin, atlases)
			for cell in basin.get_used_cells():
				_ground[cell] = true
				_roads[cell] = true
		_read_layer(container.get_node("Boundary/TileMapLayer"), atlases)
		for layer in ["TerrainTone", "PathMarks", "SurfaceDetail"]:
			_read_layer(container.get_node("PixelScenery/" + layer), atlases)
	for bridge: TileMapLayer in container.get_node("BridgeContainer").get_children():
		if bridge.visible:
			var planks := bridge.get_node("Planks") as TileMapLayer
			_read_layer(planks, atlases)
			for cell in planks.get_used_cells():
				_ground[cell] = true
				_bridge_cells[cell] = true
	for wall: TileMapLayer in container.get_node("BridgeWithBoundary").get_children():
		if wall.visible:
			_read_layer(wall.get_node("EndCap"), atlases)


func _read_layer(layer: TileMapLayer, atlases: Dictionary) -> void:
	var cells := layer.get_used_cells()
	if cells.is_empty() or not layer.visible:
		return
	var source := layer.tile_set.get_source(layer.get_cell_source_id(cells[0])) as TileSetAtlasSource
	var texture := source.texture
	if not atlases.has(texture):
		var raster := texture.get_image()
		if raster.is_compressed():
			raster.decompress()
		raster.convert(Image.FORMAT_RGBA8)
		atlases[texture] = raster
	var coords: Array[Vector2i] = []
	coords.resize(cells.size())
	for i in cells.size():
		coords[i] = layer.get_cell_atlas_coords(cells[i])
	_layers.append({"cells": cells, "coords": coords, "raster": atlases[texture],
		"tile": source.texture_region_size, "factor": int(layer.scale.x)})


## 不接收参数，无返回值。任务完成后由主线程读取 image、surfaces 和 stones。
func prepare() -> void:
	_rng.seed = 71421
	if _base != null:
		image = _base
		image.convert(Image.FORMAT_RGBA8)
	else:
		image = Image.create(1280, 720, false, Image.FORMAT_RGBA8)
	for layer in _layers:
		var raster: Image = layer.raster
		var factor: int = layer.factor
		var tile: Vector2i = layer.tile * factor
		if factor != 1:
			# 先裁再放大，避免为少量双倍细节把整个图集放大四倍。
			var pieces := {}
			for i in layer.cells.size():
				var at: Vector2i = layer.coords[i]
				if not pieces.has(at):
					var patch := raster.get_region(Rect2i(at * layer.tile, layer.tile))
					patch.resize(tile.x, tile.y, Image.INTERPOLATE_NEAREST)
					pieces[at] = patch
				image.blend_rect(pieces[at], Rect2i(Vector2i.ZERO, tile), layer.cells[i] * tile)
		else:
			for i in layer.cells.size():
				image.blend_rect(raster, Rect2i(layer.coords[i] * tile, tile), layer.cells[i] * tile)
	_layers.clear()
	_floor.begin(Mesh.PRIMITIVE_TRIANGLES)
	_cliff.begin(Mesh.PRIMITIVE_TRIANGLES)
	_grass.begin(Mesh.PRIMITIVE_TRIANGLES)
	for cell: Vector2i in _ground:
		var p := Vector2(cell) * 16.0
		# 同一行连续的实地共用一对三角形，凹岸、洞口和桥侧仍逐格描边。
		if not _ground.has(cell + Vector2i.LEFT):
			var end := cell + Vector2i.RIGHT
			while _ground.has(end):
				end.x += 1
			var right := Vector2(end) * 16.0
			for point: Vector2 in [p, right, right+Vector2(0,16), p, right+Vector2(0,16), p+Vector2(0,16)]:
				_floor.set_normal(Vector3.UP)
				_floor.set_uv(point / Vector2(1280,720))
				_floor.add_vertex(site(point))
		var corners := [p,p+Vector2(16,0),p+Vector2(16,16),p+Vector2(0,16)]
		for i in 4:
			var direction: Vector2i = [Vector2i.UP,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT][i]
			if not _ground.has(cell+direction):
				_banks(site(corners[i]),site(corners[(i+1)%4]))
		if not _bridge_cells.has(cell) and not _roads.has(cell) and _rng.randf()<0.48:
			_clump(site(p+Vector2(8,8)), _rng.randf_range(0.08,0.27))
	for builder: SurfaceTool in [_floor, _cliff, _grass]:
		surfaces.append(builder.commit_to_arrays())
		builder.clear()


func _quad(st: SurfaceTool, a: Vector3,b: Vector3,c: Vector3,d: Vector3,color: Color) -> void:
	var normal := (b-a).cross(c-a).normalized()
	for v: Vector3 in [a,b,c,a,c,d]:
		st.set_normal(normal)
		st.set_color(color)
		st.add_vertex(v)


func _banks(a: Vector3,b: Vector3) -> void:
	# 各相邻段在相同顶点取相同的沉积层高度，避免透出水面。
	var colors := _palette
	var depth: Array[float] = [0.0,-0.11,-0.31,-0.68,-1.09,-1.44,-1.85]
	for i in 6:
		var wa := sin(a.x*2.8+a.z)*0.085
		var wb := sin(b.x*2.8+b.z)*0.085
		var from_a := a+Vector3.UP*(depth[i]+(wa if i>0 else 0.0))
		var from_b := b+Vector3.UP*(depth[i]+(wb if i>0 else 0.0))
		var to_a := a+Vector3.UP*(depth[i+1]+wa)
		var to_b := b+Vector3.UP*(depth[i+1]+wb)
		_quad(_cliff,from_a,from_b,to_b,to_a,Color(colors[i])*_rng.randf_range(0.85,1.1))
	if _rng.randf()<0.72:
		var center := (a+b)*0.5
		var h := _rng.randf_range(0.35,1.19)
		var tint := Color("574447") if h>0.74 else Color("42414a")
		if not stones.has(tint):
			stones[tint] = []
		stones[tint].append(Transform3D(Basis.from_scale(Vector3(0.54,h,0.55)),center+Vector3.DOWN*(1.68-h*0.5)))
	if _rng.randf()<0.55:
		_clump((a+b)*0.5,0.28)


func _clump(p: Vector3, height: float) -> void:
	for i in 6:
		var v := p+Vector3(_rng.randf_range(-0.2,0.2),0,_rng.randf_range(-0.17,0.17))
		var lean := _rng.randf_range(-0.09,0.09)
		var tip := v+Vector3(lean,height*_rng.randf_range(0.57,1.2),0)
		var ink := Color(_palette[6]).lerp(Color(_palette[7]),_rng.randf())
		_quad(_grass,v,v+Vector3.RIGHT*0.06,tip+Vector3.RIGHT*0.023,tip,ink)
