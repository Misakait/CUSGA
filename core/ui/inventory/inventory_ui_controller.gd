extends Control

## 新美术背包场景的根 Controller。
## 根节点只协调生命周期、依赖和跨区域快捷操作；容量、装备和卡组规则仍由组件 Model 负责。

const ITEM_TOOLTIP_PRESENTER_SCRIPT: GDScript = preload("res://core/ui/item_tooltip_presenter.gd")
const TOOLTIP_PANEL_SCENE: PackedScene = preload("res://scenes/ui_scenes/TooltipPanel.tscn")
const EQUIPMENT_TYPES: GDScript = preload("res://core/constants/equipment_types.gd")
const UI_MOTION = preload("res://core/ui/transitions/ui_transition.gd")

## Shift 单击快捷类型；数值保持旧协议。
const SHORTCUT_SHIFT_CLICK: int = 0
## Alt 单击快捷类型；数值保持旧协议。
const SHORTCUT_ALT_CLICK: int = 1
## 建筑放置菜单项标识。
const ACTION_PLACE_BUILDING: int = 1
const ACTION_USE_CONSUMABLE: int = 2
## 与放置、使用的菜单编号分离，放下整组无需消耗行动值。
const ACTION_DROP_STACK: int = 3
const CONSUMABLE_SERVICE: GDScript = preload("res://core/items/consumable_service.gd")
var _consumable_service: RefCounted = CONSUMABLE_SERVICE.new()
const SETTINGS_SECTION: String = "inventory"
const SHOW_SELECTED_INFO_KEY: String = "show_selected_item_info"

## GameplayPort 相对路径；由 Main.tscn 实例覆盖。
@export var GameplayPortPath: NodePath
## HUDRoot 下共享 TooltipPanel 的相对路径。
@export var TooltipPanelPath: NodePath = NodePath("../../TooltipPanel")

var _attribute_summary: Node = null
var _slot_grid: GridContainer = null
var _equipment_slot_grid: GridContainer = null
var _deck_slot_grid: GridContainer = null
var _gameplay_port: Node = null
var _crafting_button: Button = null
var _inventory_section: Node = null
var _equipment_section: Node = null
var _deck_section: Node = null
var _tooltip_presenter: RefCounted = ITEM_TOOLTIP_PRESENTER_SCRIPT.call("Empty") as RefCounted
var _tooltip_panel: Node = null
var _selected_tooltip_panel: TooltipPanel = null
var _selected_tooltip_presenter: RefCounted = ITEM_TOOLTIP_PRESENTER_SCRIPT.call("Empty") as RefCounted
var _displayed_selected_slot: ItemSlot = null
var _displayed_selected_item: Resource = null
var _displayed_hover_slot: ItemSlot = null
var _displayed_hover_item: Resource = null
var _player_inventory: Node = null
var _equipment: Node = null
var _battle_deck: Node = null
var _settings_manager: Node = null
var _show_selected_item_info: bool = true
var _selected_slot: ItemSlot = null
var _hovered_slot: ItemSlot = null
var _suppressed_hover_slot: ItemSlot = null

## 兼容旧测试和迁移期调用方的三个视图数组。
var _slot_views: Array = []
var _equipment_slot_views: Array = []
var _deck_slot_views: Array = []

var _item_action_menu: PopupMenu = null
var _menu_item: Resource = null
var _menu_slot_index: int = -1
## 菜单打开时的完整堆叠副本，用来拒绝已变化的旧请求，菜单关闭时清除。
var _menu_stack: RefCounted = null
## 普通物品单击仍展示详情，选中后通过与刻印并列的入口放下整组。
var _drop_button: Button = null
## 在点选时保存物品、数量和随机词条。换位或合并后清空，避免按钮误放同格的新物品。
var _drop_selection: RefCounted = null
var _motion: UI_MOTION = null

