extends "res://resources/buildings/building_interaction.gd"

## 瞭望塔只揭示地名与各岛保证资源，不创建采集点，不改变进房状态和世界时间。

## 地形资料目录，房间可能同时引用图集、脚本等资源，侦察只读取地形配置。
const TERRAIN_ROOT := "res://resources/content/terrain/"

## 从所在列向右观察的主路房间数，默认 3。修改只影响之后的放置。
@export_range(1, 10, 1) var forward_rooms: int = 3


## @param field 为当前局服务，room 为主路或支路坐标，point 为落点。
## @return 实际可侦察的新地点，已知地点不占用新的建筑牌。
func inspect_site(field: Node, room: Vector2i, _point: Vector2) -> Dictionary:
	# 地图按行列存储，横向主路行由出生点决定，不能把支路所在行当作主路。
	var model: Node = field.model
	# 同一主路列有至多两个直接相连的支路，按真实桥接关系查找。
	var previous := Vector2i(model.start_position.x, room.y)
	# 无法通往的岛屿与已经掌握的资料都排除。
	var targets: Array[Vector2i] = []
	for step in forward_rooms:
		# 第二轴才是横向的列，不能直接使用世界空间中的 Vector2i.RIGHT。
		var main := previous + Vector2i(0, 1)
		if not model.are_rooms_connected(previous, main):
			break
		for candidate: Vector2i in [main, main + Vector2i(-1, 0), main + Vector2i(1, 0)]:
			if candidate != main and not model.are_rooms_connected(main, candidate):
				continue
			if not model.is_room_discovered(candidate) and not model.is_room_scouted(candidate):
				targets.append(candidate)
		previous = main
	if targets.is_empty():
		return {"error": "前方已无未知地点"}
	return {"positions": targets, "preview": "将揭示前方 %d 处地点和资源" % targets.size()}


## @param field 为本局服务，state 记录本塔揭示数，site 是确认时的坐标集合。
## @return 成功揭示的数量。只读房间配置，绝不调用进入房间或预生成物资的方法。
func on_placed(field: Node, state: Dictionary, site: Dictionary) -> String:
	state.revealed = 0
	for pos: Vector2i in site.positions:
		# 读真实场景路径，不提前把整张远房地图加载进当前的流式窗口。
		var path := String(field.model.map_road_in_map.get(pos, ""))
		if field.model.scout_room(pos, _guaranteed_cards(path)):
			state.revealed += 1
	return "瞭望 · 揭示 %d 处地点" % state.revealed


func _guaranteed_cards(scene_path: String) -> Array[Resource]:
	# 无布局的兼容地图仍能显示地名，不虚构可采物资。
	var cards: Array[Resource] = []
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return cards
	# 直接读取房间引用的布局，避免与邻房后台预载争用 PackedScene。
	# 依赖项可能是路径本身，也可能包含 UID 和类型，末段才是源路径。
	for dependency: String in ResourceLoader.get_dependencies(scene_path):
		# 以房间真实引用为准，转场别名也能取得对应配置。
		var path: String = dependency.split("::")[-1]
		if not path.begins_with(TERRAIN_ROOT):
			continue
		# 未探索房间不显示随机补充数量、位置、余量或冷却。
		var profile := load(path) as RoomTerrainProfile
		if profile == null:
			continue
		for entry in profile.GuaranteedEntries:
			if entry != null and entry.TerrainData != null and not cards.has(entry.TerrainData):
				cards.append(entry.TerrainData)
		break
	return cards


## @param state 为此塔的历史侦察结果。@return 附近交互提示。
func instance_prompt(state: Dictionary) -> String:
	return "查看舆图 · 已揭示 %d 处" % int(state.get("revealed", 0))


## @param context 当前交互服务，state 为此塔记录。@return 大地图不可用时的原因。
func get_unavailable_reason(context: Dictionary, _state: Dictionary) -> String:
	if not is_instance_valid(context.get("field")) or not is_instance_valid(context.field.atlas):
		return "当前无法查看舆图"
	return ""


## @param context 当前交互服务，state 为本塔记录。@return 打开舆图的结果，不会重复揭示。
func execute(context: Dictionary, state: Dictionary) -> Dictionary:
	# 沿用大地图自己的暂停所有权，关闭时不会误解除其他模态界面。
	var reason := get_unavailable_reason(context, state)
	if not reason.is_empty():
		return {"success": false, "message": reason}
	context.field.atlas.show_lookout(forward_rooms)
	return {"success": true, "message": ""}
