extends Node

## 局外世界交互协调器 GDScript 生产实现，等价迁移自 core/gameflow/WorldInteractionCoordinator.cs。
##
## 职责：集中处理棋盘卡牌的点击/长按/生成信号、局外地图长按、遭遇请求转发，以及进入战斗时的
## 过场与世界视图显隐。四个只被本协调器使用的辅助类（战斗场景表现层、过场适配器、
## 世界视图控制器、地形交互执行器）按“同名协议内联”的方式在本脚本内实现，避免为复用仅 C#
## 可见的普通类而新增跨语言桥接层。
## 不声明 class_name，避免与仍在使用的 C# 全局类型重名。
##
## 迁移边界：生产地形实例（terrain_instance.gd）、棋盘控制器（board_controller.gd）、
## GameplayPort（gameplay_port.gd）、EncounterManager（encounter_manager.gd）与过场
## Autoload（ScreenTransitions.gd）均已迁移，本脚本只按稳定信号名、方法名与字段名与它们交互。

## GameplayPort 的遭遇请求信号名。
const ENCOUNTER_REQUESTED_SIGNAL: StringName = &"EncounterRequested"
## 时间系统的累计时间变化信号名。
const TIME_CHANGED_SIGNAL: StringName = &"TimeChanged"
## 棋盘控制器的卡牌信号稳定名称（GDScript 信号没有生成的常量，必须集中保存）。
const BOARD_CARD_CLICKED_SIGNAL: StringName = &"CardClicked"
## 棋盘卡牌按下信号名。
const BOARD_CARD_PRESSED_SIGNAL: StringName = &"CardPressed"
## 棋盘卡牌抬起信号名。
const BOARD_CARD_RELEASED_SIGNAL: StringName = &"CardReleased"
## 棋盘卡牌生成信号名。
const BOARD_CARD_SPAWNED_SIGNAL: StringName = &"CardSpawned"
## 时间 Autoload 的固定挂载路径。
const TIME_SYSTEM_PATH: NodePath = ^"/root/TimeSystem"
## 战斗场景路径。
const BATTLE_SCENE_PATH: String = "res://scenes/battle_scenes/battle.tscn"
## 战斗期间暂存怪物掉落，胜利后交给世界棋盘。
const BATTLE_LOOT_COLLECTOR: GDScript = preload("res://core/gameflow/battle_loot_collector.gd")
## 主动放下物品时的最大侧向偏移，单位世界像素，保持物品可见且仍在拾取圈内。
const DROP_OFFSET_LIMIT: float = 42.0
## 战斗场景的结束信号名。
const BATTLE_ENDED_SIGNAL: StringName = &"battle_ended"
## 怪物数据的跨语言字段协议：C# MonsterData 为 [Export]，GDScript monster_data.gd 为 @export。
## 判定只看字段面，不看类型名或脚本路径，避免把语言身份写进生产逻辑。
const MONSTER_DATA_REQUIRED_FIELDS: Array[StringName] = [
	&"MonsterName",
	&"ElementalProperty",
	&"SkillSet",
]
## 可重复采集协议的方法名（旧 C# 垫片用 PascalCase）。
## 两侧实现共用同一组协议方法，判定只看「有没有这些方法」，不看类型名或脚本路径，
## 因此 C# 垫片退役后本脚本仍可解析、无需再改。
const REUSABLE_GATHERING_CS_METHODS: Array[StringName] = [
	&"GetEffectiveTimeCost",
	&"CanHarvest",
]
## 可重复采集协议的方法名（生产 GDScript 用 snake_case）。
const REUSABLE_GATHERING_GD_METHODS: Array[StringName] = [
	&"get_effective_time_cost",
	&"can_harvest",
]
## 有效耗时协议在方法名数组中的下标。
const REUSABLE_GATHERING_TIME_COST_INDEX: int = 0
## 可采集判定协议在方法名数组中的下标。
const REUSABLE_GATHERING_CAN_HARVEST_INDEX: int = 1

## 飘字服务 Autoload 的固定挂载路径。
## 必须走 NodePath 而不是直接写 FloatingText 标识符：test_run 环境没有 autoload，
## 裸标识符会让整个脚本以「Identifier not found」解析失败，而不是运行时报错。
const FLOATING_TEXT_PATH: NodePath = ^"/root/FloatingText"
## 距离不足时在交互目标处显示的文案。
const OUT_OF_RANGE_TEXT: String = "距离不够！"
## 飘字服务的公开入口方法名；动态协议名集中定义，避免字符串散落到调用点。
const FLOATING_TEXT_SHOW_AT_TARGET: StringName = &"show_at_target"
## 胜利成长的暖金色飘字，沿用地图提示时长，不增加结束回合的等待时间。
const EXPERIENCE_TEXT_COLOR := Color("ffde78")

## 失败提示的正文色，与服务 `DEFAULT_TEXT_COLOR` 同值。
##
## 之所以要在调用方也写一份：服务的签名把「所需交互范围半径」排在颜色之后，
## 只想传半径时就必须先给出颜色。权威定义仍在服务的 `DEFAULT_TEXT_COLOR`，
## 这里只是镜像；`building_controller.gd` 的 `FAILURE_TEXT_COLOR` 是同一做法的既有先例。
const FAILURE_TEXT_COLOR: Color = Color(1.0, 0.25, 0.2, 1.0)

## 驻守战斗结束后向地图通道控制器回传结果。
signal PassageGuardEncounterFinished(is_victory: bool)
## 局外长按完成时通知 GDScript 地图拥有者执行其保留的业务流程。
signal WorldHoldCompleted(owner: Node)

## 棋盘控制器节点路径。
@export var BoardControllerPath: NodePath = NodePath("")
## GameplayPort 节点路径。
@export var GameplayPortPath: NodePath = NodePath("")
## 背包飞入目标节点路径。
@export var BackpackFlyTargetPath: NodePath = NodePath("")
## 掉落物拾取后的移动目标；使用世界角色节点，飞行中每帧跟随。
@export var PlayerCharPath: NodePath = ^"../../PlayerChar"
## 掉落仓库路径；成功入包后先删除记录再启动表现动画。
@export var LootStorePath: NodePath = ^"../../RuntimeState/RoomLootStore"
## 遭遇管理器节点路径。
@export var EncounterManagerPath: NodePath = NodePath("")
## 统一管理局外长按输入与圆环反馈的子组件路径。
@export var HoldInteractionControllerPath: NodePath = NodePath("WorldHoldInteractionController")
## 过场 Autoload 路径；旧 C# 未导出该字段，因此这里保持普通属性，不改变序列化面。
var ScreenTransitionsPath: NodePath = ^"/root/ScreenTransitions"

@export_group("Interaction")
## 玩家可交互的最远世界距离（像素），取值范围 1～1000。
## 作用范围：棋盘地形卡的采集/破坏。超出的点击与长按一律被拒绝。
## 比较口径是「玩家节点中心 → 卡牌中心」的世界坐标距离，与 1280×720 的房间拼接世界坐标同一空间。
## 默认值 160 的由来：地形卡命中矩形约 93×137 像素，玩家贴到卡牌外缘时中心距约 80～160 像素，
## 取 160 可以让玩家在卡牌四周一个身位内正常交互，同时挡住站在房间另一端的隔空交互。
## 该值只在检查器中调整用于调试，运行时不做动态改写；改小会让玩家必须贴得更近，改大则重新放开隔空交互。
## 掉落物已改为靠近自动拾取、不再走鼠标入口，因此本值不再参与拾取判定，改由 AutoPickupRange 控制。
@export_range(1.0, 1000.0, 1.0) var InteractionRange: float = 160.0

@export_group("Auto Pickup")
## 掉落物自动拾取半径（世界像素），取值范围 1～1000。
## 玩家节点中心与掉落卡中心的世界坐标距离不超过本值时，掉落物自动入包，不需要任何鼠标操作。
## 与 InteractionRange 分离而不复用：地形交互距离和拾取手感需要能各自单独调；而且地形超范围要飘字提示，
## 掉落物超范围必须完全静默，共用一个判定会诱导把提示逻辑带进拾取路径。
## 默认 60 的语义是「必须贴到掉落物附近才拾取」，比地形交互的 160 更近。
## 该值只在检查器中调整用于调试，运行时不做动态改写。
@export_range(1.0, 1000.0, 1.0) var AutoPickupRange: float = 60.0

@export_group("World View")
## 世界根节点路径；战斗场景实例挂在其下。
@export var WorldRootPath: NodePath = NodePath("../..")
## 地图系统节点路径。
@export var MapSystemPath: NodePath = NodePath("../../MapSystem")
## 当前房间数据的权威来源；读取 Model，避免把缓存中的相邻房间当作遭遇所在地图。
@export var MapWorldModelPath: NodePath = ^"../../MapSystem/MapWorldModel"
## 战斗实例内部的背景组件路径；节点只接收地图路径，不依赖探索场景树。
@export var BattleBackgroundPath: NodePath = ^"测试背景"
## 地图 CanvasLayer 路径。
@export var MapCanvasLayerPath: NodePath = NodePath("../../MapSystem/CanvasLayer")
## HUD CanvasLayer 路径。
@export var HudLayerPath: NodePath = NodePath("../../UI/HUDLayer")
## 战斗中隐藏的探索状态区；背包、合成、暂停等共用界面保持可用。
@export var WorldStatusPath: NodePath = ^"../../UI/HUDLayer/HUDRoot/TopLeftPanel"

## 棋盘控制器；只保留 Node 与信号/方法协议，兼容 C# 垫片与生产 GDScript。
var _board_controller: Node = null
## GameplayPort；只依赖稳定的属性、方法和信号协议。
var _gameplay_port: Node = null
## 背包飞入目标；缺失时掉落卡直接移除。
var _backpack_fly_target: Control = null
var _player_char: Node2D = null
var _player_click_walk_state: Node = null
var _loot_store: Node = null
## 遭遇管理器；只依赖稳定的 Node 方法协议。
var _encounter_manager: Node = null
## 时间 Autoload；以稳定 Node 协议持有，兼容旧 C# 与生产 GDScript 实现。
var _time_system: Node = null
## 飘字服务 Autoload；缺失时静默降级为「只有调试日志、没有画面提示」。
var _floating_text: Node = null
## 过场 Autoload。
var _screen_transitions: Node = null
## 世界根节点。
var _world_root: Node = null
## 进入战斗前的探索相机；返回时恢复同一实例，不改变玩家世界坐标。
var _world_camera: Camera2D = null
var _active_battle: Node = null
var _player_process_mode: ProcessMode = Node.PROCESS_MODE_INHERIT
var _player_was_visible: bool = true
var _world_status_was_visible: bool = true
## 统一处理地图按钮与棋盘地形之间互斥的长按状态。
var _hold_interaction_controller: Node = null
## 当前由棋盘地形发起的长按；用于在键盘接管时取消交互并释放鼠标移动锁。
var _active_terrain_hold_card: Node2D = null