## 解析新场景节点，连接请求并保持初始隐藏。
func _ready() -> void:
	_motion = UI_MOTION.new()
	_motion.name = "PanelTransition"
	add_child(_motion)
	_motion.setup([self], 0.02, 0.22, 0.0, UI_MOTION.MotionStyle.SOFT_SCALE)
	_slot_grid = get_node_or_null("Item/ScrollContainer/SlotGrid") as GridContainer
	_equipment_slot_grid = get_node_or_null("PlayerShow/ScrollContainer/EquipmentSlotGrid") as GridContainer
	_deck_slot_grid = get_node_or_null("Deck/ScrollContainer/DeckSlotGrid") as GridContainer
	_inventory_section = _slot_grid
	_equipment_section = _equipment_slot_grid
	_deck_section = _deck_slot_grid
	_attribute_summary = get_node_or_null("Other/AttributeSummaryUI")
	_gameplay_port = get_node_or_null(GameplayPortPath) if not GameplayPortPath.is_empty() else null
	_tooltip_panel = get_node_or_null(TooltipPanelPath)
	_tooltip_presenter = ITEM_TOOLTIP_PRESENTER_SCRIPT.new(_tooltip_panel)
	if _tooltip_panel != null:
		# 固定提示与全局悬停提示并存，仍复用同一个 TooltipPanel 场景和 Presenter 协议。
		_selected_tooltip_panel = TOOLTIP_PANEL_SCENE.instantiate() as TooltipPanel
		_selected_tooltip_panel.name = "InventorySelectedTooltipPanel"
		# 自己拥有固定面板，避免场景父节点在建立子节点期间拒绝添加兄弟节点。
		add_child(_selected_tooltip_panel)
		# 这个实例只归背包所有，不能被其它全局悬停组件当成共享提示框选中。
		_selected_tooltip_panel.remove_from_group("tooltip_panel")
		_selected_tooltip_presenter = ITEM_TOOLTIP_PRESENTER_SCRIPT.new(_selected_tooltip_panel)
	_settings_manager = get_node_or_null(^"/root/SettingsManager")
	if _settings_manager != null:
		var saved_value: Variant = _settings_manager.call("get_setting", SETTINGS_SECTION, SHOW_SELECTED_INFO_KEY, true)
		_show_selected_item_info = saved_value if saved_value is bool else true
		_connect_signal(_settings_manager, &"setting_changed", Callable(self, "_on_setting_changed"))
	_item_action_menu = PopupMenu.new()
	_item_action_menu.name = "ItemActionMenu"
	# 右键菜单是独立窗口，需单独指定字体和底板，避免影响背包中的其它面板。
	_item_action_menu.add_theme_font_override("font", preload("res://res/font/Uranus_Pixel_11Px.ttf"))
	_item_action_menu.add_theme_font_size_override("font_size", 20)
	_item_action_menu.add_theme_stylebox_override("panel", preload("res://res/UI/journey/slate.tres"))
	_item_action_menu.add_theme_stylebox_override("hover", preload("res://res/UI/journey/inset.tres"))
	_item_action_menu.add_theme_color_override("font_hover_color", Color("#943822"))
	_item_action_menu.add_theme_color_override("font_color", Color("#43281d"))
	_item_action_menu.add_theme_constant_override("v_separation", 10)
	add_child(_item_action_menu)
	_item_action_menu.id_pressed.connect(_on_item_action_selected)
	_item_action_menu.popup_hide.connect(_refresh_tooltip)
	visibility_changed.connect(_on_panel_visibility_changed)
	var close_button: Button = get_node_or_null("CloseButton") as Button
	if close_button != null and not close_button.pressed.is_connected(Close):
		close_button.pressed.connect(Close)
	_crafting_button = get_node_or_null("CraftingButton") as Button
	if _crafting_button != null and not _crafting_button.pressed.is_connected(_on_crafting_button_pressed):
		_crafting_button.pressed.connect(_on_crafting_button_pressed)
	if _crafting_button != null:
		# 与合成入口共用背包生命周期，刻印面板只接收库存协议。
		var imprint_button := Button.new()
		imprint_button.name = "ImprintButton"
		imprint_button.text = "刻印"
		# 两个动态入口沿用场景里合成按钮的字体、采样和间距，避免回退到引擎默认灰色。
		var spacing := Vector2(_crafting_button.size.x + 12, 0)
		imprint_button.position = _crafting_button.position - spacing
		imprint_button.size = _crafting_button.size
		imprint_button.theme = _crafting_button.theme
		imprint_button.texture_filter = _crafting_button.texture_filter
		imprint_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		imprint_button.add_theme_font_size_override("font_size", _crafting_button.get_theme_font_size("font_size"))
		add_child(imprint_button)
		imprint_button.pressed.connect(_on_imprint_button_pressed)
		_drop_button = Button.new()
		_drop_button.name = "DropStackButton"
		_drop_button.text = "放下整组"
		_drop_button.tooltip_text = "选择背包中的物品放在脚边，离开后靠近可捡回"
		_drop_button.size = imprint_button.size
		_drop_button.position = imprint_button.position - spacing
		_drop_button.theme = _crafting_button.theme
		_drop_button.texture_filter = _crafting_button.texture_filter
		_drop_button.add_theme_font_size_override("font_size", _crafting_button.get_theme_font_size("font_size"))
		_drop_button.disabled = true
		add_child(_drop_button)
		_drop_button.pressed.connect(_on_drop_pressed)
	_connect_signal(_gameplay_port, &"InventoryToggleRequested", Callable(self, "_handle_inventory_toggle_request"))
	_connect_signal(_gameplay_port, &"InventoryNodeToggleRequested", Callable(self, "_handle_inventory_toggle_request"))
	for section in [_inventory_section, _equipment_section, _deck_section]:
		_connect_signal(section, &"slot_clicked", Callable(self, "_on_slot_clicked"))
	hide()

