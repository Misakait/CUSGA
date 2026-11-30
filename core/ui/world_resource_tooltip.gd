extends Node

## 把棋盘资源悬停接到现有详情面板，只展示信息，不执行采集或拾取。

const ITEM_DATA = preload("res://resources/item/item_data_compat.gd")

## 转发卡片悬停、离开和移除事件的棋盘控制器路径。
@export var BoardControllerPath: NodePath = ^"../../BoardSystem/BoardController"
## 提供探索状态判定的协调器路径。
@export var CoordinatorPath: NodePath = ^"../WorldInteractionCoordinator"
## 已有共享详情面板路径；沿用该面板的延迟、字体、样式和屏幕边界处理。
@export var TooltipPanelPath: NodePath = ^"../../UI/HUDLayer/HUDRoot/TooltipPanel"
## 提供当前装备的玩家节点路径，只用于展示实际采集耗时。
@export var PlayerPath: NodePath = ^"../../Player"

var _board: Node = null
var _coordinator: Node = null
var _panel: TooltipPanel = null
var _player: Node = null
var _hovered_card: Node2D = null
var _request_id: int = -1
var _shown_content: Dictionary = {}


## 无参数，无返回值；订阅已有棋盘信号，避免各张资源卡另建详情面板。
func _ready() -> void:
	_board = get_node_or_null(BoardControllerPath)
	_coordinator = get_node_or_null(CoordinatorPath)
	_panel = get_node_or_null(TooltipPanelPath) as TooltipPanel
	_player = get_node_or_null(PlayerPath) if not PlayerPath.is_empty() else null
	if _board == null or _coordinator == null or _panel == null:
		return
	_board.connect("CardHoverStarted", _on_hover_started)
	_board.connect("CardHoverEnded", _on_hover_ended)
	_board.connect("CardRemoved", _on_hover_ended)


## 无参数，无返回值；离开场景时只取消本组件拥有的提示。
func _exit_tree() -> void:
	_clear_hover()
	if is_instance_valid(_board):
		for binding: Array in [["CardHoverStarted", _on_hover_started], ["CardHoverEnded", _on_hover_ended], ["CardRemoved", _on_hover_ended]]:
			if _board.is_connected(binding[0], binding[1]):
				_board.disconnect(binding[0], binding[1])


## 检查目标存活和探索状态，并在次数或恢复时间变化后更新已经显示的内容。
## @param _delta 帧间隔秒数；延迟计时由已有详情面板负责。
## @return 无返回值。
func _process(_delta: float) -> void:
	if _hovered_card == null:
		return
	if not is_instance_valid(_hovered_card):
		_clear_hover()
		return
	if not _can_inspect(_hovered_card):
		_clear_hover()
		return
	# 共享面板也服务背包和技能卡。请求编号改变意味着别人接管，不能替别人隐藏或刷新。
	if not is_instance_valid(_panel) or _panel._request_id != _request_id:
		_hovered_card = null
		_request_id = -1
		return
	if _panel._pending_show or not _panel._is_visible:
		return
	var content: Dictionary = _describe_card(_hovered_card)
	if content != _shown_content:
		_panel.show_tooltip_now(content.title, content.description)
		_request_id = _panel._request_id
		_shown_content = content


func _on_hover_started(card: Node2D) -> void:
	if card == _hovered_card:
		return
	_clear_hover()
	if not _can_inspect(card) or not is_instance_valid(_panel):
		return
	_hovered_card = card
	_shown_content = _describe_card(card)
	# 切换目标也从头等待，不能因上一张卡已显示就跳过悬停延迟。
	_panel.hide_tooltip()
	_panel.show_tooltip(_shown_content.title, _shown_content.description)
	_request_id = _panel._request_id


func _on_hover_ended(card: Node2D) -> void:
	if card == _hovered_card:
		_clear_hover()


func _clear_hover() -> void:
	if is_instance_valid(_panel) and _panel.is_inside_tree() and _panel._request_id == _request_id:
		_panel.hide_tooltip()
	_hovered_card = null
	_request_id = -1
	_shown_content = {}


func _can_inspect(card: Node2D) -> bool:
	if not is_instance_valid(card) or card.is_queued_for_deletion() or not card.is_visible_in_tree():
		return false
	if not is_instance_valid(_coordinator) or not _coordinator.call("CanUseWorld"):
		return false
	# 覆盖在地图上的菜单拥有鼠标，防止世界详情盖住正在浏览的界面。
	if get_viewport().gui_get_hovered_control() != null:
		return false
	if card.has_method("IsLootCard") and card.call("IsLootCard"):
		return bool(card.call("IsPickupAvailable"))
	return card.has_method("GetTerrainInstanceOrNull") and card.call("GetTerrainInstanceOrNull") != null


func _describe_card(card: Node2D) -> Dictionary:
	var data: Resource = card.call("GetCardData")
	var title: String = ITEM_DATA.get_display_name(data)
	var description: String = ITEM_DATA.get_display_description(data, "暂无描述")
	var details: PackedStringArray = []
	var terrain: RefCounted = card.call("GetTerrainInstanceOrNull")
	if terrain == null:
		var stack: RefCounted = card.call("GetLootStackOrNull")
		details.append("数量：%d" % int(stack.get("Amount")))
		details.append("靠近后自动拾取")
	else:
		var behavior: Resource = data.get("InteractionBehavior")
		if behavior is ReusableGatheringInteraction:
			var remaining: int = int(terrain.get("RemainingGatheringCount"))
			if remaining == 0:
				var time: Node = get_node_or_null("/root/TimeSystem")
				var now: int = int(time.get("TotalTimePassed")) if time != null else 0
				details.append("状态：恢复中")
				details.append("距离恢复：%d 行动值" % maxi(0, int(terrain.get("RefreshReadyTotalTime")) - now))
			else:
				details.append("状态：可采集")
				details.append("剩余采集：%d/%d 次" % [int(behavior.MaxHarvestCount) if remaining < 0 else remaining, int(behavior.MaxHarvestCount)])
		if behavior is GatheringInteraction or behavior is ReusableGatheringInteraction:
			var equipment: Object = _player.get("Equipment") if is_instance_valid(_player) else null
			details.append("本次采集消耗：%d 行动值" % behavior.get_effective_time_cost(equipment))
	return {"title": title, "description": description + "\n\n" + "\n".join(details)}