## 棋盘控制器四个信号的连接实例；退出时必须用同一实例断开。
var _board_card_clicked_callable: Callable = Callable()
## 棋盘卡牌按下信号连接实例。
var _board_card_pressed_callable: Callable = Callable()
## 棋盘卡牌抬起信号连接实例。
var _board_card_released_callable: Callable = Callable()
## 棋盘卡牌生成信号连接实例。
var _board_card_spawned_callable: Callable = Callable()
## GameplayPort 遭遇请求信号连接实例。
var _encounter_requested_callable: Callable = Callable()
## 时间系统时间变化信号连接实例。
var _time_changed_callable: Callable = Callable()

## 是否正处于进入战斗或退出战斗的过场中；旧 C# 用同一标志拒绝重复过渡。
var _is_transitioning: bool = false
## 最近一次战斗是否已经结束并完成过场。
var _battle_result_ready: bool = false
## 最近一次战斗结果（胜利为 true）。
var _battle_result: bool = false
## 同步落地及清空原格期间锁住重复请求，防止库存或棋盘回调重入。
var _dropping_stack: bool = false


## 返回局外操作是否可用；无参数，战斗、过场或暂停时返回 false。
## 建筑等扩展系统通过该接口查询，不读取协调器内部过场字段。
func CanUseWorld() -> bool:
	return is_inside_tree() and not get_tree().paused and not _is_transitioning \
		and is_instance_valid(_board_controller) and (_board_controller as CanvasItem).is_visible_in_tree()


## 核验背包快照后放到脚边。参数为背包格号和选中时的完整堆叠副本，成功转移返回 true。
func try_drop_inventory_stack(index: int, expected: RefCounted) -> bool:
	if _dropping_stack or not CanUseWorld() or _is_run_ending() or is_instance_valid(_active_battle):
		return false
	if not is_instance_valid(_player_char) or not is_instance_valid(_gameplay_port) \
			or not is_instance_valid(_loot_store) or not _board_controller.has_method("place_player_drop"):
		return false
	# 仅接受正式局内物品栏，装备栏、出战区和局外仓库都不能直接放下。
	var inventory: Node = _gameplay_port.get("PlayerInventory")
	if not is_instance_valid(inventory) or not _matches_drop_source(inventory, index, expected):
		return false
	_dropping_stack = true
	# 物品立刻在脚边出现。偏移必须小于拾取半径，离开后重新靠近才允许拾取。
	var offset := minf(DROP_OFFSET_LIMIT, AutoPickupRange * 0.7)
	# 先建卡再扣库存，房间或视图缺失时无需回滚玩家的数据。
	var card: Node2D = _board_controller.call(
		"place_player_drop", expected.call("Duplicate"), _player_char.global_position, offset
	)
	# 建卡会发出同步信号，提交前再次核对数量、装备词条及原格物品。
	var moved: bool = is_instance_valid(card) and _matches_drop_source(inventory, index, expected) \
			and bool(inventory.call("TryClearStackAt", index))
	if not moved and is_instance_valid(card):
		_loot_store.call("RemoveLoot", card.get("RoomPosition"), card.get("LootId"))
		_board_controller.call("RemoveCard", card)
	_dropping_stack = false
	return moved


## 选择后若发生整理、合并或换装，不可把新物品误当作原物品。
func _matches_drop_source(inventory: Node, index: int, expected: RefCounted) -> bool:
	if (expected == null or expected.get("Item") == null
			or not inventory.call("IsValidSlotIndex", index)):
		return false
	# 背包格对象会被复用，因此必须按值比较整组物品。
	var current: RefCounted = inventory.call("GetStackAt", index)
	return current != null and current.get("Item") == expected.get("Item") \
			and int(current.get("Amount")) == int(expected.get("Amount")) \
			and current.get("RolledAttributes") == expected.get("RolledAttributes")


## 进入场景树时解析导出路径、连接棋盘与遭遇/时间信号。
##
## @return 无返回值。
func _ready() -> void:
	_board_controller = get_node(BoardControllerPath)
	_gameplay_port = get_node(GameplayPortPath)
	_backpack_fly_target = get_node_or_null(BackpackFlyTargetPath) as Control
	_player_char = get_node_or_null(PlayerCharPath) as Node2D
	if _player_char != null:
		_player_click_walk_state = _player_char.get_node_or_null("PlayerState/ClickWalk")
	_loot_store = get_node_or_null(LootStorePath)
	_encounter_manager = get_node(EncounterManagerPath)
	_time_system = get_node_or_null(TIME_SYSTEM_PATH)
	_screen_transitions = get_node_or_null(ScreenTransitionsPath)
	_floating_text = get_node_or_null(FLOATING_TEXT_PATH)
	if _floating_text == null:
		# 可降级依赖：没有飘字服务时距离判定照常生效，只是玩家看不到画面反馈。
		push_warning("WorldInteractionCoordinator 未找到 FloatingText Autoload，距离不足将只输出调试日志：%s" % FLOATING_TEXT_PATH)
	_world_root = get_node(WorldRootPath)
	_hold_interaction_controller = get_node(HoldInteractionControllerPath)

	_board_card_clicked_callable = Callable(self, "_on_board_card_clicked")
	_board_card_pressed_callable = Callable(self, "_on_board_card_pressed")
	_board_card_released_callable = Callable(self, "_on_board_card_released")
	_board_card_spawned_callable = Callable(self, "_on_board_card_spawned")
	_board_controller.connect(BOARD_CARD_CLICKED_SIGNAL, _board_card_clicked_callable)
	_board_controller.connect(BOARD_CARD_PRESSED_SIGNAL, _board_card_pressed_callable)
	_board_controller.connect(BOARD_CARD_RELEASED_SIGNAL, _board_card_released_callable)
	_board_controller.connect(BOARD_CARD_SPAWNED_SIGNAL, _board_card_spawned_callable)

	# GDScript 信号参数先以 Variant 接收，再在处理器里集中验证数组元素，避免泛型数组隐式封送。
	_encounter_requested_callable = Callable(self, "_on_encounter_requested")
	if not _gameplay_port.has_signal(ENCOUNTER_REQUESTED_SIGNAL):
		push_error("GameplayPort 缺少 EncounterRequested 信号，无法转发局外遭遇。")
	elif not _gameplay_port.is_connected(ENCOUNTER_REQUESTED_SIGNAL, _encounter_requested_callable):
		_gameplay_port.connect(ENCOUNTER_REQUESTED_SIGNAL, _encounter_requested_callable)

	_time_changed_callable = Callable(self, "_on_time_changed")
	if _time_system == null:
		push_error("WorldInteractionCoordinator 未找到 TimeSystem Autoload。")
	elif not _time_system.has_signal(TIME_CHANGED_SIGNAL):
		push_error("TimeSystem 缺少 TimeChanged 信号，无法刷新可重复采集状态。")
	elif not _time_system.is_connected(TIME_CHANGED_SIGNAL, _time_changed_callable):
		_time_system.connect(TIME_CHANGED_SIGNAL, _time_changed_callable)


## 每帧推进局外世界的持续性逻辑。
##
## 顺序无关但职责分离：自动拾取只看玩家与掉落物的当前距离，地形长按只看玩家是否还在交互范围内，
## 两者互不依赖，拆成独立入口便于分别阅读与单点验证。
##
## @param _delta 本帧间隔秒数；两个子逻辑都按「当前状态」判定，不使用帧间隔。
## @return 无返回值。
func _process(_delta: float) -> void:
	_process_auto_pickup()
	_process_terrain_hold_input()


## 复查正在进行的棋盘地形长按是否仍然有效。
##
## 移动本身不再打断交互：玩家可以在交互范围内边走边保持长按，只有走出 InteractionRange 才取消。
## 判定复用 _try_get_interaction_range，与按下时的门槛完全同源，不引入第二处距离口径。
##
## @return 无返回值。
func _process_terrain_hold_input() -> void:
	if _active_terrain_hold_card == null:
		return
	if not is_instance_valid(_active_terrain_hold_card):
		_cancel_active_hold()
		return

	var range_check: Dictionary = _try_get_interaction_range(_active_terrain_hold_card)
	if bool(range_check["ok"]):
		return

	# 先固定待提交的引用：_clear_active_terrain_hold 会清空记录，之后就找不到飘字锚点了。
	var out_of_range_card: Node2D = _active_terrain_hold_card
	if _hold_interaction_controller != null and is_instance_valid(_hold_interaction_controller):
		# 只按拥有者取消，避免中断已经由其它世界交互接管的圆环。
		_hold_interaction_controller.call("cancel_hold_for", out_of_range_card)
	_clear_active_terrain_hold()
	# 走出范围必须说明原因，否则玩家会以为是自己松了手。
	_report_out_of_range_interaction(out_of_range_card, float(range_check["distance"]))


## 退出场景树时解除全部信号连接并取消未完成的长按。
##
## @return 无返回值。
func _exit_tree() -> void:
	_disconnect_board_signal(BOARD_CARD_CLICKED_SIGNAL, _board_card_clicked_callable)
	_disconnect_board_signal(BOARD_CARD_PRESSED_SIGNAL, _board_card_pressed_callable)
	_disconnect_board_signal(BOARD_CARD_RELEASED_SIGNAL, _board_card_released_callable)
	_disconnect_board_signal(BOARD_CARD_SPAWNED_SIGNAL, _board_card_spawned_callable)

	if _gameplay_port != null and is_instance_valid(_gameplay_port):
		if _gameplay_port.is_connected(ENCOUNTER_REQUESTED_SIGNAL, _encounter_requested_callable):
			_gameplay_port.disconnect(ENCOUNTER_REQUESTED_SIGNAL, _encounter_requested_callable)

	if _time_system != null and is_instance_valid(_time_system):
		if _time_system.has_signal(TIME_CHANGED_SIGNAL):
			if _time_system.is_connected(TIME_CHANGED_SIGNAL, _time_changed_callable):
				_time_system.disconnect(TIME_CHANGED_SIGNAL, _time_changed_callable)

	_cancel_active_hold()