## 响应 GameplayPort 的背包切换请求。
## @param inventory 请求展示的玩家库存组件。
func _handle_inventory_toggle_request(inventory: Node) -> void:
	if inventory == null:
		push_error("InventoryUIController 收到空 InventoryComponent。")
		return
	# 退场结束前面板仍可见，切换必须读目标状态，才能在连按时反向展开。
	if _motion.is_open_requested() or (visible and not _motion.is_animating()):
		Close()
	else:
		Open(inventory)

## 绑定 Model、刷新三个区域并弹出背包。
## @param inventory 玩家库存组件。
## @return 无。
func Open(inventory: Node) -> void:
	if inventory == null:
		push_error("InventoryUIController.Open 收到空 InventoryComponent。")
		return
	_bind_player_inventory(inventory)
	if _gameplay_port == null:
		push_error("InventoryUIController 未绑定 GameplayPort。")
		return
	var player: Variant = _gameplay_port.get("Player")
	if not (player is Object):
		push_error("InventoryUIController 未找到 Player。")
		return
	var attributes: Variant = (player as Object).get("Attributes")
	if _attribute_summary != null and _attribute_summary.has_method("Bind"):
		_attribute_summary.call("Bind", attributes)
	_bind_equipment((player as Object).get("Equipment") as Node)
	_bind_battle_deck(_gameplay_port.get("PlayerBattleDeck") as Node)
	if _equipment == null or _battle_deck == null:
		return
	_bind_sections()
	show()
	_motion.play_open(Callable(self, "_refresh_tooltip"))

## 收起背包，立即关闭物品菜单和提示，动画完成后隐藏。
## @return 无。
func Close() -> void:
	_close_then(Callable())

func _close_then(completed: Callable) -> void:
	if _motion.is_animating() and not _motion.is_open_requested():
		return
	_clear_item_menu()
	_clear_selection()
	if not visible:
		_motion.reset()
		if completed.is_valid():
			completed.call()
		return
	_motion.play_close(Callable(self, "_finish_close").bind(completed))

func _finish_close(completed: Callable) -> void:
	hide()
	if completed.is_valid():
		completed.call()

## 全屏覆盖面板（如刻印）关闭后，恢复背包显示与交互状态。
## 覆盖期间背包已执行 Close()，过渡层记录为“已关闭”；仅 show() 会让
## _can_interact() 继续拦截合成、槽位与提示，因此这里一并接管打开状态。
## 返回值：无。
func ResumeFromOverlay() -> void:
	if not is_instance_valid(_player_inventory):
		return
	show()
	if _motion != null:
		_motion.resume_open()
	_refresh_tooltip()

func _can_interact() -> bool:
	return is_visible_in_tree() and _motion != null \
		and _motion.is_open_requested() and not _motion.is_animating()

func _bind_sections() -> void:
	if _inventory_section != null and _inventory_section.has_method("Bind"):
		_inventory_section.call("Bind", _player_inventory, _tooltip_presenter, Callable(self, "_handle_slot_shortcut"), Callable(self, "_handle_slot_use"))
	if _equipment_section != null and _equipment_section.has_method("Bind"):
		_equipment_section.call("Bind", _equipment, _tooltip_presenter)
	if _deck_section != null and _deck_section.has_method("Bind"):
		_deck_section.call("Bind", _battle_deck, _tooltip_presenter, Callable(self, "_handle_slot_shortcut"))
	_rebind_inventory_slots()
	_rebind_equipment_slots()
	_rebind_deck_slots()

