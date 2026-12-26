extends "res://resources/buildings/building_interaction.gd"

## 生产建筑策略。固定产品直接引用库存物品，林场与矿机只使用放置房间的真实掉落。
## 各台机器的选项与进度保存在建筑记录，房间卸载后仍可生产。

## 固定出货物品。默认空，改用现场采集标签。只在放置时锁定，不改动已放置机器。
@export var product: Resource
## 可选采集标签，wood 对应林地，stone 对应矿脉。留空时必须指定固定物品。
@export var source_tag: StringName = &""
## 每批完整交付的件数，至少 1 件。默认 2，调整后下批生效。
@export_range(1, 64, 1) var batch_size: int = 2
## 每批需要新探索的房间数，至少 1 间。默认 3，运行中修改在下一次进房生效。
@export_range(1, 100, 1) var rooms_per_batch: int = 3


## 预览时只选定候选，不修改地形和库存。
## @param field 本局服务，room 为地图坐标，point 为房间局部落点。
## @return 预览文字与按距离排序的物品路径，缺少生产条件时返回 error。
func inspect_site(field: Node, room: Vector2i, point: Vector2) -> Dictionary:
	# 路径而非 Resource 写入实例状态，使快照可安全编码。
	var choices: Array[String] = []
	if product != null:
		choices.append(product.resource_path)
	elif not source_tag.is_empty():
		choices = _local_products(field.terrain_store.GetRoomTerrainsOrEmpty(room), point)
	if choices.is_empty():
		return {"error": "本房没有可用的资源点"}
	# 首个产物决定落点预览，移动预览时可直接对准所需资源。
	var first: Resource = load(choices[0])
	return {"choices": choices, "preview": "%s ×%d · 每探索 %d 间新房送达" % [
		first.CardName, batch_size, rooms_per_batch]}


func _local_products(terrains: Dictionary, point: Vector2) -> Array[String]:
	# 同类资源只列一次。多处同类点取最近距离，避免后遍历的远点覆盖近点。
	var distances: Dictionary = {}
	for instance: RefCounted in terrains.values():
		if instance == null or instance.TerrainData == null:
			continue
		# 只接入可再生采集点，忽略交互箱、怪物或其它非采集地形。
		var gather := instance.TerrainData.InteractionBehavior as ReusableGatheringInteraction
		if gather == null or gather.GatheringTag != source_tag or gather.DropTable == null:
			continue
		# 只取资源点首项主产物，避免把后续附加掉落变为稳定产出。
		var drops: Array = gather.DropTable.Drops
		if drops.is_empty() or drops[0] == null or drops[0].Item == null:
			continue
		# 卡牌物品路径用于去重，生产和手采使用相同的物品资源。
		var path: String = drops[0].Item.resource_path
		# 预览与地形同为房间局部坐标，无需依赖当前相机。
		var distance: float = point.distance_squared_to(instance.BoardPosition)
		if not path.is_empty():
			distances[path] = minf(distance, distances.get(path, INF))
	# 按距离排序，完全等距时用路径确定稳定顺序。
	var result: Array[String] = []
	result.assign(distances.keys())
	result.sort_custom(func(a: String, b: String) -> bool:
		return distances[a] < distances[b] if distances[a] != distances[b] else a < b)
	return result


## 提交放置后记录产物。field 为本局服务，state 为建筑私有记录，site 来自现场复查。
## @return 第一批产品提示，放置本身不会赠送产品。
func on_placed(_field: Node, state: Dictionary, site: Dictionary) -> String:
	state.choices = site.choices
	state.index = 0
	state.progress = 0
	state.paused = false
	return "开始生产 · %s" % current_product(state).CardName


## @param state 当前机器的独立记录。
## @return 能否进入本次投递。装满一批后锁住，满包期间不能无限累积。
func advance(state: Dictionary) -> bool:
	if not state.has("choices") or state.get("paused", false):
		return false
	state.progress = mini(int(state.get("progress", 0)) + 1, rooms_per_batch)
	return is_due(state)


## @param state 当前记录，只读查询。
## @return 正在运行且达到一批进度时为真。
func is_due(state: Dictionary) -> bool:
	return not state.get("paused", false) and int(state.get("progress", 0)) >= rooms_per_batch


## @param state 记录中的物品路径与选中下标。
## @return 背包和手动采集共用的物品，无有效选项时为空。
func current_product(state: Dictionary) -> Resource:
	# 读回时可能经过快照序列化，索引按整数处理。
	var index := int(state.get("index", 0))
	# 坏档或无效数据不应导致送错货。
	var choices: Array = state.get("choices", [])
	if index < 0 or index >= choices.size():
		return null
	return load(choices[index]) as Resource


## @param state 正在靠近的建筑实例。
## @return 当前目标、剩余探索数和按 F 的具体效果。
func instance_prompt(state: Dictionary) -> String:
	# 只读取本台产品，不使用别处同类机器的状态。
	var selected := current_product(state)
	if selected == null:
		return "未选定产物"
	if is_due(state):
		return "%s ×%d · 等待入包" % [selected.CardName, int(state.get("remaining", batch_size))]
	# 在多产物机器上依次轮换目标，再次切换可回到原目标。
	var action := "切换产物" if state.choices.size() > 1 else "暂停生产"
	if state.paused:
		action = "恢复生产"
	return "%s · %s ×%d · 还需探索 %d 间" % [
		action, selected.CardName, batch_size, maxi(rooms_per_batch - int(state.progress), 0)]


## @param context 玩家上下文，state 为生产状态。
## @return 等待投递时禁止掉包换货，空串表示可以操作。
func get_unavailable_reason(_context: Dictionary, state: Dictionary) -> String:
	if not state.has("choices") or state.choices.is_empty():
		return "没有可用产物"
	return "背包留出空间后自动送达" if is_due(state) else ""


## @param context 玩家上下文，state 为此台机器的私有记录。
## @return 轮换产物或暂停恢复的结果。保留已探索进度，操作本身不产生货物。
func execute(context: Dictionary, state: Dictionary) -> Dictionary:
	# 防止直接调用绕开满包锁定。
	var reason := get_unavailable_reason(context, state)
	if not reason.is_empty():
		return {"success": false, "message": reason}
	if state.choices.size() == 1:
		state.paused = not state.paused
	else:
		state.index = (int(state.index) + 1) % state.choices.size()
	return {
		"success": true,
		"message": ("已暂停 · " if state.paused else "生产中 · ") + current_product(state).CardName,
	}
