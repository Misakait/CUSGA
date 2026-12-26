extends "res://core/combat/effects/card_effect.gd"

## 仅修改施法者的当前生命、能量或手牌。上限和永久属性仍归原有组件管理。

## 类型序号与已保存资源对应，新增类型只能追加。
enum Kind { HEAL, REFUND, DRAW, SACRIFICE }

## 恢复生命、返还能量、抽牌或失去生命。默认恢复生命，运行时修改在下次执行生效。
@export var Operation: Kind = Kind.HEAL
## 正整数点数或张数，默认 1 为最小有效量。实时读取，上限由对应组件负责。
@export_range(1, 100, 1, "or_greater") var Amount: int = 1


## 执行一次自身收益或生命代价。生命代价不经过伤害公式，最多扣至 1 点。
## @param context 本次施法上下文，只有玩家出牌时才提供抽牌回调。
## @return 无，不允许用治疗复活已经阵亡的角色。
func Execute(context: RefCounted) -> void:
	if context == null or Amount <= 0:
		return
	# 不在共享效果内保存节点，避免换场景后继续引用上一局玩家。
	var source: Node = context.get("Source") as Node
	if not is_instance_valid(source):
		return
	# 施法者生命组件是全部资源效果的存活判据。
	var health: Node = source.get_node_or_null("Components/HealthComponent")
	if health == null or int(health.get("CurrentValue")) <= 0:
		return
	match Operation:
		Kind.HEAL:
			health.call("Add", Amount)
		Kind.REFUND:
			# 返能复用组件的上限与 UI 变更信号。
			var energy: Node = source.get_node_or_null("Components/EnergyComponent")
			if energy != null:
				energy.call("Add", Amount)
		Kind.DRAW:
			# 不通过绝对场景路径查 DeckManager，测试上下文和怪物均可不给回调。
			var draw: Callable = context.get("DrawCards")
			if draw.is_valid():
				draw.call(Amount)
		Kind.SACRIFICE:
			health.call("Subtract", mini(Amount, int(health.get("CurrentValue")) - 1))