func _bind_player_inventory(inventory: Node) -> void:
	if _player_inventory == inventory:
		return
	_disconnect_signal(_player_inventory, &"InventoryChanged", Callable(self, "_on_inventory_changed"))
	_player_inventory = inventory
	_connect_signal(_player_inventory, &"InventoryChanged", Callable(self, "_on_inventory_changed"))

func _bind_equipment(equipment: Node) -> void:
	if equipment == null:
		push_error("InventoryUIController 未找到 EquipmentComponent。")
		return
	if _equipment == equipment:
		return
	_disconnect_signal(_equipment, &"EquipmentChanged", Callable(self, "_on_equipment_changed"))
	_equipment = equipment
	_connect_signal(_equipment, &"EquipmentChanged", Callable(self, "_on_equipment_changed"))

func _bind_battle_deck(battle_deck: Node) -> void:
	if battle_deck == null:
		push_error("InventoryUIController 未找到 BattleDeckComponent。")
		return
	if _battle_deck == battle_deck:
		return
	_disconnect_signal(_battle_deck, &"InventoryChanged", Callable(self, "_on_battle_deck_changed"))
	_battle_deck = battle_deck
	_connect_signal(_battle_deck, &"InventoryChanged", Callable(self, "_on_battle_deck_changed"))

## 兼容旧 Controller 的刷新入口。
func _rebind_inventory_slots() -> void:
	if _inventory_section != null and _inventory_section.has_method("Refresh"):
		_inventory_section.call("Refresh")
		_slot_views = _inventory_section.call("GetSlots") as Array
		_connect_slot_observers(_slot_views)

## 兼容旧 Controller 的刷新入口。
func _rebind_equipment_slots() -> void:
	if _equipment_section != null and _equipment_section.has_method("Refresh"):
		_equipment_section.call("Refresh")
		_equipment_slot_views = _equipment_section.call("GetSlots") as Array
		_connect_slot_observers(_equipment_slot_views)

## 兼容旧 Controller 的刷新入口。
func _rebind_deck_slots() -> void:
	if _deck_section != null and _deck_section.has_method("Refresh"):
		_deck_section.call("Refresh")
		_deck_slot_views = _deck_section.call("GetSlots") as Array
		_connect_slot_observers(_deck_slot_views)

func _on_inventory_changed() -> void:
	_clear_item_menu()
	_rebind_inventory_slots()
	if _drop_selection != null and not _matches_selection():
		_clear_selection()
	_refresh_tooltip()

func _on_equipment_changed() -> void:
	_rebind_equipment_slots()
	_refresh_tooltip()

func _on_battle_deck_changed() -> void:
	_rebind_deck_slots()
	_refresh_tooltip()

func _connect_slot_observers(slots: Array) -> void:
	for slot_value in slots:
		var slot: ItemSlot = slot_value as ItemSlot
		if slot == null:
			continue
		_connect_signal(slot, &"pointer_entered", Callable(self, "_on_slot_pointer_entered"))
		_connect_signal(slot, &"pointer_left", Callable(self, "_on_slot_pointer_left"))
		_connect_signal(slot, &"content_changed", Callable(self, "_on_slot_content_changed"))

func _on_slot_clicked(slot: ItemSlot) -> void:
	if not _is_slot_selected_in_its_section(slot):
		# 同格取消后仍位于鼠标下时，暂时压住该格的悬停提示，直到鼠标离开。
		if _hovered_slot == slot:
			_suppressed_hover_slot = slot
		if _selected_slot == slot:
			_selected_slot = null
	else:
		_selected_slot = slot
		_suppressed_hover_slot = null
	_drop_selection = null
	if is_instance_valid(_selected_slot) and _selected_slot.Inventory == _player_inventory \
			and not _stack_is_empty(_selected_slot.CurrentStack):
		_drop_selection = _selected_slot.CurrentStack.call("Duplicate")
	_refresh_tooltip()

func _on_slot_pointer_entered(slot: ItemSlot) -> void:
	_hovered_slot = slot
	_refresh_tooltip()

