extends Button

## 背包按钮输入桥。
##
## 按钮只负责把点击转发给 GameplayPort，不持有背包界面或库存状态。

## GameplayPort 节点路径；场景必须提供，运行时不应动态修改。
@export var GameplayPortPath: NodePath

## 接收背包切换请求的 GameplayPort；允许迁移期连接 C# 或 GDScript 实现。
var _gameplay_port: Node = null
const KEY_LABELS := preload("res://core/input/key_binding_registry.gd")
const INVENTORY_ACTION := &"toggle_inventory"
@onready var _keycap := get_node_or_null("Keycap") as Label


## 解析按钮点击所需的 GameplayPort。
## 返回值：无。
func _ready() -> void:
	if GameplayPortPath.is_empty():
		push_error("BackpackButton.GameplayPortPath 未设置")
		return
	_gameplay_port = get_node(GameplayPortPath)
	if _keycap != null:
		var bindings := get_node_or_null("/root/KeyBindingManager")
		if bindings != null:
			bindings.connect(&"binding_changed", _on_binding_changed)
			bindings.connect(&"bindings_reset", _refresh_keycap)
		_refresh_keycap()


func _on_binding_changed(action: StringName, _event: InputEvent) -> void:
	if action == INVENTORY_ACTION:
		_refresh_keycap()


func _refresh_keycap() -> void:
	var bindings := get_node_or_null("/root/KeyBindingManager")
	var event: InputEventKey = bindings.get_binding_event(INVENTORY_ACTION) if bindings else null
	_keycap.visible = event != null
	if event == null:
		offset_left = offset_right - get_minimum_size().x
		return
	_keycap.text = KEY_LABELS.format_event_text(event)
	# 改成组合键时向屏幕内扩展按钮，右边距及背包图标对应的拾取落点仍然对齐。
	var cap_width := maxf(28.0, _keycap.get_minimum_size().x)
	_keycap.offset_left = _keycap.offset_right - cap_width
	offset_left = offset_right - (get_minimum_size().x + 10.0 + cap_width)


## 把一次按钮激活转发为背包切换请求。
## 返回值：无。
func _pressed() -> void:
	_gameplay_port.call("RequestToggleInventory")
