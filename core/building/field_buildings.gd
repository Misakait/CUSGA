extends Node

## 一局中的远征建筑调度。地面节点可以随房间卸载，进度和目标只跟随仓库记录。
## 只有第一次进入房间才推进生产，地图侦察、重复过桥、过夜和战斗进出都不计数。

## 生产策略类型，避免给工位和其它即时建筑平白增加计时逻辑。
const PRODUCTION := preload("res://resources/buildings/production_interaction.gd")
## 沿用刻印的当前生态判定，避免把敌方的战斗五行误当作地图。
const BIOME_POOL := preload("res://core/imprint/biome_card_pool.gd")

## 地图的探索真值，场景绑定后在进入树时订阅，运行中不要换节点。
@export var model: Node
## 只读地形仓库，用于确定放置点附近实际存在的木材和矿物。每次预览重新读取。
@export var terrain_store: Node
## 本局建筑记录，按实际存留的建筑发货。每次探索或补发读取。
@export var building_store: Node
## 正式随身背包，进入场景时连接腾出空间的通知。不会写入局外仓库。
@export var inventory: Node
## 世界协调器提供过场门禁与挑战战斗入口。随 Main 初始化绑定。
@export var coordinator: Node
## 取当前生态精英名单的遭遇管理器，平常不加载精英技能。
@export var encounters: Node
## T 键使用的同一个大地图，便于在塔下直接查阅。
@export var atlas: CanvasLayer
## 到货提示跟随当前玩家，不依赖已卸载的生产房间。可留空以关闭飘字。
@export var player_body: Node2D

## 是否还有放不下的一批；只有存在积压时才需要响应腾空背包。
var _waiting: bool = false
## 锁定同一批入库。背包写入会同步广播变化，不能在回调内再次入库。
var _delivering: bool = false
## 以资源路径为键缓存本局实际选中过的精英，复用预告和开战的同一份只读配置。
var _elites: Dictionary = {}


## 无参数，返回当前生态可供试锋鼓选择的路径，不读取技能、行为或掉落。
func local_elites() -> PackedStringArray:
	# 首印与采集使用同一套地图生态标识，支路和过渡房也适用。
	var tag := StringName(BIOME_POOL.current_biome(model) + "_encounter")
	# 空池的自定义地图禁用这张建筑牌，避免扣除后无法挑战。
	var bestiary: Resource = encounters.bestiary
	return bestiary.elite_paths(tag) if bestiary != null else PackedStringArray()


## 确认放置与实际开战时校验同一位精英。
## @param path 候选或建筑记录中的资源路径。@return 本境有效精英，缺失或档位错误时为空。
func resolve_elite(path: String) -> Resource:
	if not local_elites().has(path):
		return null
	if not _elites.has(path):
		# 只解析实际抽中的对手，优先按怪物实际档位验证索引，配置异常时不扣牌。
		var monster: Resource = encounters.bestiary.pick_specific(path)
		if monster == null or monster.encounter_rank != 1 or monster.drop_pool == null:
			return null
		_elites[path] = monster
	return _elites[path]


## 订阅本局的房间与背包，无参数，无返回值。
func _ready() -> void:
	set_process(false)
	model.connect(&"room_discovered", _advance)
	inventory.connect(&"InventoryChanged", _retry)


## 清理非子节点信号，确保切到下一局不会重复发货。无参数，无返回值。
func _exit_tree() -> void:
	if is_instance_valid(model) and model.is_connected(&"room_discovered", _advance):
		model.disconnect(&"room_discovered", _advance)
	if is_instance_valid(inventory) and inventory.is_connected(&"InventoryChanged", _retry):
		inventory.disconnect(&"InventoryChanged", _retry)


func _advance(_position: Vector2i) -> void:
	# Model 先广播新房间，再移交相机。下一帧才投递，提示能跟上玩家。
	for record: Dictionary in building_store.get_all_buildings():
		# 生产实例的进度与产物从不存放在共享策略上。
		var production := record.data.Interaction as PRODUCTION
		if production != null and production.advance(record.state):
			set_process(true)


func _retry() -> void:
	# 不在制作扣材料或背包整理的中间状态插入货物。
	if _waiting and not _delivering:
		set_process(true)


func _process(_delta: float) -> void:
	if not coordinator.CanUseWorld():
		return
	set_process(false)
	_deliver()


func _deliver() -> void:
	_delivering = true
	# 保留上次积压状态，持续满包时每次整理或换房都无需再弹相同提示。
	var already_waiting := _waiting
	_waiting = false
	# 同名材料合并显示一次，避免多台设备同时完成时重叠刷屏。
	var received: Dictionary = {}
	# 只有实际入包的数量计入本局收集统计，自动生产不获得轮回资格。
	var settlement := get_node_or_null(^"/root/SettlementManager")
	for record: Dictionary in building_store.get_all_buildings():
		# 拆掉的设备不再存在于仓库，不能用上帧的引用续发。
		var production := record.data.Interaction as PRODUCTION
		if production == null or not production.is_due(record.state):
			continue
		# 待发产品保留首次选定的真实物品身份，便于和采集品合并。
		var item: Resource = production.current_product(record.state)
		if item == null:
			continue
		# 放不下一整批就暂停，不扣进度也不继续积攒第二批。
		var amount: int = record.state.get("remaining", production.batch_size)
		if not inventory.CanAddItem(item, amount):
			_waiting = true
			continue
		# 库存接口返回剩余数量。即便后续更换容器策略，也不能重复补发已经入包的部分。
		var remaining: int = inventory.AddItem(item, amount)
		if remaining > 0:
			_waiting = true
			record.state.remaining = remaining
			amount -= remaining
			if amount <= 0:
				continue
		else:
			record.state.erase("remaining")
			record.state.progress = 0
		received[item.CardName] = int(received.get(item.CardName, 0)) + amount
		if settlement != null:
			settlement.record_resource(str(item.CardId), amount)
	_delivering = false
	_notify_delivery(received, _waiting and not already_waiting)


func _notify_delivery(received: Dictionary, newly_blocked: bool) -> void:
	# 同批到货仅弹一次，只有新进入满包等待时才附加提醒。
	var lines := PackedStringArray()
	for title: String in received:
		lines.append("%s +%d" % [title, received[title]])
	if newly_blocked:
		lines.append("背包已满，物资待送")
	# 退出场景或无 HUD 的逻辑测试可不提供飘字节点。
	var floating := get_node_or_null(^"/root/FloatingText")
	if not lines.is_empty() and is_instance_valid(player_body) and floating != null:
		floating.show_at_target(player_body, "  ".join(lines), Color("#d1ffbc"))
