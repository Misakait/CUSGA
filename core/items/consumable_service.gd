extends RefCounted

## 统一执行局外补给，先验证来源和恢复需求，再精确消耗来源槽位的一件物品。

var _using: bool = false

## 参数 inventory、slot_index、expected 指定来源；player 提供生命、能量和饱食组件。
## 参数 time_system 为局外时间节点；返回 success/message，失败不扣物品和时间。
func TryUse(inventory: Node, slot_index: int, expected: Resource, player: Node, time_system: Node) -> Dictionary:
	if _using or not is_instance_valid(inventory) or not is_instance_valid(player):
		return _failure("当前无法使用补给")
	if expected == null or not expected.has_method("IsConsumable") or not expected.call("IsConsumable"):
		return _failure("该物品不能食用或使用")
	if not inventory.call("IsValidSlotIndex", slot_index):
		return _failure("物品位置已变化")
	var stack: RefCounted = inventory.call("GetStackAt", slot_index)
	if stack == null or stack.get("Item") != expected or int(stack.get("Amount")) < 1:
		return _failure("物品位置已变化")
	var health: Node = player.get_node_or_null("Components/HealthComponent")
	if health == null or int(health.get("CurrentValue")) <= 0:
		return _failure("角色已死亡")
	if not is_instance_valid(time_system) or not time_system.has_method("PassTime"):
		return _failure("当前无法推进时间")
	var effects: Array = [
		[health, int(expected.get("HealAmount"))],
		[player.get_node_or_null("Components/EnergyComponent"), int(expected.get("EnergyAmount"))],
		[player.get_node_or_null("Components/SatietyComponent"), int(expected.get("SatietyAmount"))],
	]
	var capacity: int = int(expected.get("InventoryCapacity"))
	var useful: bool = capacity > int(inventory.get("Capacity"))
	for effect: Array in effects:
		var component: Node = effect[0]
		if component != null and int(effect[1]) > 0 and int(component.get("CurrentValue")) < int(component.get("MaxValue")):
			useful = true
	if not useful:
		return _failure("相关状态已满，补给未消耗")
	_using = true
	# 直接扣来源堆叠，避免同类物品跨槽扣货；同步通知期间禁止再次使用。
	if int(stack.get("Amount")) == 1:
		stack.call("Clear")
	else:
		stack.set("Amount", int(stack.get("Amount")) - 1)
		stack.emit_signal("OnStackChanged", stack)
	var restored: Array[String] = []
	if capacity > int(inventory.get("Capacity")):
		inventory.call("EnsureCapacityAtLeast", capacity)
		restored.append("背包容量提升至 %d 格" % capacity)
	inventory.emit_signal("InventoryChanged")
	var names: Array[String] = ["生命", "能量", "饱食"]
	for index: int in range(effects.size()):
		var component: Node = effects[index][0]
		if component != null and int(effects[index][1]) > 0:
			var amount: int = int(component.call("Add", effects[index][1]))
			if amount > 0:
				restored.append("%s +%d" % [names[index], amount])
	time_system.call("PassTime", int(expected.get("UseTimeCost")))
	_using = false
	return {"success": true, "message": "，".join(restored)}

func _failure(message: String) -> Dictionary:
	return {"success": false, "message": message}