## 解除棋盘控制器的信号连接；只有在确实已连接时才断开，避免重复退出报错。
##
## @param signal_name 棋盘控制器上的信号名。
## @param callback 连接时使用的同一个回调实例。
## @return 无返回值。
func _disconnect_board_signal(signal_name: StringName, callback: Callable) -> void:
	if _board_controller == null or not is_instance_valid(_board_controller):
		return
	if not callback.is_valid():
		return
	if _board_controller.is_connected(signal_name, callback):
		_board_controller.disconnect(signal_name, callback)


## 监听全局鼠标松开，确保拖出目标范围后也会取消局外长按。
##
## @param event Godot 输入事件。
## @return 无返回值。
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event: InputEventMouseButton = event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT and not mouse_event.pressed:
			_cancel_active_hold()


## 转发 GameplayPort 的局外遭遇请求。
##
## @param _terrain 本次遭遇所在的地形实例；战斗场景只使用卡组与怪物。
## @param battle_deck GDScript 传入的动态技能卡数组。
## @param monsters GDScript 传入的动态怪物数组。
## @param _message 遭遇提示文本；旧实现同样不在本入口使用。
## @return 无返回值。
func _on_encounter_requested(
	_terrain: Variant,
	battle_deck: Variant,
	monsters: Variant,
	_message: Variant
) -> void:
	var cards: Array[Resource] = []
	if battle_deck is Array:
		cards = _convert_skill_cards(battle_deck)
	var encounter_monsters: Array[Resource] = []
	if monsters is Array:
		encounter_monsters = _convert_monsters(monsters)

	await _enter_combat(cards, encounter_monsters)


## 判断开发者立即遭遇是否可用，供面板禁用不适用的操作。
## @return 处于未暂停的探索状态、依赖已装配且没有战斗或过场时返回 true。
func CanRequestImmediateEncounter() -> bool:
	return (
		is_inside_tree()
		and not get_tree().paused
		and not _is_run_ending()
		and not _is_transitioning
		and not is_instance_valid(_active_battle)
		and is_instance_valid(_world_root)
		and is_instance_valid(_gameplay_port)
		and _gameplay_port.has_method("RequestEncounter")
		and is_instance_valid(_encounter_manager)
		and _encounter_manager.has_method("ResolveImmediateEncounter")
		and not _get_current_map_scene_path().is_empty()
	)


## 供开发者选图后查阅该境的可战斗怪物。
## @param tag 当前选择的地图生态标签。
## @return 静态菜单选项，旧协调器或没有遭遇管理器时返回空列表。
func list_immediate_choices(tag: StringName) -> Array:
	if (
		is_instance_valid(_encounter_manager)
		and _encounter_manager.has_method("list_immediate_choices")
	):
		return _encounter_manager.call("list_immediate_choices", tag)
	return []


## 从开发者面板发起当前地图内的即时遭遇，复用卡组、怪物倍率与战斗过场流程。
## @param choice 可选的调试名单标识，空字符串沿用随机组。
## @return 已开始进入战斗时返回 true；状态不允许、配置为空或战前冻结失败时返回 false。
func RequestImmediateEncounter(choice: String = "") -> bool:
	if not CanRequestImmediateEncounter():
		return false
	# 只跳过采集等待与概率，不扣采集行动值，不改写世界角色位置或通道驻守状态。
	var encounter: RefCounted = (
		_encounter_manager.call("ResolveImmediateEncounter") if choice.is_empty()
		else _encounter_manager.call("ResolveImmediateEncounter", choice)
	)
	if encounter == null or not bool(encounter.get("Triggered")):
		return false
	# 正常遭遇入口会同步开始淡出并置入过场状态，随后异步完成战斗装配。
	# 不能直接实例化战斗，否则会漏掉当前地图背景、玩家卡组和战前快照。
	_gameplay_port.call(
		"RequestEncounter", null, encounter.get("MonsterToSpawn"), String(encounter.get("SpawnMessage"))
	)
	return _is_transitioning or is_instance_valid(_active_battle)


## 通过正式遭遇入口挑战建筑绑定的单只精英，沿用出战卡组、数值修正和战前快照。
## @param monster 已附加本场专属掉落的精英副本。
## @return 仅在本次请求确实进入战斗过场时为真，拒绝时建筑仍可使用。
func request_elite_encounter(monster: Resource) -> bool:
	if not CanUseWorld() or _is_run_ending() or is_instance_valid(_active_battle):
		return false
	if monster == null or monster.get("encounter_rank") != 1 or not is_instance_valid(_gameplay_port):
		return false
	_gameplay_port.call("RequestEncounter", null, [monster], "试锋 · " + str(monster.MonsterName))
	return _is_transitioning or is_instance_valid(_active_battle)


## 为地图通道驻守怪物发起战斗，并在战斗结束后发出结果信号。
##
## @param monsters 通道驻守 encounter 配置出的怪物数组。
## @return 无返回值；过渡被拒绝时同步发出 false，保持旧 C# 的同步语义。
func RequestPassageGuardEncounter(monsters: Array) -> void:
	print("RequestPassageGuardEncounter: monsters = ", monsters)
	if _is_transitioning:
		PassageGuardEncounterFinished.emit(false)
		return

	var is_victory: bool = await _enter_combat_and_wait_for_result(
		_get_player_skill_cards(),
		_convert_monsters(monsters)
	)
	PassageGuardEncounterFinished.emit(is_victory)


## 为 GDScript GameplayPort 提供动态数组到 EncounterManager 倍率入口的安全桥。
##
## @param terrain 本次遭遇所在的地形实例。
## @param monsters GDScript 传入的动态怪物数组。
## @return 按原顺序过滤输入后，由 EncounterManager 生成的缩放怪物数组。
func ScaleEncounterMonsters(terrain: Variant, monsters: Array) -> Array:
	var filtered_monsters: Array = _convert_monsters(monsters)
	if _encounter_manager == null or not _encounter_manager.has_method("ScaleEncounterMonsters"):
		return filtered_monsters

	var scaled: Variant = _encounter_manager.call("ScaleEncounterMonsters", terrain, filtered_monsters)
	if scaled is Array:
		return scaled

	return filtered_monsters


## 为 GDScript 地图控件开始一个局外长按，并在进度填满后以信号通知对应拥有者。
##
## @param owner 本次长按的地图节点拥有者。
## @param action_point_cost 开始时快照的实际行动值消耗。
## @param progress_target 地图方向按钮中用于绘制圆环的可见目标节点。
## @return 无返回值。
func BeginWorldHoldForMap(owner: Node, action_point_cost: int, progress_target: Node) -> void:
	if _hold_interaction_controller == null or not is_instance_valid(_hold_interaction_controller):
		push_error("WorldInteractionCoordinator 未找到 WorldHoldInteractionController，无法开始局外长按。")
		return
	if _active_terrain_hold_card != null:
		_cancel_active_hold()

	_hold_interaction_controller.call(
		"begin_hold",
		owner,
		action_point_cost,
		Callable(self, "_on_world_hold_completed").bind(owner),
		progress_target
	)


## 为 GDScript 地图控件取消指定拥有者的局外长按。
##
## @param owner 请求取消的地图或棋盘节点拥有者。
## @return 无返回值。
func CancelWorldHoldFor(owner: Node) -> void:
	if _hold_interaction_controller == null or not is_instance_valid(_hold_interaction_controller):
		return

	_hold_interaction_controller.call("cancel_hold_for", owner)


## 长按进度填满后向发起本次长按的地图拥有者广播完成事件。
##
## @param owner 完成本次长按的有效节点拥有者。
## @return 无返回值。
func _on_world_hold_completed(owner: Node) -> void:
	WorldHoldCompleted.emit(owner)


## 无条件取消当前长按，供场景退出与全局鼠标释放使用。
##
## @return 无返回值。
func _cancel_active_hold() -> void:
	if _hold_interaction_controller == null or not is_instance_valid(_hold_interaction_controller):
		_clear_active_terrain_hold()
		return

	_hold_interaction_controller.call("cancel_active_hold")
	_clear_active_terrain_hold()


## 屏蔽或恢复 PlayerChar 的鼠标移动输入。
##
## @param blocked true 时取消旧鼠标目标并屏蔽鼠标输入；false 时只解除屏蔽。
## @return 无返回值。
func _set_player_mouse_movement_blocked(blocked: bool) -> void:
	if _player_click_walk_state == null or not is_instance_valid(_player_click_walk_state):
		return

	var method_name: StringName = &"BeginWorldInteraction" if blocked else &"EndWorldInteraction"
	if _player_click_walk_state.has_method(method_name):
		_player_click_walk_state.call(method_name)


## 通知玩家进入或退出世界物品交互减速。
##
## 与鼠标屏蔽分开：键盘行走仍可用，只把有效移动速度降到玩家配置的比例。
## 玩家没有该协议时静默跳过，保持旧场景与测试夹具兼容。
##
## @param slowed true 表示开始物品交互，false 表示结束并恢复全速。
## @return 无返回值。
func _set_player_item_interaction_slowed(slowed: bool) -> void:
	if _player_char == null or not is_instance_valid(_player_char):
		return

	var method_name: StringName = &"BeginItemInteraction" if slowed else &"EndItemInteraction"
	if _player_char.has_method(method_name):
		_player_char.call(method_name)


## 清除当前地形长按记录并解除鼠标移动屏蔽。
## @return 无返回值。
func _clear_active_terrain_hold() -> void:
	if _active_terrain_hold_card == null:
		return
	# 卡片可能在长按期间被移除（房间重建、结算清场），调用前必须验活，
	# 否则会对着已释放实例调 SetDestroying。
	var released_card: Node2D = _active_terrain_hold_card
	_active_terrain_hold_card = null
	if is_instance_valid(released_card) and released_card.has_method("SetDestroying"):
		released_card.call("SetDestroying", false)
	_set_player_item_interaction_slowed(false)
	_set_player_mouse_movement_blocked(false)


## 判断卡牌是否位于玩家的交互范围内，并返回当前距离供调试日志使用。
##
## 交互范围按「玩家节点中心 → 卡牌中心」的世界坐标比较，与房间拼接使用的世界坐标同一空间，
## 因此不需要按房间或棋盘做额外换算。玩家节点缺失时返回放行，
## 避免未装配 PlayerChar 的独立场景（测试场景）被整体锁死交互；生产 Main 一定会在 _ready 解析出玩家。
##
## @param card 待交互的棋盘卡视图。
## @return 含 ok 与 distance 的字典；玩家节点缺失时 ok 为 true、distance 为 0.0，其余情况 distance 为真实距离。
func _try_get_interaction_range(card: Node2D) -> Dictionary:
	if not is_instance_valid(_player_char):
		return {"ok": true, "distance": 0.0}
	if not is_instance_valid(card):
		return {"ok": false, "distance": 0.0}

	var distance: float = _player_char.global_position.distance_to(card.global_position)
	return {"ok": distance <= InteractionRange, "distance": distance}


