extends Control
## 集市只在实际到达的房间显示。面板维护选择与暂停，库存、区域和限次均由交易节点校验。

## 场景中的独立交易组件，便于让测试和界面走同一笔交易。
const EXCHANGE = preload("res://core/market/market_exchange.gd")
## 与正式暂停菜单和地图共用暂停所有权协议。
const PAUSE_GROUP: StringName = &"ui_pause_owners"
## 米纸上的常规选项使用深褐字，选中项以朱砂边框和暖色底突出。
const COLORS: Array[Color] = [Color("f4dfb7"), Color("ffedbe"), Color("ffcd8c"), Color("c8ad86")]
## 边框顺序与底色一致，领取材料和区域页签都保留选中反馈。
const BORDERS: Array[Color] = [Color("ae835d"), Color("98562e"), Color("a33f24"), Color("ae8867")]

## 绑定本局交易节点，未绑定则不展示入口，需在进入场景前设置。
@export var exchange: EXCHANGE
## 世界交互协调器，负责确认当前不在战斗或转场中，开局绑定。
@export var coordinator: Node
## 现有背包、仓库和制作的父容器，有窗口打开时隐藏入口，开局绑定。
@export var overlay: Control

## 当前浏览的区域，初始为空，打开时默认选择当地。
var _region: EXCHANGE.STOCK
## 待付原料，默认选持有最多的一种，避免自动选择稀缺材料。
var _payment: Resource
## 玩家明确点选的目标原料，换境时清空，防止误换。
var _wanted: Resource
## 只有本窗口成功接管暂停后才允许释放，初始未接管。
var _owns_pause: bool = false
## 四种选项底板只创建一次，共享只读样式，避免每次换页重复构造。
var _styles: Array[StyleBoxFlat] = []

## HUD 上的换料入口，只在正式集市且可操作世界时可见。
@onready var _visit: Button = %Visit
## 占满视口的模态遮罩，默认隐藏，打开时接收背景点击。
@onready var _curtain: Control = %Curtain
## 待交付材料按钮的容器，每次开市重建。
@onready var _payments: GridContainer = %Payments
## 待换入材料按钮的容器，切换区域后重建。
@onready var _goods: GridContainer = %Goods
## 已到达和未到达区域的页签容器。
@onready var _regions: HBoxContainer = %Regions
## 只有交易节点校验通过才能点击的提交按钮。
@onready var _confirm: Button = %Confirm


func _ready() -> void:
	if exchange == null or coordinator == null or overlay == null:
		set_process(false)
		return
	for i: int in COLORS.size():
		# 一个样式对应一个状态，创建后只由按钮引用。
		var tile := StyleBoxFlat.new()
		tile.bg_color = COLORS[i]
		tile.border_color = BORDERS[i]
		tile.set_border_width_all(2)
		tile.set_corner_radius_all(4)
		tile.content_margin_left = 7.0
		tile.content_margin_right = 7.0
		tile.anti_aliasing = false
		_styles.append(tile)
	_visit.pressed.connect(_open)
	%Leave.pressed.connect(_close)
	_confirm.pressed.connect(_trade)
	exchange.market_changed.connect(_on_market_changed)
	add_to_group(PAUSE_GROUP)
	_on_market_changed()


func _exit_tree() -> void:
	if is_instance_valid(exchange) and exchange.market_changed.is_connected(_on_market_changed):
		exchange.market_changed.disconnect(_on_market_changed)
	_release_pause()


func _on_market_changed() -> void:
	set_process(exchange.current != null)
	_visit.text = "集市  %d/%d" % [exchange.remaining(), exchange.trade_limit]
	_visit.visible = _can_open()
	if _curtain.visible:
		if exchange.current == null:
			_close()
		else:
			_refresh()


func _process(_delta: float) -> void:
	_visit.visible = _can_open()


func _can_open() -> bool:
	if exchange.current == null or _owns_pause or not coordinator.CanUseWorld():
		return false
	for pane: Node in overlay.get_children():
		if pane is Control and pane.is_visible_in_tree():
			return false
	return true


func _open() -> void:
	if not _can_open():
		return
	_owns_pause = true
	get_tree().paused = true
	_visit.hide()
	_curtain.show()
	_region = exchange.current
	_payment = null
	_wanted = null
	%MarketName.text = _region.region_name + "集市"
	%GiveTitle.text = "交出 %d 份" % exchange.price
	%Source.text = _region.region_name + "原料  ·  持有数"
	_clear(_regions)
	for stock: EXCHANGE.STOCK in exchange.stocks:
		if stock == null:
			continue
		# 灰色页签保留路线顺序，不展示未到达区域的物品。
		var tab: Button = _choice(_regions, Vector2(58, 35))
		tab.text = stock.region_name
		tab.disabled = not exchange.has_visited(stock)
		tab.tooltip_text = "抵达后可换取" if tab.disabled else ""
		tab.set_meta("stock", stock)
		tab.pressed.connect(_switch_region.bind(stock))
	for item: Resource in _region.materials:
		if exchange.count(item) > exchange.count(_payment):
			_payment = item
	_fill_items(_payments, _region, true)
	_switch_region(_region)


