extends "res://resources/buildings/building_interaction.gd"

## 制作设施策略；打开既有合成界面，具体配方仍由合成组件检查附近设施。

## 与配方 RequiredStation 一致的设施标识。
@export var StationId: StringName = &"workbench"
## 供玩家阅读的制作设施名称。
@export var StationName: String = "工作台"

## 无参数；返回设施操作提示。
func get_prompt() -> String:
	return "打开%s配方 · 按配方消耗行动值" % StationName

## 参数 context 为玩家上下文，state 为建筑状态；返回失败原因或空字符串。
func get_unavailable_reason(context: Dictionary, _state: Dictionary) -> String:
	var port: Node = context.get("gameplay_port") as Node
	return "无法打开制作界面" if port == null or port.get("PlayerCrafting") == null else ""

## 参数 context 为玩家上下文，state 为建筑状态；返回打开结果，不消耗材料。
func execute(context: Dictionary, state: Dictionary) -> Dictionary:
	var reason: String = get_unavailable_reason(context, state)
	if not reason.is_empty():
		return {"success": false, "message": reason}
	var port: Node = context["gameplay_port"]
	port.get("PlayerCrafting").set("PreferredStation", StationId)
	port.call("RequestOpenCrafting")
	return {"success": true, "message": "已打开%s" % StationName}