func _on_slot_pointer_left(slot: ItemSlot) -> void:
	if _hovered_slot == slot:
		_hovered_slot = null
	if _suppressed_hover_slot == slot:
		_suppressed_hover_slot = null
	_refresh_tooltip()

func _on_slot_content_changed(_slot: ItemSlot) -> void:
	if _slot == _displayed_selected_slot:
		_displayed_selected_item = null
	if _slot == _displayed_hover_slot:
		_displayed_hover_item = null
	_refresh_tooltip()

func _on_setting_changed(section: String, key: String, value: Variant) -> void:
	if section != SETTINGS_SECTION or key != SHOW_SELECTED_INFO_KEY:
		return
	_show_selected_item_info = value if value is bool else true
	_refresh_tooltip()

func _refresh_tooltip() -> void:
	if _drop_button != null:
		_drop_button.disabled = not _can_drop_selected()
	if not _can_interact() or (_item_action_menu != null and _item_action_menu.visible):
		_hide_selected_tooltip()
		_hide_hover_tooltip()
		return
	var selected_valid: bool = _show_selected_item_info and is_instance_valid(_selected_slot) and _selected_slot.item_data != null
	if selected_valid:
		var selected_item: Resource = _selected_slot.item_data
		if _displayed_selected_slot != _selected_slot or _displayed_selected_item != selected_item:
			_selected_tooltip_presenter.call("Show", _selected_slot.CurrentStack if _selected_slot.CurrentStack != null else selected_item)
			_displayed_selected_slot = _selected_slot
			_displayed_selected_item = selected_item
		if is_instance_valid(_selected_tooltip_panel):
			var slot_rect: Rect2 = _selected_slot.get_global_rect()
			_selected_tooltip_panel.set_fixed_anchor(slot_rect.position + Vector2(slot_rect.size.x, 0.0))
	else:
		_hide_selected_tooltip()
	# 悬停提示独立使用 HUD 的共享实例；固定选中提示不会因悬停切换而消失。
	var show_as_hover: bool = is_instance_valid(_hovered_slot) and _hovered_slot.item_data != null \
		and (_hovered_slot != _selected_slot or not selected_valid) \
		and _hovered_slot != _suppressed_hover_slot
	if show_as_hover:
		var hovered_item: Resource = _hovered_slot.item_data
		if _displayed_hover_slot != _hovered_slot or _displayed_hover_item != hovered_item:
			_tooltip_presenter.call("Show", _hovered_slot.CurrentStack if _hovered_slot.CurrentStack != null else hovered_item)
			_displayed_hover_slot = _hovered_slot
			_displayed_hover_item = hovered_item
	else:
		_hide_hover_tooltip()

func _is_slot_selected_in_its_section(slot: ItemSlot) -> bool:
	for section in [_inventory_section, _equipment_section, _deck_section]:
		if section != null and section.has_method("GetSelectedSlot") and section.call("GetSelectedSlot") == slot:
			return true
	return false

func _hide_selected_tooltip() -> void:
	if _displayed_selected_slot != null:
		_selected_tooltip_presenter.call("Hide")
	_displayed_selected_slot = null
	_displayed_selected_item = null

func _hide_hover_tooltip() -> void:
	if _displayed_hover_slot != null:
		_tooltip_presenter.call("Hide")
	_displayed_hover_slot = null
	_displayed_hover_item = null

func _clear_selection() -> void:
	_drop_selection = null
	if _drop_button != null:
		_drop_button.disabled = true
	for section in [_inventory_section, _equipment_section, _deck_section]:
		if section != null and section.has_method("ClearSelection"):
			section.call("ClearSelection")
	_selected_slot = null
	_hovered_slot = null
	_suppressed_hover_slot = null
	_hide_selected_tooltip()
	_hide_hover_tooltip()

## 打开刻印面板，并把当前背包的库存交给面板使用。
func _on_imprint_button_pressed() -> void:
	if _player_inventory == null:
		return
	# 背包位于 CenterContainer；全屏面板必须挂到容器外的 HUD 控件，
	# 否则容器会覆盖锚点布局，使面板偏移并压缩背景。
	var host: Node = get_parent()
	if host is Container:
		host = host.get_parent()
	if host == null:
		return
	# 关闭刻印只隐藏面板；重新打开必须复用实例，才能保留未领取的卡牌和选择。
	var panel: PanelContainer = host.get_node_or_null("ImprintPanel") as PanelContainer
	if panel == null:
		panel = load("res://core/ui/inventory/imprint_panel.gd").new()
		panel.name = "ImprintPanel"
		host.add_child(panel)
		panel.call("setup", _player_inventory, self)
	panel.call("Open")
	Close()