func _input(event: InputEvent) -> void:
	if not _owns_pause:
		return
	if event.is_action_pressed(&"pause_game"):
		_close()
		get_viewport().set_input_as_handled()
	elif (event.is_action(&"open_map") or event.is_action(&"toggle_inventory")
			or event.is_action(&"toggle_crafting")):
		get_viewport().set_input_as_handled()


func _close() -> void:
	_curtain.hide()
	_release_pause()


## 无参数，向其他暂停窗口声明是否仍需要维持暂停，返回本窗口的持有状态。
func take_pause_release_ownership() -> bool:
	return _owns_pause


func _release_pause() -> void:
	if not _owns_pause:
		return
	_owns_pause = false
	# 结算或其他窗口已接管暂停时，当前窗口不能让角色提前恢复移动。
	var settlement := get_node_or_null("/root/SettlementManager")
	if settlement != null and settlement.is_run_ending():
		return
	for owner_node: Node in get_tree().get_nodes_in_group(PAUSE_GROUP):
		if (owner_node != self and owner_node.has_method("take_pause_release_ownership")
				and owner_node.take_pause_release_ownership()):
			return
	get_tree().paused = false


func _switch_region(stock: EXCHANGE.STOCK) -> void:
	if not exchange.has_visited(stock):
		return
	_region = stock
	_wanted = null
	for tab: Button in _regions.get_children():
		tab.set_pressed_no_signal(tab.get_meta("stock") == stock)
	_fill_items(_goods, stock, false)
	_refresh()


func _clear(container: Control) -> void:
	for child: Node in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _choice(container: Control, minimum: Vector2) -> Button:
	# 选择使用 Button 原生键鼠交互，尺寸由容器决定，全部选项复用样式。
	var button := Button.new()
	button.custom_minimum_size = minimum
	button.toggle_mode = true
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_color_override("font_color", Color("422619"))
	button.add_theme_color_override("font_hover_color", Color("82240f"))
	button.add_theme_color_override("font_hover_pressed_color", Color("82240f"))
	button.add_theme_color_override("font_focus_color", Color("422619"))
	button.add_theme_color_override("font_pressed_color", Color("82240f"))
	button.add_theme_color_override("font_disabled_color", Color("705944"))
	button.add_theme_stylebox_override("normal", _styles[0])
	button.add_theme_stylebox_override("hover", _styles[1])
	button.add_theme_stylebox_override("pressed", _styles[2])
	button.add_theme_stylebox_override("hover_pressed", _styles[2])
	button.add_theme_stylebox_override("disabled", _styles[3])
	container.add_child(button)
	return button


func _fill_items(grid: GridContainer, stock: EXCHANGE.STOCK, paying: bool) -> void:
	_clear(grid)
	for item: Resource in stock.materials:
		# 背包数量单独右对齐，减少切换与数量变化造成的文字跳动。
		var button: Button = _choice(grid, Vector2(151, 50))
		button.text = item.CardName
		button.icon = item.CardIcon
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_constant_override("icon_max_width", 28)
		button.set_meta("material", item)
		button.pressed.connect(_choose.bind(item, paying))
		# 交出与换入两侧均显示持有量，便于确认目标是否已经足够。
		var amount := Label.new()
		amount.name = "Amount"
		amount.mouse_filter = Control.MOUSE_FILTER_IGNORE
		amount.add_theme_font_size_override("font_size", 14)
		amount.add_theme_color_override("font_color", Color("702a11"))
		amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		button.add_child(amount)
		amount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		amount.offset_right = -9.0


func _choose(item: Resource, paying: bool) -> void:
	if paying:
		_payment = item
	else:
		_wanted = item
	_refresh()


func _refresh(receipt: String = "") -> void:
	for grid: GridContainer in [_payments, _goods]:
		for button: Button in grid.get_children():
			# 重新读取真实数量，选中状态由资源身份而非按钮顺序决定。
			var item: Resource = button.get_meta("material")
			button.set_pressed_no_signal(item == (_payment if grid == _payments else _wanted))
			button.get_node("Amount").text = str(exchange.count(item))
	%Quota.text = "本市剩余  %d / %d" % [exchange.remaining(), exchange.trade_limit]
	%Summary.text = "%s × %d   换   %s × 1" % [
		_payment.CardName if _payment != null else "选择原料", exchange.price,
		_wanted.CardName if _wanted != null else "选择材料"]
	# 失败原因与提交共享同一套校验，避免上次的成功提示掩盖新一笔的限制。
	var reason: String = exchange.block_reason(_payment, _wanted)
	_confirm.disabled = not reason.is_empty()
	if not receipt.is_empty() and not reason.is_empty():
		receipt += "   ·   "
	%Hint.text = receipt + reason if not (receipt + reason).is_empty() else "兑换后直接放入背包"


func _trade() -> void:
	if not _owns_pause or _confirm.disabled or exchange.current == null:
		return
	_confirm.disabled = true
	if exchange.try_exchange(_payment, _wanted):
		_refresh("已换得 %s × 1" % _wanted.CardName)
	else:
		_refresh()
