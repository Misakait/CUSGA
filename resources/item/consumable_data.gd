extends "res://resources/item/item_data.gd"
class_name ConsumableData

## 局外补给配置；实际扣货和恢复由消耗品服务负责，不在共享资源保存玩家状态。

## 单次最多恢复的生命点数，零表示不恢复生命。
@export_range(0, 100000) var HealAmount: int = 0
## 单次最多恢复的能量点数，零表示不恢复能量。
@export_range(0, 100000) var EnergyAmount: int = 0
## 单次最多恢复的饱食点数，零表示不恢复饱食。
@export_range(0, 100000) var SatietyAmount: int = 0
## 使用一次消耗的游戏时间点数；不使用战斗能量扣费。
@export_range(0, 1000) var UseTimeCost: int = 2
## 使用后把本局背包容量提升到该格数；零表示不扩容，不能叠加到超过目标容量。
@export_range(0, 1000) var InventoryCapacity: int = 0

## 标记为可以从背包使用的补给；无参数，返回是否存在有效恢复效果。
func IsConsumable() -> bool:
	return HealAmount > 0 or EnergyAmount > 0 or SatietyAmount > 0 or InventoryCapacity > 0
