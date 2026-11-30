extends "res://scripts/map_scripts/map_position_create_new.gd"

## 仅供美术试玩使用；默认木生态十二房，完整预览可扩展到五生态六十房。

## 为真时在木生态路线之后加入土、水、火、金，正式地图生成不读取此参数。
@export var include_other_biomes: bool = false

func _ready() -> void:
	var route := ["ancient_tree", "spirit_bamboo_path", "deep_forest", "sea_of_flowers", "vine_swamp",
		"honey_meadow_t1", "mossy_valley_t1", "ancient_root_tunnel_t1", "bamboo_wind_path_t1", "tree_shadow_path_t1",
		"jade_abyss_exchange", "gate_of_jade_abyss"]
	var types := get_node("../MapTypes")
	if include_other_biomes:
		# 使用群系资源的正式标识，保留过渡地点的 _t1 后缀。
		for biome_name: String in ["earth", "water", "fire", "gold"]:
			var biome: Resource = load("res://resources/map/biomes_new/%s_biome.tres" % biome_name)
			for field_name: String in ["main_scenes", "special_scenes"]:
				for scene: Resource in biome.get(field_name):
					route.append(String(scene.scene_name))
	var rooms := {}
	var connections := {}
	var biomes_by_position := {}
	var path: Array[Vector2i] = []
	for column in range(route.size()):
		var id: String = route[column]
		var pos := Vector2i(0, column)
		_place_room(rooms, connections, biomes_by_position, pos, types.from_name_get_attribute(id), types.scene_biome[id])
		_append_main_room(path, connections, pos)
	_publish_layout({"rooms": rooms, "connections": connections, "biomes": biomes_by_position,
		"path": path, "branches": []})