## 输出一条「超出交互范围」的调试日志，便于在检查器中对照真实距离调整 InteractionRange。
##
## @param card 被拒绝交互的卡牌视图。
## @param distance 玩家与卡牌当前的世界坐标距离。
## @return 无返回值。
func _report_out_of_range_interaction(card: Node2D, distance: float) -> void:
	print(
		"[WorldInteraction] 拒绝超出范围的交互：目标 %s，距离 %.1f 像素，当前 InteractionRange = %.1f 像素。"
		% [_read_card_name(card), distance, InteractionRange]
	)
	_show_out_of_range_floating_text(card)


## 在交互目标处提示距离不足，并叠加「所需交互范围」提示圈。
##
## 画面反馈与调试日志共用同一个漏斗函数：点击与长按两个鼠标入口都会走到
## _report_out_of_range_interaction，因此不需要在两个入口各接一次提示。
##
## 服务缺失时静默降级：只保留调试日志，不报错、也不影响交互判定本身。
## 这里用 has_method + call 而不是 preload 服务脚本，使协调器与飘字服务之间没有编译期耦合；
## 卡牌坐标由服务自行读取，卡牌视图不需要为实现提示而新增任何接口。
##
## @param card 被拒绝交互的卡牌视图。
## @return 无返回值。
func _show_out_of_range_floating_text(card: Node2D) -> void:
	if _floating_text == null or not is_instance_valid(_floating_text):
		return
	if not _floating_text.has_method(FLOATING_TEXT_SHOW_AT_TARGET):
		return
	# 第 4 个实参是提示圈的**世界半径**：圈心是卡牌、半径是玩家的可交互距离，
	# 玩家因此能一眼看出「该站到哪个范围内」。半径直接取 InteractionRange，
	# 与 _try_get_interaction_range 的判定口径完全相同，不引入第二处距离来源。
	# 颜色必须显式给出：服务把半径排在颜色之后，省略颜色就无法只传半径。
	_floating_text.call(FLOATING_TEXT_SHOW_AT_TARGET, card, OUT_OF_RANGE_TEXT,
		FAILURE_TEXT_COLOR, InteractionRange)


## 读取卡牌显示名，等价旧 C# card.Call("GetCardDisplayName")。
##
## 卡牌视图可能来自任一语言，因此只按稳定方法协议取名字；卡牌缺失或未实现协议时返回空字符串，
## 保证调试日志本身不会因为取不到卡名而失败。
##
## 注意：协调器没有 board_controller.gd 的 _card_display_name 助手，
## 误用它会让整个脚本以「Function not found in base self」解析失败、游戏启动即中断。
##
## @param card 棋盘卡视图；允许为空或已释放。
## @return 卡牌显示名；不可读取时返回空字符串。
func _read_card_name(card: Node2D) -> String:
	if not is_instance_valid(card) or not card.has_method("GetCardDisplayName"):
		return ""

	return String(card.call("GetCardDisplayName"))


## 每帧扫描棋盘上的掉落卡，把落在自动拾取半径内的掉落物收入背包。
##
## 触发源从「鼠标点击」改为「玩家靠近」后，本函数是唯一的拾取入口。
## 门禁复用 CanUseWorld()：它已覆盖「在场景树内、未暂停、非过场、棋盘可见」四个条件，
## 与建筑系统共用同一套「什么时候允许局外操作」的定义；另外补 _is_run_ending()，
## 因为结算收尾不属于过场，CanUseWorld() 覆盖不到。
##
## 拾取失败（背包放不下）不在这里拦：_handle_loot_card_pickup 第一步入包失败就直接返回，
## 不产生任何副作用；下一帧仍会重试，因此玩家腾出空间后无需走开再回来。
##
## @return 无返回值。
func _process_auto_pickup() -> void:
	if _is_run_ending() or not CanUseWorld():
		return
	if not is_instance_valid(_player_char) or not is_instance_valid(_board_controller):
		return

	var snapshot: Variant = _board_controller.call("GetActiveCardsSnapshot")
	if not (snapshot is Array):
		return

	for card_variant: Variant in snapshot:
		if not (card_variant is Node2D):
			continue
		var card: Node2D = card_variant
		# 主动丢下的卡必须先离开拾取范围。普通掉落仍可在腾出空格后原地拾取。
		if is_instance_valid(card) and card.has_meta(&"wait_for_departure"):
			if not _is_loot_within_auto_pickup_range(card):
				card.remove_meta(&"wait_for_departure")
			continue
		if not _should_auto_pickup(card):
			continue
		var stack: RefCounted = _read_ref_counted_property(card, "GetLootStackOrNull")
		if stack == null:
			continue
		_handle_loot_card_pickup(card, stack)


## 判断一张卡牌是否为掉落卡。
##
## @param card 待判断的棋盘卡视图。
## @return 携带可读物品堆叠时为 true；地形卡、空卡或已释放的卡返回 false。
func _is_loot_card(card: Node2D) -> bool:
	return _read_ref_counted_property(card, "GetLootStackOrNull") != null


## 判断掉落卡当前是否应该被自动拾取。
##
## 纯判定，不产生任何副作用：背包是否放得下由 _handle_loot_card_pickup 里的入包调用决定，
## 因此「背包满」不会在这里被拦下，也就不会留下「判定通过但结算失败」的半成品状态。
##
## @param card 待判定的棋盘卡视图。
## @return 是掉落卡、仍可拾取且玩家在 AutoPickupRange 内时为 true。
func _should_auto_pickup(card: Node2D) -> bool:
	if not is_instance_valid(card) or card.has_meta(&"wait_for_departure"):
		return false
	if not _is_loot_card(card):
		return false
	# 飞入过程中的掉落卡仍留在棋盘快照里（DetachForFlight 只 reparent，不移除登记），
	# 必须跳过，否则会对同一张卡重复入包与重复记账。
	# 兼容缺失该协议的视图（遗留 BoardCardView 与测试假视图）：没有协议时按「可拾取」处理。
	if card.has_method("IsPickupAvailable") and not bool(card.call("IsPickupAvailable")):
		return false

	return _is_loot_within_auto_pickup_range(card)


## 判断掉落卡是否落在玩家的自动拾取半径内。
##
## 与 _try_get_interaction_range 分开而不复用，原因有三：
## 1. 契约测试把 _try_get_interaction_range 的调用次数锁定为恰好 2 次（点击入口 + 长按入口）；
## 2. 地形交互距离与拾取手感需要各自独立可调（InteractionRange 160 / AutoPickupRange 60）；
## 3. 地形超范围要飘字提示，掉落物超范围必须静默，共用一个判定会诱导把提示逻辑带进拾取路径。
##
## @param card 待判定的掉落卡视图。
## @return 玩家节点有效且距离不超过 AutoPickupRange 时为 true。
func _is_loot_within_auto_pickup_range(card: Node2D) -> bool:
	if not is_instance_valid(_player_char) or not is_instance_valid(card):
		return false

	return _player_char.global_position.distance_to(card.global_position) <= AutoPickupRange


## 处理棋盘卡牌点击：掉落物不再响应点击，地形卡继续走采集/破坏交互。
##
## 掉落物必须在这里就被吞掉，不能落到下面的距离判定：拾取已改为靠近自动触发，
## 点击掉落物若还走距离门禁，会在远处点它时弹出「距离不够！」，
## 而那条提示对「本来就不能点着拾取」的目标毫无意义。
##
## 距离判定仍放在地形分支之前：超范围时连零耗时地形交互都不进入，
## 保证「只能交互玩家周围的目标」对地形卡一致生效。
##
## @param card 被点击的棋盘卡视图。
## @return 无返回值。
func _on_board_card_clicked(card: Node2D) -> void:
	if _is_run_ending():
		return
	# 掉落物点击被完全吞掉：既不拾取，也不做距离提示。
	if _is_loot_card(card):
		return

	var range_check: Dictionary = _try_get_interaction_range(card)
	if not bool(range_check["ok"]):
		_report_out_of_range_interaction(card, float(range_check["distance"]))
		return

	var terrain: RefCounted = _read_ref_counted_property(card, "GetTerrainInstanceOrNull")
	if terrain != null:
		if _get_interaction_action_point_cost(_get_terrain_interaction(terrain)) > 0:
			return

		_handle_terrain_card_clicked(card, terrain)


## 拾取掉落卡：库存成功后立即删除房间记录并关闭命中，视觉追随角色。
##
## 由 _process_auto_pickup 在玩家进入 AutoPickupRange 时调用，不再由鼠标点击触发。
## 「背包满不触发拾取」由这里的入包结果决定：TryAddItemToInventory 会先用 CanAddItemStack
## 做只读预检查（不修改库存），放不下时返回 false，本函数随即返回，
## 因此记账、删仓库记录、关闭命中、飞行动画与删卡全都不会发生，掉落物原样留在原地。
##
## @param card 被拾取的掉落卡。
## @param stack 卡牌携带的物品堆叠。
## @return 无返回值。
func _handle_loot_card_pickup(card: Node2D, stack: RefCounted) -> void:
	if _is_run_ending():
		return
	var add_result: Variant = _gameplay_port.call("TryAddItemToInventory", stack)
	var success: bool = add_result is bool and bool(add_result)
	if not success:
		return
	var settlement: Node = get_node_or_null("/root/SettlementManager")
	var item: Resource = stack.get("Item")
	if settlement != null and item != null and not card.has_meta(&"player_drop"):
		# 成功拾取只记录统计；资格和实际带出始终由选择入口控制。
		settlement.call("record_resource", str(item.get("CardId")), int(stack.get("Amount")))
	var loot_id: int = int(card.get("LootId")) if card.has_method("SetRoomIdentity") else -1
	if loot_id >= 0 and _loot_store != null:
		var room: Vector2i = card.get("RoomPosition")
		_loot_store.call("RemoveLoot", room, loot_id)
	if card.has_method("DisableForPickup"):
		card.call("DisableForPickup")
	if _player_char == null or not is_instance_valid(_player_char):
		_board_controller.call("RemoveCard", card)
		return
	# 飞行中的视图脱离房间，跨房卸载不再中断已完成的拾取结算。
	if _board_controller.has_method("DetachForFlight"):
		_board_controller.call("DetachForFlight", card)
	var target: Variant = _player_char
	if not card.has_method("SetRoomIdentity"):
		target = _player_char.global_position
	card.call("PlayFlyTo", target, Callable(self, "_on_loot_fly_finished").bind(card))


