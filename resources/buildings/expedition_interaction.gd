extends "res://resources/buildings/building_interaction.gd"

## 归藏匣与通关祭坛沿用现有轮回结算，不自行发奖或写入存档。

## 0 为寄存五行遗珍，1 为消耗归途印完成本局。
@export_enum("寄存遗珍:0", "完成归途:1") var Mode: int = 0

## 无参数；返回明确说明本次会转移什么的操作提示。
func get_prompt() -> String:
	return "寄存背包中的五行遗珍（整组，最多 5 格）" if Mode == 0 else "消耗 1 个五行归途印，通关并结算"

## 参数 context 为玩家上下文，state 为独立建筑状态；返回失败原因或空串。
func get_unavailable_reason(context: Dictionary, _state: Dictionary) -> String:
	var inventory: Node = context.get("inventory") as Node
	var manager: Node = _manager()
	if inventory == null or manager == null or not manager.call("is_run_active"):
		return "当前没有进行中的探险"
	if Mode == 1:
		var seal: Resource = load("res://resources/content/items/five_seal.tres")
		return "需要 1 个五行归途印" if not inventory.call("HasItem", seal, 1) else ""
	for stack: RefCounted in inventory.get("Slots"):
		if stack.get("Item") != null and manager.call("can_reincarnate", stack.get("Item")):
			return ""
	return "背包中没有可寄存的五行遗珍"

## 参数 context 为玩家上下文，state 为建筑状态；返回结果，失败不扣任何物品。
func execute(context: Dictionary, state: Dictionary) -> Dictionary:
	var reason: String = get_unavailable_reason(context, state)
	if not reason.is_empty():
		return {"success": false, "message": reason}
	var manager: Node = _manager()
	var inventory: Node = context["inventory"]
	if Mode == 1:
		var seal: Resource = load("res://resources/content/items/five_seal.tres")
		if not inventory.call("TryRemoveItem", seal, 1):
			return {"success": false, "message": "归途印已不在背包中"}
		manager.call("finish_run", "win", "five_elements", "五行归途")
		return {"success": true, "message": "五行归途已完成"}
	var deposited: int = 0
	var slots: Array = inventory.get("Slots")
	for index: int in range(slots.size()):
		var stack: RefCounted = slots[index]
		if stack.get("Item") == null or not manager.call("can_reincarnate", stack.get("Item")):
			continue
		var result: Dictionary = manager.call("try_select_reincarnation_item", inventory, index, int(stack.get("Amount")))
		if result.get("ok", false):
			deposited += 1
	return {"success": deposited > 0, "message": "已寄存 %d 组遗珍，结束本局后进入仓库" % deposited if deposited > 0 else "收获空间不足，物品留在背包"}

func _manager() -> Node:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	return tree.root.get_node_or_null("SettlementManager") if tree != null else null
