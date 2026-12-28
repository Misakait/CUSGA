## 仅为独立试玩发布一间封闭房间，四向边界继续使用正式地图的开关和碰撞。
extends "res://scripts/map_scripts/map_position_create_new.gd"

func _ready() -> void:
	var types := get_node("../MapTypes")
	var rooms := {}
	var connections := {}
	var biomes := {}
	var path: Array[Vector2i] = [Vector2i.ZERO]
	_place_room(rooms, connections, biomes, Vector2i.ZERO, types.from_name_get_attribute("ancient_tree"), "wood")
	_publish_layout({"rooms": rooms, "connections": connections, "biomes": biomes, "path": path, "branches": []})