## 掉落卡飞入动画结束后移除源卡。
##
## @param card 已完成飞入动画的掉落卡。
## @return 无返回值。
func _on_loot_fly_finished(card: Node2D) -> void:
	if _board_controller == null or not is_instance_valid(_board_controller):
		return

	_board_controller.call("RemoveCard", card)


## 处理地形卡点击：触发等价旧 C# TerrainInteractionExecutor 的交互序列。
##
## @param card 被点击的地形卡。
## @param terrain 卡牌携带的地形实例。
## @return 无返回值。
func _handle_terrain_card_clicked(card: Node2D, terrain: RefCounted) -> void:
	_execute_terrain_interaction(card, terrain, null)


## 处理棋盘卡牌按下：可长按的地形开始统一长按，其余卡牌不响应。
##
## 掉落物不再支持任何鼠标交互，因此在距离判定之前就被吞掉：
## 本函数的距离判定原本先于「能否长按」的判断执行，按下掉落物也会弹出「距离不够！」，
## 而拾取已改为靠近自动触发，那条提示对掉落物是误报。
##
## 超出交互范围时连长按进度环都不开始，避免玩家在远处看到「能填满却不会结算」的反馈。
## 开始长按后玩家可以自由移动，但一旦走出交互范围就会在 _process 里立即取消。
## 键盘方向输入与长按无关：按下时正在移动不再阻止长按开始。
##
## 完成回调仍要复查一次距离：进度环由 Tween 驱动，同一帧里 Tween 的完成回调与 _process 的
## 取消判定谁先执行并不确定，只有复查才能挡住「越界那一帧恰好填满」的结算。
##
## @param card 被按下的棋盘卡视图。
## @return 无返回值。
func _on_board_card_pressed(card: Node2D) -> void:
	if _is_run_ending():
		return
	if _hold_interaction_controller == null or not is_instance_valid(_hold_interaction_controller):
		return
	# 掉落物按下被完全吞掉：不做距离判定，也不开始长按。
	if _is_loot_card(card):
		return

	var range_check: Dictionary = _try_get_interaction_range(card)
	if not bool(range_check["ok"]):
		_report_out_of_range_interaction(card, float(range_check["distance"]))
		return

	var holdable: Dictionary = _try_get_holdable_terrain(card)
	if not bool(holdable["ok"]):
		return

	var terrain: RefCounted = holdable["terrain"]
	var interaction: Resource = holdable["interaction"]
	var action_point_cost: int = int(holdable["action_point_cost"])
	if _active_terrain_hold_card != null and _active_terrain_hold_card != card:
		_cancel_active_hold()
	_active_terrain_hold_card = card
	# 抖动必须在 begin_hold 之前启动：零行动值的长按会同步走完成回调，
	# 若在 begin_hold 之后启动，完成回调已经清过状态，会留下永不停的抖动。
	if card.has_method("SetDestroying"):
		card.call("SetDestroying", true)
	_set_player_mouse_movement_blocked(true)
	_set_player_item_interaction_slowed(true)

	# 圆环锚定在地形图标上；图标缺失时退回卡片自身，保持旧 C# 的兜底目标。
	var icon: Node = card.call("GetProgressAnchor") as Node if card.has_method("GetProgressAnchor") else card.get_node_or_null("Icon") as Node
	var progress_target: Node = card if icon == null else icon
	_hold_interaction_controller.call(
		"begin_hold",
		card,
		action_point_cost,
		Callable(self, "_complete_terrain_hold").bind(card, terrain, interaction, action_point_cost),
		progress_target
	)


## 处理棋盘卡牌抬起：取消该卡牌持有的长按。
##
## @param card 被抬起的棋盘卡视图。
## @return 无返回值。
func _on_board_card_released(card: Node2D) -> void:
	if _hold_interaction_controller != null and is_instance_valid(_hold_interaction_controller):
		_hold_interaction_controller.call("cancel_hold_for", card)
	if _active_terrain_hold_card == card:
		_clear_active_terrain_hold()


## 处理棋盘卡牌生成：可重复采集地形按当前时间刷新可采集状态。
##
## @param card 新生成的棋盘卡视图。
## @return 无返回值。
func _on_board_card_spawned(card: Node2D) -> void:
	var reusable: Dictionary = _try_get_reusable_gathering(card)
	if not bool(reusable["ok"]):
		return

	_refresh_reusable_gathering_card(
		card,
		reusable["terrain"],
		reusable["interaction"],
		_get_current_total_time()
	)


## 处理累计时间变化：刷新棋盘上所有可重复采集地形的可采集状态。
##
## @param total_time_passed 当前游戏总时间点数。
## @param _current_day 当前游戏天数；棋盘刷新不需要。
## @param _is_night 当前是否夜晚；棋盘刷新不需要。
## @param _phase_progress 当前阶段进度；棋盘刷新不需要。
## @param _phase_length 当前阶段长度；棋盘刷新不需要。
## @return 无返回值。
func _on_time_changed(
	total_time_passed: int,
	_current_day: int,
	_is_night: bool,
	_phase_progress: int,
	_phase_length: int
) -> void:
	# 棋盘控制器已迁移为 GDScript，快照通过稳定方法协议返回 Godot 数组。
	var snapshot: Variant = _board_controller.call("GetActiveCardsSnapshot")
	if not (snapshot is Array):
		return

	for card_variant: Variant in snapshot:
		if not (card_variant is Node2D):
			continue
		var card: Node2D = card_variant
		if not is_instance_valid(card):
			continue

		var reusable: Dictionary = _try_get_reusable_gathering(card)
		if not bool(reusable["ok"]):
			continue

		_refresh_reusable_gathering_card(card, reusable["terrain"], reusable["interaction"], total_time_passed)


## 判断卡牌是否属于可长按地形，并返回长按所需的全部快照数据。
##
## @param card 待判断的棋盘卡视图。
## @return 含 ok 标志的字典；可长按时附带 terrain / interaction / action_point_cost。
func _try_get_holdable_terrain(card: Node2D) -> Dictionary:
	var terrain: RefCounted = _read_ref_counted_property(card, "GetTerrainInstanceOrNull")
	var interaction: Resource = _get_terrain_interaction(terrain)
	var action_point_cost: int = _get_interaction_action_point_cost(interaction)
	if terrain == null or interaction == null or action_point_cost <= 0:
		return {"ok": false}

	var result: Dictionary = {
		"ok": true,
		"terrain": terrain,
		"interaction": interaction,
		"action_point_cost": action_point_cost,
	}
	if not _is_reusable_gathering(interaction):
		return result

	# 可重复采集在按下时先刷新一次，只有仍可采集时才允许进入长按。
	var total_time_passed: int = _get_current_total_time()
	_refresh_reusable_gathering_card(card, terrain, interaction, total_time_passed)
	result["ok"] = _can_harvest(interaction, terrain, total_time_passed)
	return result


## 长按进度填满后执行地形交互；卡牌与地形在长按期间变化时放弃本次执行。
##
## @param card 触发长按的地形卡。
## @param terrain 按下时快照的地形实例。
## @param interaction 按下时快照的交互资源。
## @param action_point_cost 按下时快照的行动值消耗。
## @return 无返回值。
func _complete_terrain_hold(
	card: Node2D,
	terrain: RefCounted,
	interaction: Resource,
	action_point_cost: int
) -> void:
	if _active_terrain_hold_card == card:
		_clear_active_terrain_hold()
	if not is_instance_valid(card):
		return
	if card.call("GetTerrainInstanceOrNull") != terrain:
		return

	# Tween 可能比 _process 的范围复查先结算，因此完成瞬间按同一判定再复查一次；
	# 超范围时按「走出范围」处理，不消耗行动值、不生成掉落。
	var range_check: Dictionary = _try_get_interaction_range(card)
	if not bool(range_check["ok"]):
		_report_out_of_range_interaction(card, float(range_check["distance"]))
		return

	if _is_reusable_gathering(interaction):
		var total_time_passed: int = _get_current_total_time()
		if not _can_harvest(interaction, terrain, total_time_passed):
			_refresh_reusable_gathering_card(card, terrain, interaction, total_time_passed)
			return

	# 传回开始时快照的采集耗时，确保工具在长按中变化也不会改变已显示的等待成本。
	_execute_terrain_interaction(card, terrain, action_point_cost)

	if _is_reusable_gathering(interaction):
		_refresh_reusable_gathering_card(card, terrain, interaction, _get_current_total_time())


## 判断卡牌是否属于可重复采集地形，并返回刷新所需的快照数据。
##
## @param card 待判断的棋盘卡视图。
## @return 含 ok 标志的字典；命中时附带 terrain / interaction。
func _try_get_reusable_gathering(card: Node2D) -> Dictionary:
	var terrain: RefCounted = _read_ref_counted_property(card, "GetTerrainInstanceOrNull")
	var interaction: Resource = _get_terrain_interaction(terrain)
	if terrain == null or not _is_reusable_gathering(interaction):
		return {"ok": false}

	return {"ok": true, "terrain": terrain, "interaction": interaction}


## 按当前可采集状态刷新地形卡的交互可用性。
##
## @param card 目标地形卡。
## @param terrain 地形实例。
## @param interaction 地形交互资源。
## @param total_time_passed 当前游戏总时间点数。
## @return 无返回值。
func _refresh_reusable_gathering_card(
	card: Node2D,
	terrain: RefCounted,
	interaction: Resource,
	total_time_passed: int
) -> void:
	card.call("SetInteractionDisabled", not _can_harvest(interaction, terrain, total_time_passed))