func _on_crafting_button_pressed() -> void:
	if not _can_interact():
		return
	# 两个面板使用同一覆盖区；先完成背包退场，避免同时变形并重叠。
	_close_then(Callable(self, "_request_open_crafting"))

func _request_open_crafting() -> void:
	if _gameplay_port != null and _gameplay_port.has_method("RequestOpenCrafting"):
		_gameplay_port.call("RequestOpenCrafting")

## 处理来自 ItemSlot 的 Shift/Alt 快捷请求。
## @param slot_ui 被点击的格子。
## @param shortcut_kind 0 为 Shift，1 为 Alt。
func _handle_slot_shortcut(slot_ui: Variant, shortcut_kind: int) -> void:
	if not _can_interact():
		return
	if not (slot_ui is Object) or _player_inventory == null or _battle_deck == null or _equipment == null:
		return
	var source_inventory: Node = (slot_ui as Object).get("Inventory") as Node
	if source_inventory == null:
		return
	if shortcut_kind == SHORTCUT_ALT_CLICK:
		_handle_alt_click_shortcut(slot_ui as Object, source_inventory)
	else:
		_handle_shift_click_shortcut(slot_ui as Object, source_inventory)

func _handle_alt_click_shortcut(slot_ui: Object, source_inventory: Node) -> void:
	if source_inventory == _battle_deck:
		_battle_deck.call("MoveAllMatchingStacksTo", _player_inventory, Callable(self, "_is_skill_card"))
		return
	var current_stack: Variant = slot_ui.get("CurrentStack")
	if source_inventory == _player_inventory and _is_skill_card(_stack_item(current_stack)):
		_player_inventory.call("MoveAllMatchingStacksTo", _battle_deck, Callable(self, "_is_skill_card"))

func _handle_shift_click_shortcut(slot_ui: Object, source_inventory: Node) -> void:
	var current_stack: Variant = slot_ui.get("CurrentStack")
	if _stack_is_empty(current_stack):
		return
	var item: Resource = _stack_item(current_stack)
	var slot_index: int = int(slot_ui.get("SlotIndex"))
	if source_inventory == _battle_deck and _is_skill_card(item):
		_battle_deck.call("TryMoveStackToFirstAvailableSlot", _player_inventory, slot_index)
		return
	if source_inventory != _player_inventory:
		return
	if _is_skill_card(item):
		_player_inventory.call("TryMoveStackToFirstAvailableSlot", _battle_deck, slot_index)
		return
	_equipment.call("EquipFromInventoryToBestSlot", _player_inventory, slot_index)

func _is_skill_card(item: Resource) -> bool:
	return item != null and _battle_deck != null and bool(_battle_deck.call("CanAddItem", item, 1))

## 打开建筑物品操作菜单，并把当前身份快照交给二次校验。
## @param slot_ui 当前库存格子。
## @return bool 是否成功打开菜单。
func _handle_slot_use(slot_ui: Object) -> bool:
	if not _can_interact():
		return false
	if _item_action_menu == null:
		return false
	if not is_visible_in_tree() or not is_instance_valid(_player_inventory) or slot_ui.get("Inventory") != _player_inventory:
		return false
	var stack: Variant = _player_inventory.call("GetStackAt", int(slot_ui.get("SlotIndex")))
	var item: Resource = _stack_item(stack)
	if item == null or _stack_is_empty(stack):
		return false
	# 普通物品没有可执行操作，点击仅选中并显示物品信息；建筑卡仍保留“放置”菜单。
	var is_building: bool = item.has_method("IsBuildingCard") and bool(item.call("IsBuildingCard"))
	var is_consumable: bool = item.has_method("IsConsumable") and bool(item.call("IsConsumable"))
	if not is_building and not is_consumable:
		return false
	_clear_item_menu()
	_menu_item = item
	_menu_stack = stack.call("Duplicate")
	_menu_slot_index = int(slot_ui.get("SlotIndex"))
	_item_action_menu.clear()
	_item_action_menu.add_separator(String(item.get("CardName")))
	if is_building:
		_item_action_menu.add_item("放置", ACTION_PLACE_BUILDING)
	if is_consumable:
		_item_action_menu.add_item("使用补给", ACTION_USE_CONSUMABLE)
	if _drop_world_available():
		_item_action_menu.add_item("放下整组 ×%d" % int(stack.get("Amount")), ACTION_DROP_STACK)
	_item_action_menu.add_item("取消", 0)
	_hide_selected_tooltip()
	_hide_hover_tooltip()
	# 嵌入窗口使用宿主窗口坐标，避免移动游戏窗口后菜单偏移。
	var popup_position: Vector2 = get_screen_transform() * get_local_mouse_position()
	if get_viewport().gui_embed_subwindows:
		popup_position -= Vector2(get_window().position)
	_item_action_menu.popup(Rect2i(Vector2i(popup_position), Vector2i.ZERO))
	return true

