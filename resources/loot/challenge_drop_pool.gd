extends "res://resources/loot/monster_drop_pool.gd"

## 仅在试锋鼓创建的怪物副本上存在。普通抽取与额外卡胚交给同一场战斗的胜利收集器。
## 对应战斗属性的卡胚资源，不写回原精英的共享掉落池。
var bonus: Resource


## 沿用正式掉落池的抽取协议，每次怪物死亡额外给一枚确定卡胚。
## @param yield_growth 兼容原掉落组件，rng 用于复现实测抽取。
## @return 原掉落加奖励堆叠，战败时由本场收集器一并丢弃。
func RollLoot(yield_growth: int = 0, rng: RandomNumberGenerator = null) -> Array[RefCounted]:
	# 额外奖励不挤占任何正常掉落位置。
	var drops := super.RollLoot(yield_growth, rng)
	if bonus != null:
		# 每份奖励单独建堆，能与普通掉落中的同种卡胚分别拾取。
		var stack: RefCounted = ITEM_STACK_SCRIPT.new()
		stack.SetItem(bonus, 1)
		drops.append(stack)
	return drops