## 执行地形交互的操作序列，等价旧 C# TerrainInteractionExecutor.Execute。
##
## @param card 触发交互的棋盘卡视图，也是掉落散射与源卡移除的目标。
## @param terrain 被交互的地形实例。
## @param effective_time_cost_override 长按开始时快照的有效采集时间；为 null 时由交互资源现场计算。
## @return 无返回值。
func _execute_terrain_interaction(
	card: Node2D,
	terrain: RefCounted,
	effective_time_cost_override: Variant
) -> void:
	var player: Node = _get_gameplay_player()
	var terrain_data: Resource = _read_terrain_data(terrain)
	var terrain_name: String = ""
	if terrain_data != null:
		terrain_name = _read_string_field(terrain_data, "CardName")
	print("[TerrainInteractionExecutor] Click terrain: %s" % terrain_name)

	var interaction: Resource = _get_terrain_interaction(terrain)
	if interaction == null:
		return

	# 生产地形交互资源全部是 GDScript 并实现 build_ops；旧 C# TerrainInteraction.BuildOps
	# 需要 C# 构建上下文，GDScript 侧无法表达，因此只保留同文本的硬失败提示作为兼容边界。
	if interaction.has_method("build_ops"):
		print(
			"[TerrainInteractionExecutor] Build GDScript ops from %s"
			% _interaction_display_name(interaction)
		)
		var built_ops: Variant = null
		if effective_time_cost_override != null:
			built_ops = interaction.call("build_ops", player, terrain, int(effective_time_cost_override))
		else:
			built_ops = interaction.call("build_ops", player, terrain)
		_apply_gdscript_ops(interaction, built_ops, terrain, card)
		return

	push_error(
		"地形交互资源 %s 未实现 BuildOps 或 build_ops，无法执行。"
		% _interaction_display_name(interaction)
	)


## 把 GDScript 交互资源返回的操作描述映射为运行时端口调用。
##
## @param interaction 返回描述的 GDScript 交互资源。
## @param built_ops GDScript 返回的 Dictionary 数组。
## @param terrain 当前地形实例，用于记录采集状态与遭遇来源。
## @param card 触发本次交互的棋盘卡视图，用于源卡移除与掉落散射起点。
## @return 无返回值。
func _apply_gdscript_ops(
	interaction: Resource,
	built_ops: Variant,
	terrain: RefCounted,
	card: Node2D
) -> void:
	if not (built_ops is Array):
		push_error("GDScript 地形交互的 build_ops 必须返回 Array[Dictionary]。\n")
		return

	var raw_ops: Array = built_ops
	print("[TerrainInteractionExecutor] GDScript ops count = %d" % raw_ops.size())
	for raw_op: Variant in raw_ops:
		if not (raw_op is Dictionary):
			push_error("GDScript 地形交互返回了非 Dictionary 操作，已跳过。\n")
			continue

		var op: Dictionary = raw_op
		var op_type: String = ""
		if op.has("type"):
			op_type = str(op["type"])

		match op_type:
			"pass_time":
				_apply_pass_time_op(int(op["amount"]))
			"spawn_loot":
				var drops: Array = _convert_drops(op["drops"])
				if not drops.is_empty():
					_board_controller.call("SpawnLootCards", drops, card.global_position)
			"mark_harvested":
				_mark_terrain_harvested(terrain)
			"check_gathering_encounter":
				_apply_check_gathering_encounter_op(_to_string_name(op["gathering_tag"]), terrain)
			"record_reusable_gathering":
				interaction.call("record_successful_harvest", terrain, _get_current_total_time())
			"enter_vault":
				_gameplay_port.call("RequestOpenWarehouse")
			"open_farming_panel":
				_gameplay_port.call("RequestOpenFarmingPanel", terrain)
			"spawn_monster":
				_apply_monster_spawn_op(op, terrain)
			"remove_source_card":
				_board_controller.call("RemoveCard", card)
			_:
				push_error("未知 GDScript 地形操作类型：%s。\n" % op_type)


## 执行时间流逝操作，等价旧 C# PassTimeOp。
##
## @param amount 要推进的游戏时间点数；非正数时不产生任何效果。
## @return 无返回值。
func _apply_pass_time_op(amount: int) -> void:
	if amount <= 0:
		return

	print("[PassTimeOp] Pass time %d" % amount)
	if _time_system != null and is_instance_valid(_time_system):
		_time_system.call("PassTime", amount)


## 执行采集遭遇检查，等价旧 C# CheckGatheringEncounterOp。
##
## @param gathering_tag 采集点资源标签；为空时直接返回。
## @param terrain 本次采集所在的地形实例。
## @return 无返回值。
func _apply_check_gathering_encounter_op(gathering_tag: StringName, terrain: RefCounted) -> void:
	if str(gathering_tag).is_empty():
		return

	print("Checking gathering encounter for tag: %s" % gathering_tag)
	var result: Variant = _resolve_gathering_encounter(gathering_tag)
	if not _is_triggered_encounter(result):
		return

	_gameplay_port.call(
		"RequestEncounter",
		terrain,
		_read_encounter_monsters(result),
		_read_encounter_message(result)
	)


## 执行固定怪物遭遇操作，等价旧 C# MonsterSpawnOpOp。
##
## @param op 操作的 Dictionary 描述，可能携带 monster 字段。
## @param terrain 本次遭遇所在的地形实例。
## @return 无返回值。
func _apply_monster_spawn_op(op: Dictionary, terrain: RefCounted) -> void:
	var monster: Variant = null
	if op.has("monster") and op["monster"] is Resource:
		monster = op["monster"]

	_gameplay_port.call("RequestEncounter", terrain, monster, "Boss Battle!")


## 把地形实例标记为已采集，等价旧 C# TerrainInstanceProtocol.SetBool(..., "IsHarvested", true)。
##
## @param terrain 地形实例；允许为空。
## @return 无返回值。
func _mark_terrain_harvested(terrain: RefCounted) -> void:
	if terrain == null:
		return

	# 生产地形实例已迁移到 GDScript，字段写入走动态通道；旧 C# TerrainInstance 的公开属性
	# 不是 Godot 属性，只能由保留的 C# 执行器写入，这里按字段存在性跳过以避免假写入。
	var current: Variant = terrain.get("IsHarvested")
	if current is bool:
		terrain.set("IsHarvested", true)


## 把 GDScript 操作里的掉落数组过滤为棋盘需要的跨语言堆叠数组。
##
## @param raw_drops 操作 Dictionary 中的 drops 字段。
## @return 保留有效物品堆叠原始引用的新数组。
func _convert_drops(raw_drops: Variant) -> Array:
	var drops: Array = []
	if not (raw_drops is Array):
		return drops

	for value: Variant in raw_drops:
		if value is RefCounted and _is_readable_item_stack(value):
			drops.append(value)

	return drops


## 判断物品堆叠是否满足跨语言协议，等价旧 C# ItemStackProtocol.TryRead。
##
## @param stack 旧 C# 或 GDScript 物品堆叠。
## @return 声明完整协议、物品非空且数量为正时返回 true。
func _is_readable_item_stack(stack: RefCounted) -> bool:
	if stack == null or not is_instance_valid(stack):
		return false
	if not stack.has_method("SetItem") or not stack.has_method("Clear"):
		return false

	var item: Variant = stack.get("Item")
	var amount: int = int(stack.get("Amount"))
	var is_empty: bool = bool(stack.get("IsEmpty"))
	return not is_empty and item != null and amount > 0


## 结算采集遭遇，等价旧 C# EncounterInteractionPort.ResolveGatheringEncounter。
##
## @param resource_tag 采集点资源标签。
## @return 遭遇结果对象；管理器缺失或协议不匹配时返回 null。
func _resolve_gathering_encounter(resource_tag: StringName) -> Variant:
	var encounter_chance_multiplier: float = _get_night_encounter_chance_multiplier(_get_gameplay_equipment())
	if _encounter_manager == null or not _encounter_manager.has_method("ResolveGatheringEncounter"):
		return null

	return _encounter_manager.call("ResolveGatheringEncounter", resource_tag, encounter_chance_multiplier)


## 判断跨语言遭遇结果是否触发了战斗。
##
## @param result 遭遇结果对象，可为空。
## @return Triggered 字段为 true 时返回 true。
func _is_triggered_encounter(result: Variant) -> bool:
	if not (result is Object) or not is_instance_valid(result):
		return false

	var triggered: Variant = (result as Object).get("Triggered")
	return triggered is bool and bool(triggered)


## 读取跨语言遭遇结果携带的怪物数组并过滤为战斗层资源数组。
##
## @param result 已触发的遭遇结果对象。
## @return 保持原顺序与对象身份的怪物资源数组。
func _read_encounter_monsters(result: Variant) -> Array[Resource]:
	if not (result is Object) or not is_instance_valid(result):
		return _convert_monsters(null)

	return _convert_monsters((result as Object).get("MonsterToSpawn"))


## 读取跨语言遭遇结果携带的提示文本。
##
## @param result 已触发的遭遇结果对象。
## @return 提示文本；类型不匹配时返回空字符串。
func _read_encounter_message(result: Variant) -> String:
	if not (result is Object) or not is_instance_valid(result):
		return ""

	var value: Variant = (result as Object).get("SpawnMessage")
	if value is String:
		return value

	return ""


## 从任一语言的装备组件读取夜晚遭遇倍率。
##
## @param equipment 实现稳定倍率查询协议的装备节点。
## @return 配置有效时返回装备倍率；节点缺失或返回值无效时返回中性倍率 1。
func _get_night_encounter_chance_multiplier(equipment: Node) -> float:
	if equipment == null or not is_instance_valid(equipment):
		return 1.0
	if not equipment.has_method("GetNightEncounterChanceMultiplier"):
		return 1.0

	var value: Variant = equipment.call("GetNightEncounterChanceMultiplier")
	if value is int or value is float:
		return float(value)

	return 1.0


## 进入战斗场景并等待过场结束，等价旧 C# WorldCombatScenePresenter.EnterCombatAsync。
##
## @param battle_deck 玩家本场战斗使用的技能卡组。
## @param monsters 本场战斗生成的怪物数组。
## @return 成功进入战斗返回 true；已处于过场中时返回 false 且不产生任何变化。
func _enter_combat(battle_deck: Array[Resource], monsters: Array[Resource]) -> bool:
	if _is_run_ending() or _is_transitioning or is_instance_valid(_active_battle):
		return false
	var save_manager: Node = get_node_or_null("/root/SaveManager")
	if save_manager != null and not bool(save_manager.call("freeze_run_before_battle")):
		push_error("进入战斗前的世界快照未能保存，已阻止本次战斗。")
		return false

	_is_transitioning = true
	# 在过场前锁定遭遇所在房间，避免淡出期间的移动或换房改变本场战斗的背景。
	var map_scene_path: String = _get_current_map_scene_path()
	_cancel_active_hold()
	print("[WorldCombatScenePresenter] Entering Combat!")
	await _fade_out()
	if _is_run_ending():
		return false

	# 背景由战斗场景自身配置，避免探索房间的外观覆盖战斗画面。
	# 只传递地图资源标识，由背景组件选择统一的五行素材，不复制地图瓦片或房间背景。
	var battle_instance: Node = _create_battle_instance(battle_deck, monsters)
	_configure_battle_background(battle_instance, map_scene_path)

	battle_instance.connect(BATTLE_ENDED_SIGNAL, Callable(self, "_on_battle_ended").bind(battle_instance))
	_world_camera = get_viewport().get_camera_2d()
	_active_battle = battle_instance
	_world_root.add_child(battle_instance)
	_set_world_view_visible(false)

	await _fade_in()
	if _is_run_ending():
		return false
	_is_transitioning = false
	return true