func _on_item_action_selected(action_id: int) -> void:
	var item: Resource = _menu_item
	var slot_index: int = _menu_slot_index
	# 保存菜单打开时的数量及词条，关闭菜单后不再从格子重新构造请求。
	var snapshot: RefCounted = _menu_stack
	_clear_item_menu()
	if action_id == ACTION_DROP_STACK:
		_drop_stack(slot_index, snapshot)
		return
	if action_id == ACTION_USE_CONSUMABLE:
		_use_consumable(item, slot_index)
		return
	if action_id != ACTION_PLACE_BUILDING or not _can_interact() \
		or not is_instance_valid(_player_inventory) or item == null or slot_index < 0:
		return
	var stack: Variant = _player_inventory.call("GetStackAt", slot_index)
	if _stack_is_empty(stack) or _stack_item(stack) != item:
		return
	if not item.has_method("IsBuildingCard") or not bool(item.call("IsBuildingCard")):
		return
	_close_then(Callable(self, "_request_place_building").bind(item, slot_index))

func _request_place_building(item: Resource, slot_index: int) -> void:
	# 退场期间世界仍沿用原有运行规则，物品可能变化，提交前重新核对来源。
	if not is_instance_valid(_player_inventory) or item == null or slot_index < 0:
		return
	var stack: Variant = _player_inventory.call("GetStackAt", slot_index)
	if _stack_is_empty(stack) or _stack_item(stack) != item:
		return
	if _gameplay_port != null and _gameplay_port.has_method("RequestPlaceBuilding"):
		_gameplay_port.call("RequestPlaceBuilding", item)

func _clear_item_menu() -> void:
	_menu_item = null
	_menu_stack = null
	_menu_slot_index = -1
	if is_instance_valid(_item_action_menu):
		_item_action_menu.hide()


## 仅在地图自由操作阶段显示放下入口，战斗中仍能打开背包查看属性。
func _drop_world_available() -> bool:
	if not is_instance_valid(_gameplay_port) or not _gameplay_port.is_inside_tree():
		return false
	# 复用补给的世界操作门禁，测试用的独立背包没有协调器时只读。
	var coordinator: Node = _gameplay_port.get_parent().get_node_or_null("WorldInteractionCoordinator")
	return coordinator != null and coordinator.has_method("try_drop_inventory_stack") \
			and bool(coordinator.call("CanUseWorld"))


## 只有物品栏的有效选中格可直接放下，装备和出战卡需先移回背包。
func _can_drop_selected() -> bool:
	return _matches_selection() and _drop_world_available()


func _matches_selection() -> bool:
	if _drop_selection == null or not is_instance_valid(_selected_slot) \
			or _selected_slot.Inventory != _player_inventory or not is_instance_valid(_player_inventory) \
			or not _player_inventory.IsValidSlotIndex(_selected_slot.SlotIndex):
		return false
	# 格子在刷新过程中可以继续指向旧视图，身份必须以背包中的实际堆叠为准。
	var source: RefCounted = _player_inventory.GetStackAt(_selected_slot.SlotIndex)
	return source != null and source.Item == _drop_selection.Item \
			and source.Amount == _drop_selection.Amount \
			and source.RolledAttributes == _drop_selection.RolledAttributes


## 直接按钮沿用当前可见选中格，背包刷新后不沿用旧选择。
func _on_drop_pressed() -> void:
	if _can_drop_selected():
		_drop_stack(_selected_slot.SlotIndex, _drop_selection)


