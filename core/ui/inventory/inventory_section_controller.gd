extends GridContainer

## 玩家背包区域 Controller。
## 该脚本只管理直接子节点 ItemSlot 的数量、绑定和刷新，库存规则仍由 Model 负责。

const ITEM_SLOT_SCENE: PackedScene = preload("res://scenes/ui/item_slot1.tscn")
const BACKPACK_ITEM_SLOT_SCRIPT: GDScript = preload("res://scripts/ui_scripts/backpack_item_slot.gd")

## 普通格子被点击时通知根 Controller。
signal slot_clicked(slot: ItemSlot)

var _inventory: Node = null
var _tooltip_presenter: Variant = null
var _shortcut_handler: Callable = Callable()
var _use_handler: Callable = Callable()
var _slots: Array[ItemSlot] = []
var _selected_slot: ItemSlot = null

## 绑定玩家库存并刷新格子。
## @param inventory InventoryComponent 实例。
## @param tooltip_presenter 共享提示框 Presenter。
## @param shortcut_handler Shift/Alt 快捷回调。
## @param use_handler 建筑菜单回调。
func Bind(inventory: Node, tooltip_presenter: Variant, shortcut_handler: Callable, use_handler: Callable) -> void:
	if _inventory != inventory:
		_disconnect_inventory()
	_inventory = inventory
	_connect_inventory()
	_tooltip_presenter = tooltip_presenter
	_shortcut_handler = shortcut_handler
	_use_handler = use_handler
	Refresh()

## 按库存容量创建或复用格子，并更新每个格子的堆叠引用。
func Refresh() -> void:
	var capacity: int = 0
	if _inventory != null:
		capacity = maxi(int(_inventory.get("Capacity")), 0)
	while _slots.size() > capacity:
		var removed: ItemSlot = _slots.pop_back()
		if removed == _selected_slot:
			_selected_slot = null
		if removed.slot_clicked.is_connected(_on_slot_clicked):
			removed.slot_clicked.disconnect(_on_slot_clicked)
		removed.queue_free()
	while _slots.size() < capacity:
		_create_slot()
	var occupied := 0
	for index in _slots.size():
		var stack: Variant = _inventory.call("GetStackAt", index) if _inventory != null else null
		_slots[index].bind_inventory(index, stack, _inventory, _shortcut_handler, _use_handler, _tooltip_presenter)
		_slots[index].set_selected(_slots[index] == _selected_slot)
		if _slots[index].item_data != null:
			occupied += 1
	# 格数按堆叠占用统计，容量升级或整理后随本次刷新同步显示。
	var usage := get_node_or_null("%InventoryUsage") as Label
	if usage != null:
		usage.text = "已用格数   %d / %d" % [occupied, capacity]

## 返回当前格子数组，供根 Controller 暴露兼容字段。
## @return Array[ItemSlot] 当前已创建的格子。
func GetSlots() -> Array[ItemSlot]:
	return _slots

## 返回本区域当前选中的格子。
## @return 当前选中的格子；没有选中时返回 null。
func GetSelectedSlot() -> ItemSlot:
	return _selected_slot

## 清除本区域的选中格子。
## @return 无返回值。
func ClearSelection() -> void:
	if is_instance_valid(_selected_slot):
		_selected_slot.set_selected(false)
	_selected_slot = null

func _create_slot() -> void:
	var slot_node: Button = ITEM_SLOT_SCENE.instantiate() as Button
	slot_node.set_script(BACKPACK_ITEM_SLOT_SCRIPT)
	var slot: ItemSlot = slot_node as ItemSlot
	if slot == null:
		push_error("InventorySectionController: 无法将 item_slot1 适配为 ItemSlot。")
		return
	# 格子入树时会缓存普通与选中贴图，只在本栏创建前设置，避免影响共用场景的卡组。
	slot.add_theme_stylebox_override("normal", preload("res://res/UI/journey/tile.tres"))
	slot.add_theme_stylebox_override("pressed", preload("res://res/UI/journey/marked.tres"))
	(slot.get_node("NameLabel") as Label).add_theme_color_override("font_color", Color("#43281d"))
	add_child(slot)
	# 为纵向滚动条预留宽度，扩容后最右侧格子的选中边框仍完整可见。
	slot.configure_compact_layout(0.67)
	slot.custom_minimum_size = Vector2(63, 76)
	var label := slot.get_node("NameLabel") as Label
	label.position = Vector2(3, 3)
	label.size = Vector2(57, 19)
	label.add_theme_font_size_override("font_size", 14)
	var icon := slot.get_node("Icon") as TextureRect
	icon.position = Vector2(12, 22)
	icon.size = Vector2(40, 40)
	var count := slot.get_node("CountLabel") as Label
	count.position = Vector2(4, 53)
	count.size = Vector2(53, 18)
	count.add_theme_font_size_override("font_size", 14)
	slot.slot_clicked.connect(_on_slot_clicked)
	_slots.append(slot)

func _on_slot_clicked(slot: ItemSlot) -> void:
	if is_instance_valid(_selected_slot) and _selected_slot == slot:
		_selected_slot.set_selected(false)
		_selected_slot = null
	else:
		if is_instance_valid(_selected_slot):
			_selected_slot.set_selected(false)
		_selected_slot = slot
		slot.set_selected(true)
	slot_clicked.emit(slot)

func _connect_inventory() -> void:
	if _inventory != null and _inventory.has_signal("InventoryChanged"):
		var callback := Callable(self, "_on_inventory_changed")
		if not _inventory.is_connected("InventoryChanged", callback):
			_inventory.connect("InventoryChanged", callback)

func _disconnect_inventory() -> void:
	if _inventory != null and _inventory.has_signal("InventoryChanged"):
		var callback := Callable(self, "_on_inventory_changed")
		if _inventory.is_connected("InventoryChanged", callback):
			_inventory.disconnect("InventoryChanged", callback)

func _on_inventory_changed() -> void:
	Refresh()

func _exit_tree() -> void:
	_disconnect_inventory()
	for slot in _slots:
		if is_instance_valid(slot) and slot.slot_clicked.is_connected(_on_slot_clicked):
			slot.slot_clicked.disconnect(_on_slot_clicked)