## 读取当前房间资源路径，不访问相邻房间的显示缓存。
## @return 当前地图的 res:// 场景路径；独立运行或地图数据不可用时返回空串。
func _get_current_map_scene_path() -> String:
	# Model 保存当前坐标和资源，即使 View 的实例窗口调整，也不影响背景选择。
	var model: Node = get_node_or_null(MapWorldModelPath)
	if model == null or not model.has_method("get_scene_resource"):
		return ""
	# 复用地图已有资源查询协议，不维护第二份房间状态。
	var room_resource: Resource = model.call("get_scene_resource", model.get("current_position")) as Resource
	if room_resource == null:
		return ""
	# 只将字符串交给战斗表现组件，不传递可被修改的地图资源或节点。
	var scene_path: Variant = room_resource.get("scene_path")
	return String(scene_path) if scene_path is String else ""


## 在战斗节点入树前配置背景，保证第一帧就显示正确的群系。
## @param battle_instance 尚未加入世界根节点的战斗实例。
## @param map_scene_path 过场开始前捕获的当前地图场景路径。
## @return 无返回值；没有背景组件的自定义战斗场景仍可正常运行。
func _configure_battle_background(battle_instance: Node, map_scene_path: String) -> void:
	# 背景节点路径可配置，避免表现节点重排时影响遭遇或战斗规则。
	var background: Node = battle_instance.get_node_or_null(BattleBackgroundPath)
	if background != null and background.has_method("configure_for_map"):
		background.call("configure_for_map", map_scene_path)


## 进入战斗并等待战斗结果，等价旧 C# EnterCombatAndWaitForResultAsync。
##
## @param battle_deck 玩家本场战斗使用的技能卡组。
## @param monsters 本场战斗生成的怪物数组。
## @return 战斗胜利时返回 true；无法进入战斗或失败时返回 false。
func _enter_combat_and_wait_for_result(
	battle_deck: Array[Resource],
	monsters: Array[Resource]
) -> bool:
	if _is_transitioning:
		return false

	# 清空上一次的结果标记，避免把上一场战斗的结果当作本场结果返回。
	_battle_result_ready = false
	if not await _enter_combat(battle_deck, monsters):
		return false
	while not _battle_result_ready and not _is_run_ending():
		await get_tree().process_frame
	if _is_run_ending():
		return false

	_battle_result_ready = false
	return _battle_result


## 战斗结束回调：过场退出战斗场景、恢复世界视图并记录结果。
##
## @param is_victory 本场战斗是否胜利。
## @param battle_instance 结束的战斗场景实例。
## @return 无返回值。
func _on_battle_ended(is_victory: bool, battle_instance: Node) -> void:
	# 同一场过渡中的重复通知和上一场迟到的通知都不能触发第二次奖励。
	if not is_instance_valid(battle_instance) or battle_instance != _active_battle:
		return
	var settlement: Node = get_node_or_null("/root/SettlementManager")
	if not is_victory and settlement != null:
		# 战斗失败可能先于全局死亡事件；两入口使用同一编号与结束门禁去重。
		settlement.call("finish_run", "death")
	if _is_run_ending():
		_battle_result = false
		_battle_result_ready = true
		_cancel_active_hold()
		return
	if _is_transitioning:
		return

	_is_transitioning = true
	# 活怪列表在阵亡时就会减少，必须在释放战斗场景前保存完整的初始阵容。
	var opponents: Variant = battle_instance.get("starting_monster_data") if is_victory else null
	print("[WorldCombatScenePresenter] Combat Ended! Victory: %s" % str(is_victory))
	await _fade_out()
	if _is_run_ending():
		return

	if is_instance_valid(battle_instance):
		battle_instance.queue_free()
	_active_battle = null
	if is_instance_valid(_world_camera):
		_world_camera.make_current()
		_world_camera.reset_smoothing()
		_world_camera.force_update_scroll()
	_world_camera = null

	_set_world_view_visible(true)
	await _fade_in()
	if _is_run_ending():
		return
	var save_manager: Node = get_node_or_null("/root/SaveManager")
	if save_manager != null:
		save_manager.call("resume_run_after_battle")
	# 战斗场景也有供独立运行的玩家实体。等它退场后再发经验，让地图上的玩家领取属性点。
	if is_victory and opponents is Array and settlement != null and settlement.call("is_run_active"):
		_grant_victory_experience(opponents)
	_is_transitioning = false
	_battle_result = is_victory
	_battle_result_ready = true


## 每场胜利只结算一次。返回地图再提示经验和升级，失败或满级不展示空奖励。
func _grant_victory_experience(opponents: Array) -> void:
	# 等级系统负责档位、曲线和点数，本层只负责结算时机及地图反馈。
	var levels: Node = get_node_or_null("/root/PlayerLevel")
	if levels == null:
		return
	# 发放前等级用于区分普通经验与升级反馈。
	var before: int = levels.call("GetLevel")
	# 实际入账的本战经验值，满级或空阵容返回零。
	var earned: int = levels.call("add_victory_experience", opponents)
	if earned <= 0 or not is_instance_valid(_player_char) or not is_instance_valid(_floating_text):
		return
	# 合并相同战斗的提示，避免与采集所得的飘字竞争位置。
	var notice: String = "经验 +%d" % earned
	if int(levels.call("GetLevel")) > before:
		notice += "  升至 %d 级" % int(levels.call("GetLevel"))
	_floating_text.call(FLOATING_TEXT_SHOW_AT_TARGET, _player_char, notice, EXPERIENCE_TEXT_COLOR)


## 无参数；返回轮回流程是否已接管本局，防止异步战斗回调恢复输入。
func _is_run_ending() -> bool:
	var settlement: Node = get_node_or_null("/root/SettlementManager")
	return settlement != null and bool(settlement.call("is_run_ending"))


## 实例化战斗场景并按需注入卡组与怪物数据。
##
## @param battle_deck 玩家本场战斗使用的技能卡组；为空时不覆盖战斗场景导出值。
## 正式遭遇必须覆盖测试牌，空组交给 DeckManager 生成本场借用牌。独立调试场景不走这个入口。
## @param monsters 本场战斗生成的怪物数组；为空时不覆盖战斗场景导出值。
## @return 尚未加入场景树的战斗场景根节点。
func _create_battle_instance(battle_deck: Array[Resource], monsters: Array[Resource]) -> Node:
	var battle_scene: PackedScene = load(BATTLE_SCENE_PATH) as PackedScene
	var battle_instance: Node = battle_scene.instantiate()
	# 战斗坐标不能直接作为地图掉落坐标，由独立收集器在胜利时使用玩家世界位置投放。
	var loot_collector: Node = BATTLE_LOOT_COLLECTOR.new()
	loot_collector.call("Configure", _board_controller, _player_char)
	battle_instance.add_child(loot_collector)
	battle_instance.set("starting_deck_data", battle_deck)
	if monsters != null and monsters.size() > 0:
		battle_instance.set("starting_monster_data", monsters)

	return battle_instance


## 切换探索画面和角色控制，保留背包、合成和暂停菜单所在的共用 HUD。
##
## @param visible 是否显示世界视图。
## @return 无返回值。
func _set_world_view_visible(visible: bool) -> void:
	_set_canvas_item_visible(BoardControllerPath, visible)
	_set_canvas_item_visible(MapSystemPath, visible)
	_set_canvas_layer_visible(MapCanvasLayerPath, visible)
	# 隐藏角色并停止移动状态机；只藏精灵会让键盘输入继续推动角色和探索相机。
	if is_instance_valid(_player_char):
		if not visible:
			_player_process_mode = _player_char.process_mode
			_player_was_visible = _player_char.visible
			_player_char.process_mode = Node.PROCESS_MODE_DISABLED
			_player_char.hide()
		else:
			_player_char.process_mode = _player_process_mode
			_player_char.visible = _player_was_visible
	var world_status: CanvasItem = get_node_or_null(WorldStatusPath) as CanvasItem
	if world_status != null:
		if not visible:
			_world_status_was_visible = world_status.visible
		world_status.visible = _world_status_was_visible if visible else false


## 切换一个 CanvasItem 节点的可见性。
##
## @param path 相对本节点的节点路径。
## @param visible 是否显示。
## @return 无返回值。
func _set_canvas_item_visible(path: NodePath, visible: bool) -> void:
	var node: CanvasItem = get_node(path) as CanvasItem
	if node == null:
		return

	node.visible = visible


## 切换一个 CanvasLayer 节点的可见性。
##
## @param path 相对本节点的节点路径。
## @param visible 是否显示。
## @return 无返回值。
func _set_canvas_layer_visible(path: NodePath, visible: bool) -> void:
	var node: CanvasLayer = get_node(path) as CanvasLayer
	if node == null:
		return

	node.visible = visible


## 播放一次过场淡出并保持全黑，直到战斗或探索画面完成装配后再淡入。
##
## @return 无返回值。
func _fade_out() -> void:
	await _run_screen_transition("fade_out", &"fade_complete", [true])


## 播放一次过场淡入并等待完成信号。
##
## @return 无返回值。
func _fade_in() -> void:
	await _run_screen_transition("fade_in", &"fade_in_complete")


## 调用过场 Autoload 的指定方法并等待对应完成信号。
##
## @param method_name 过场方法名，例如 fade_out。
## @param completed_signal 对应的完成信号名。
## @param arguments 传给过场方法的参数；淡出时传入保持黑幕标记。
## @return 无返回值；过场缺失或未实现该方法时立即返回。
func _run_screen_transition(method_name: String, completed_signal: StringName, arguments: Array = []) -> void:
	if _screen_transitions == null or not is_instance_valid(_screen_transitions):
		return
	if not _screen_transitions.has_method(method_name):
		return

	# 先建立一次性连接再发起过场，避免极短动画在连接之前就发出完成信号。
	var state: Dictionary = {"done": false}
	var on_completed: Callable = func() -> void:
		state["done"] = true
	_screen_transitions.connect(completed_signal, on_completed, CONNECT_ONE_SHOT)
	_screen_transitions.callv(method_name, arguments)
	while not bool(state["done"]) and not _is_run_ending():
		await get_tree().process_frame
	# 死亡会暂停动画；取消这一等待，避免旧异步流程永远挂在暂停的世界上。
	if _screen_transitions.is_connected(completed_signal, on_completed):
		_screen_transitions.disconnect(completed_signal, on_completed)