## 放下后保留背包界面以便继续整理，提示物品仍在当前房间。
func _drop_stack(index: int, snapshot: RefCounted) -> void:
	if not _can_interact() or snapshot == null or not _drop_world_available():
		return
	# 由世界协调器校验当前物品和房间，界面本身不修改库存。
	var coordinator: Node = _gameplay_port.get_parent().get_node_or_null("WorldInteractionCoordinator")
	if coordinator.call("try_drop_inventory_stack", index, snapshot):
		_clear_selection()
		if _tooltip_panel != null:
			_tooltip_panel.call("show_tooltip_now", "已放下", "离开后再靠近可捡回")

func _on_panel_visibility_changed() -> void:
	# 外部直接隐藏时也取消过渡；仅祖先暂时隐藏时保留面板的打开意图。
	if not visible and _motion != null:
		_motion.reset()
	# 菜单是独立弹窗，父级隐藏时也必须清除旧操作快照。
	if not is_visible_in_tree():
		_clear_item_menu()
		_clear_selection()

func _stack_is_empty(stack: Variant) -> bool:
	return stack == null or not (stack is Object) or bool((stack as Object).get("IsEmpty"))

func _stack_item(stack: Variant) -> Resource:
	return null if _stack_is_empty(stack) else (stack as Object).get("Item") as Resource

func _connect_signal(source: Node, signal_name: StringName, callback: Callable) -> void:
	if source != null and source.has_signal(signal_name) and not source.is_connected(signal_name, callback):
		source.connect(signal_name, callback)

func _disconnect_signal(source: Node, signal_name: StringName, callback: Callable) -> void:
	if is_instance_valid(source) and source.has_signal(signal_name) and source.is_connected(signal_name, callback):
		source.disconnect(signal_name, callback)

func _exit_tree() -> void:
	if _motion != null:
		_motion.reset()
	_clear_item_menu()
	_hide_selected_tooltip()
	_hide_hover_tooltip()
	if is_instance_valid(_selected_tooltip_panel):
		_selected_tooltip_panel.queue_free()
	_disconnect_signal(_gameplay_port, &"InventoryToggleRequested", Callable(self, "_handle_inventory_toggle_request"))
	_disconnect_signal(_gameplay_port, &"InventoryNodeToggleRequested", Callable(self, "_handle_inventory_toggle_request"))
	_disconnect_signal(_player_inventory, &"InventoryChanged", Callable(self, "_on_inventory_changed"))
	_disconnect_signal(_equipment, &"EquipmentChanged", Callable(self, "_on_equipment_changed"))
	_disconnect_signal(_battle_deck, &"InventoryChanged", Callable(self, "_on_battle_deck_changed"))
	_disconnect_signal(_settings_manager, &"setting_changed", Callable(self, "_on_setting_changed"))
	for section in [_inventory_section, _equipment_section, _deck_section]:
		_disconnect_signal(section, &"slot_clicked", Callable(self, "_on_slot_clicked"))
	for slots in [_slot_views, _equipment_slot_views, _deck_slot_views]:
		for slot_value in slots:
			if not is_instance_valid(slot_value):
				continue
			var slot: ItemSlot = slot_value as ItemSlot
			_disconnect_signal(slot, &"pointer_entered", Callable(self, "_on_slot_pointer_entered"))
			_disconnect_signal(slot, &"pointer_left", Callable(self, "_on_slot_pointer_left"))
			_disconnect_signal(slot, &"content_changed", Callable(self, "_on_slot_content_changed"))
	if _crafting_button != null and _crafting_button.pressed.is_connected(_on_crafting_button_pressed):
		_crafting_button.pressed.disconnect(_on_crafting_button_pressed)


func _use_consumable(item: Resource, slot_index: int) -> void:
	if not _can_interact() or _gameplay_port == null:
		return
	var coordinator: Node = _gameplay_port.get_parent().get_node_or_null("WorldInteractionCoordinator")
	if coordinator == null or not coordinator.call("CanUseWorld"):
		return
	var result: Dictionary = _consumable_service.call("TryUse", _player_inventory, slot_index, item,
		_gameplay_port.get("Player"), get_node_or_null("/root/TimeSystem"))
	if _tooltip_panel != null:
		_tooltip_panel.call("show_tooltip_now", "补给", String(result.get("message", "")))
