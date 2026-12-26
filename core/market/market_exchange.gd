extends Node
## 局内集市。地图只决定能在哪换、能换什么，次数由本局节点持有。
## 与生产共用消耗后容量模拟及扣发顺序，不向角色配方簿加入临时配方。

## 当前房间或剩余次数发生变化时通知 HUD，不携带旧房间的引用。
signal market_changed

## 货单脚本限定配置类型，避免把其他商店的商品当作本境材料。
const STOCK = preload("res://resources/market/market_stock.gd")
## 使用现有合成服务和临时配方，支持交出最后一组材料腾格。
const SERVICE = preload("res://core/crafting/crafting_service.gd")
## 只构造本次交易使用的配方，不修改资源文件。
const RECIPE = preload("res://resources/recipe/crafting_recipe.gd")
## 一次交易仅接受一种原料。
const INGREDIENT = preload("res://resources/recipe/crafting_ingredient.gd")

## 正式世界模型，未绑定时关闭集市，开局前配置。
@export var model: Node
## 玩家随身背包，未绑定时禁止交易，开局前配置。
@export var inventory: Node
## 各境货单，默认无集市，开局前按行进顺序配置。
@export var stocks: Array[STOCK] = []
## 每次换一份原料所需的同种材料数，至少 1，默认 3，下一次交易重新检查。
@export_range(1, 64) var price: int = 3
## 每座集市本局最多成交次数，至少 1，默认 3，重访不重置，修改后重新开局。
@export_range(1, 99) var trade_limit: int = 3

## 当前所在集市的货单，非集市房间为 null。
var current: STOCK
## 实际踏入过的区域，初始为空，瞭望塔揭示的未到达房间不登记。
var _visited: Dictionary = {}
## 按集市场景路径累计本局成功交易次数，默认为零，离开场景树后随本局释放。
var _used: Dictionary = {}
## 仅在扣料到收货之间为真，防止背包变更回调重入交易。
var _busy: bool = false
## 每个集市管理节点独享服务，避免其他合成覆盖本次错误码。
var _crafting := SERVICE.new()


func _ready() -> void:
	if model != null:
		model.current_room_changed.connect(_enter_room)
		# 地图模型与主场景的子树初始化先后独立，等正式出生位置写入后再认定首境。
		call_deferred("_initialize_route")


func _exit_tree() -> void:
	if is_instance_valid(model) and model.current_room_changed.is_connected(_enter_room):
		model.current_room_changed.disconnect(_enter_room)


func _initialize_route() -> void:
	if not is_inside_tree() or not is_instance_valid(model):
		return
	for position: Vector2i in model.get_discovered_positions():
		_record_visit(str(model.map_road_in_map.get(position, "")))
	_enter_room(model.current_position)


func _record_visit(path: String) -> void:
	for stock: STOCK in stocks:
		if stock != null and not stock.region_dir.is_empty() and path.begins_with(stock.region_dir):
			_visited[stock] = true
			return


func _enter_room(position: Vector2i) -> void:
	# 从模型取真实路径，不用房间编号推断进度，随机起点和支线同样适用。
	var path: String = str(model.map_road_in_map.get(position, ""))
	_record_visit(path)
	current = null
	for stock: STOCK in stocks:
		if stock != null and not path.is_empty() and stock.market_scene == path:
			current = stock
			break
	market_changed.emit()


## 参数为区域货单，返回本局是否已亲自到过该区域。
func has_visited(stock: STOCK) -> bool:
	return _visited.has(stock)


## 无参数，返回本座剩余次数；非集市房间返回零。
func remaining() -> int:
	return maxi(0, trade_limit - int(_used.get(current.market_scene, 0))) if current != null else 0


## 参数为货单内的材料，返回随身背包总数量，无背包或未选择时返回零。
func count(item: Resource) -> int:
	return inventory.ItemCnt(item) if is_instance_valid(inventory) and item != null else 0


## 参数为交出和换入的材料，返回不能成交的原因，空串表示可以兑换。预览不扣物品。
func block_reason(payment: Resource, wanted: Resource) -> String:
	if _busy or current == null or not is_instance_valid(inventory):
		return "集市暂不可用"
	if remaining() == 0:
		return "本座集市已售罄"
	# 展示原料选择错误优先于缺料和缺格，失败时不向合成服务提交无效兑换。
	var selection_error := _selection_error(payment, wanted)
	if not selection_error.is_empty():
		return selection_error
	if count(payment) < price:
		return "还缺 %d 份%s" % [price - count(payment), payment.CardName]
	if not _crafting.CanCraft(inventory, _recipe(payment, wanted)):
		return "背包空间不足"
	return ""


## 检查当前货单与足迹，仅对已开放且尚有额度的集市调用。
func _selection_error(payment: Resource, wanted: Resource) -> String:
	if payment == null or wanted == null:
		return "请选择两种材料"
	if not current.materials.has(payment):
		return "只能交出本境材料"
	if payment == wanted:
		return "请选择不同材料"
	if not _can_receive(wanted):
		return "尚未到达该区域"
	return ""


func _can_receive(item: Resource) -> bool:
	for stock: STOCK in stocks:
		if stock != null and has_visited(stock) and stock.materials.has(item):
			return true
	return false


func _recipe(payment: Resource, wanted: Resource) -> Resource:
	# 配方仅在预检和成交时生成，不可从合成界面绕开次数限制。
	var ingredient := INGREDIENT.new()
	ingredient.RequiredItem = payment
	ingredient.Amount = price
	# 保持输出为一份，原材料堆叠由背包服务处理。
	var recipe := RECIPE.new()
	recipe.Inputs.append(ingredient)
	recipe.OutputItem = wanted
	return recipe


## 参数为交出和换入的材料。按最新库存与区域再次校验，返回是否成功，仅成功扣一次额度。
func try_exchange(payment: Resource, wanted: Resource) -> bool:
	if not block_reason(payment, wanted).is_empty():
		return false
	# 先锁定实际成交的集市，即使背包监听器刷新世界也不会误扣另一座。
	var key: String = current.market_scene
	_busy = true
	# 确认时再次执行背包模拟，保证退回旧界面或腾格失败不会触发扣料。
	var completed: bool = _crafting.TryCraft(inventory, _recipe(payment, wanted))
	if completed:
		_used[key] = int(_used.get(key, 0)) + 1
	_busy = false
	if completed:
		market_changed.emit()
	return completed