## 读取卡牌上的跨语言 RefCounted 返回值，等价旧 C# card.Call(...) as RefCounted。
##
## @param card 棋盘卡视图；允许为空。
## @param method_name 卡牌上返回 RefCounted 的方法名。
## @return 返回的对象；卡牌缺失、方法缺失或返回类型不符时返回 null。
func _read_ref_counted_property(card: Node2D, method_name: String) -> RefCounted:
	if card == null or not is_instance_valid(card):
		return null
	if not card.has_method(method_name):
		return null

	var value: Variant = card.call(method_name)
	if value is RefCounted:
		return value

	return null


## 读取地形实例上的地形配置资源，等价旧 C# TerrainInstanceProtocol.ReadTerrainData。
##
## @param terrain 地形实例；允许为空。
## @return 地形配置资源；缺失或类型不符时返回 null。
func _read_terrain_data(terrain: RefCounted) -> Resource:
	if terrain == null:
		return null

	var value: Variant = terrain.get("TerrainData")
	if value is Resource:
		return value

	return null


## 读取地形卡指向的交互行为资源。
##
## @param terrain 地形实例；允许为空。
## @return InteractionBehavior 资源；配置为空或字段缺失时返回 null。
func _get_terrain_interaction(terrain: RefCounted) -> Resource:
	var terrain_data: Resource = _read_terrain_data(terrain)
	if terrain_data == null:
		return null

	var value: Variant = terrain_data.get("InteractionBehavior")
	if value is Resource:
		return value

	return null


## 读取资源上的字符串字段。
##
## @param resource 目标资源；允许为空。
## @param field_name 字段名。
## @return 字符串字段值；缺失或类型不符时返回空字符串。
func _read_string_field(resource: Resource, field_name: String) -> String:
	if resource == null:
		return ""

	var value: Variant = resource.get(field_name)
	if value is String:
		return value

	return ""


## 读取交互资源本次占用的行动值，等价旧 C# GetInteractionActionPointCost。
##
## @param interaction 地形交互资源；允许为空。
## @return 实际消耗的行动值；不可用或配置无效时返回 0。
func _get_interaction_action_point_cost(interaction: Resource) -> int:
	if _is_reusable_gathering(interaction):
		return _get_reusable_effective_time_cost(interaction, _get_gameplay_equipment())
	if interaction == null:
		return 0
	if interaction.has_method("get_effective_time_cost"):
		var gathering_cost: Variant = interaction.call("get_effective_time_cost", _get_gameplay_equipment())
		if gathering_cost is int or gathering_cost is float:
			return maxi(int(gathering_cost), 0)

	var value: Variant = interaction.get("TimeCost")
	if value is int or value is float:
		return maxi(0, int(value))

	return 0


## 判断资源是否为旧 C# 或新 GDScript 可重复采集交互。
##
## 只按方法协议判定：旧 C# 垫片暴露 PascalCase 方法名，生产 GDScript 暴露 snake_case。
## 刻意不引用 C# 类型名 —— 语言身份判定会让脚本在 C# 垫片退役后直接解析失败。
##
## @param interaction 地形交互资源；允许为空。
## @return 资源实现了可重复采集 API 时返回 true。
func _is_reusable_gathering(interaction: Resource) -> bool:
	if interaction == null:
		return false

	# 一次性采集也查询有效耗时，只有同时具备次数可用性接口才属于可重复采集。
	var has_time_method := interaction.has_method(REUSABLE_GATHERING_CS_METHODS[REUSABLE_GATHERING_TIME_COST_INDEX]) \
		or interaction.has_method(REUSABLE_GATHERING_GD_METHODS[REUSABLE_GATHERING_TIME_COST_INDEX])
	var has_harvest_method := interaction.has_method(REUSABLE_GATHERING_CS_METHODS[REUSABLE_GATHERING_CAN_HARVEST_INDEX]) \
		or interaction.has_method(REUSABLE_GATHERING_GD_METHODS[REUSABLE_GATHERING_CAN_HARVEST_INDEX])
	return has_time_method and has_harvest_method


## 解析可重复采集协议要调用的方法名。
##
## 优先 PascalCase（旧 C# 垫片），否则用 snake_case（生产 GDScript）；用方法名探测
## 取代语言身份判定，让两种实现共用同一调用点。
##
## @param interaction 已确认为可重复采集的资源。
## @param index 协议数组下标：0 = 有效耗时，1 = 可采集判定。
## @return 实际需要调用的方法名。
func _resolve_reusable_gathering_method(interaction: Resource, index: int) -> StringName:
	if interaction.has_method(REUSABLE_GATHERING_CS_METHODS[index]):
		return REUSABLE_GATHERING_CS_METHODS[index]

	return REUSABLE_GATHERING_GD_METHODS[index]


## 调用两种语言实现的可重复采集有效耗时 API。
##
## @param interaction 可重复采集交互资源。
## @param equipment 当前玩家装备组件。
## @return 输入开始时应使用的有效采集耗时。
func _get_reusable_effective_time_cost(interaction: Resource, equipment: Node) -> int:
	return int(interaction.call(
		_resolve_reusable_gathering_method(interaction, REUSABLE_GATHERING_TIME_COST_INDEX),
		equipment
	))


## 调用两种语言实现的可重复采集可用性 API。
##
## @param interaction 可重复采集交互资源。
## @param terrain 地形实例。
## @param total_time_passed 当前游戏总时间点数。
## @return 资源仍可采集时返回 true。
func _can_harvest(interaction: Resource, terrain: RefCounted, total_time_passed: int) -> bool:
	return bool(interaction.call(
		_resolve_reusable_gathering_method(interaction, REUSABLE_GATHERING_CAN_HARVEST_INDEX),
		terrain,
		total_time_passed
	))


## 读取时间系统累计时间；缺失或类型不符时返回 0。
##
## @return 当前游戏总时间点数或 0。
func _get_current_total_time() -> int:
	if _time_system == null or not is_instance_valid(_time_system):
		return 0

	var value: Variant = _time_system.get("TotalTimePassed")
	if value is int or value is float:
		return int(value)

	return 0


## 从 GDScript GameplayPort 读取当前玩家节点。
##
## @return 生产玩家实例；属性缺失或类型不符时返回 null。
func _get_gameplay_player() -> Node:
	if _gameplay_port == null or not is_instance_valid(_gameplay_port):
		return null

	var value: Variant = _gameplay_port.get("Player")
	if value is Node:
		return value

	return null


## 读取生产玩家身上的装备组件节点。
##
## @return 装备组件节点；玩家缺失或字段缺失时返回 null。
func _get_gameplay_equipment() -> Node:
	var player: Node = _get_gameplay_player()
	if player == null:
		return null

	var value: Variant = player.get("Equipment")
	if value is Node:
		return value

	return null


## 调用 GameplayPort 的稳定卡组方法，并显式过滤 GDScript 动态数组。
##
## @return 保持顺序和 Resource 身份的技能卡数组。
func _get_player_skill_cards() -> Array[Resource]:
	var cards: Array[Resource] = []
	if _gameplay_port == null or not is_instance_valid(_gameplay_port):
		return cards
	if not _gameplay_port.has_method("GetPlayerSkillCards"):
		return cards

	var raw_cards: Variant = _gameplay_port.call("GetPlayerSkillCards")
	if raw_cards is Array:
		return _convert_skill_cards(raw_cards)

	return cards


## 将 GDScript 技能卡数组过滤为战斗层要求的通用 Resource 数组。
##
## @param raw_cards GameplayPort 信号或方法返回的动态数组。
## @return 过滤无效元素后保持原顺序和 Resource 身份的数组。
func _convert_skill_cards(raw_cards: Array) -> Array[Resource]:
	var cards: Array[Resource] = []
	for value: Variant in raw_cards:
		if value is Resource and (value as Resource).has_method("ApplyEffect"):
			cards.append(value as Resource)

	return cards


## 将 GDScript 怪物数组过滤为战斗层要求的强类型数组，等价旧 C# MonsterDataProtocol.FilterMonsters。
##
## @param raw_monsters GameplayPort 信号返回的动态数组；允许为空或非数组。
## @return 过滤无效元素后保持原顺序和 Resource 身份的怪物数组。
func _convert_monsters(raw_monsters: Variant) -> Array[Resource]:
	var monsters: Array[Resource] = []
	if not (raw_monsters is Array):
		return monsters

	for value: Variant in raw_monsters:
		if _is_monster_data(value):
			monsters.append(value as Resource)

	return monsters


## 判断资源是否为旧 C# MonsterData 或迁移后的 GDScript 怪物数据。
##
## 两侧实现共用同一组导出字段，因此判定只扫字段面（属性表）。
##
## @param value 待判断的动态值。
## @return 属于两种怪物数据实现之一时返回 true。
func _is_monster_data(value: Variant) -> bool:
	if not (value is Resource):
		return false

	var resource: Resource = value
	var present: Dictionary = {}
	for property: Dictionary in resource.get_property_list():
		present[StringName(property.get("name", ""))] = true

	for field: StringName in MONSTER_DATA_REQUIRED_FIELDS:
		if not present.has(field):
			return false

	return true


## 把动态值转换为 StringName，兼容 String 与 StringName 两种封送结果。
##
## @param value 动态值。
## @return 对应的 StringName；无法转换时返回空 StringName。
func _to_string_name(value: Variant) -> StringName:
	if value is StringName:
		return value
	if value is String:
		return StringName(value)

	return &""


## 生成交互资源的可读名称，用于迁移期日志与报错文本。
##
## @param resource 交互资源；允许为空。
## @return GDScript/C# 脚本文件名，缺失时返回资源的原生类名。
func _interaction_display_name(resource: Resource) -> String:
	if resource == null:
		return ""

	var resource_script: Script = resource.get_script() as Script
	if resource_script != null and not resource_script.resource_path.is_empty():
		return resource_script.resource_path.get_file().get_basename()

	return resource.get_class()
