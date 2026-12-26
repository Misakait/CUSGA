extends "res://resources/buildings/building_interaction.gd"

## 试锋鼓。落地时一次性抽定本境精英，靠近时预告目标和奖励，按 F 才挑战。
## 额外奖励只跟随本次战斗的怪物，不把待发奖记录留给下一场遭遇。
const BONUS_POOL := preload("res://resources/loot/challenge_drop_pool.gd")

## 从五行编号 1 开始依次为木、金、水、土、火卡胚。修改仅影响之后放下的新鼓。
@export var rewards: Array[Resource] = []


## @param field 远征服务，room 与 point 为预览的房间和局部坐标。
## @return 只读候选名单与落点提示。移动预览、右键取消都不抽取。
func inspect_site(field: Node, _room: Vector2i, _point: Vector2) -> Dictionary:
	# 拖动预览时只取路径。确认合法落点后才加载被选中的精英。
	var candidates: PackedStringArray = field.local_elites()
	if candidates.is_empty():
		return {"error": "本境当前没有可挑战的精英"}
	return {"candidates": candidates, "preview": "放置后可查看对手 · 按 F 挑战一次"}


## 只在确认落点后抽取一次，将有效对手放入本次检查结果，不修改玩家或建筑。
## @param field 本局服务，site 为最新一次预检。@return 不能挑战的原因，空串表示可扣牌。
func prepare_site(field: Node, site: Dictionary) -> String:
	# 随机排列后取第一位有效精英，正常仅加载一个资源，坏配置也能换下一位。
	var order := Array(site.candidates)
	order.shuffle()
	for path: String in order:
		# 准入时再次核对生态、档位和原始掉落。
		var enemy: Resource = field.resolve_elite(path)
		if enemy == null:
			continue
		# 卡胚下标比战斗五行编号少一。
		var index: int = enemy.ElementalProperty - 1
		if index >= 0 and index < rewards.size() and rewards[index] != null:
			site.enemy = enemy
			return ""
	return "本境当前没有可挑战的精英"


## @param field 为本局服务，state 是独立鼓的记录，site 为刚刚通过检查的名单。
## @return 已锁定的对手名称。只持久化资源路径和文本，避免共享资源携带运行状态。
func on_placed(_field: Node, state: Dictionary, site: Dictionary) -> String:
	# 每面鼓的随机只消耗一次，不因离开房间或开关界面改变。
	var enemy: Resource = site.enemy
	# 以怪物的战斗属性决定奖品，不用它所在的地图属性。
	var prize := rewards[int(enemy.ElementalProperty) - 1]
	state.enemy = enemy.resource_path
	state.reward = prize.resource_path
	state.title = "%s · 额外 %s ×1" % [enemy.MonsterName, prize.CardName]
	state.spent = false
	return "试锋 · " + state.title


## @param state 已锁定的挑战记录。
## @return 预告对手与卡胚，使玩家能在交战前换装。
func instance_prompt(state: Dictionary) -> String:
	if state.get("spent", false):
		return "本次挑战已结束"
	return "挑战精英 " + str(state.get("title", ""))


## @param context 当前玩家与世界服务，state 为单面鼓的记录。
## @return 已用过或配置无效时给出不可挑战原因。
func get_unavailable_reason(context: Dictionary, state: Dictionary) -> String:
	if state.get("spent", false):
		return "鼓面已破，可拆除"
	if (
		not is_instance_valid(context.get("field"))
		or not state.has("enemy")
		or not state.has("reward")
	):
		return "当前无法挑战"
	return ""


## @param context 当前玩家与世界服务，state 为单面鼓的记录。
## @return 战斗是否获准启动。战前冻结失败时不扣挑战次数。
func execute(context: Dictionary, state: Dictionary) -> Dictionary:
	# 调用前再验证，避免重复请求同一面鼓。
	var reason := get_unavailable_reason(context, state)
	if not reason.is_empty():
		return {"success": false, "message": reason}
	# 必须仍属于此境的真实精英池。旧记录不能指向其他种类的资源。
	var enemy: Resource = context.field.resolve_elite(state.enemy)
	if enemy == null or not ResourceLoader.exists(state.reward):
		return {"success": false, "message": "挑战目标已失效"}
	# 只替换本次遇敌副本的掉落池。基础条目和招式只读复用。
	var challenger := enemy.duplicate(false)
	# 继承精英的真实抽取次数，奖励独立于权重抽取。
	var pool := BONUS_POOL.new()
	pool.entries = enemy.drop_pool.entries
	pool.draw_count = enemy.drop_pool.draw_count
	pool.bonus = load(state.reward)
	challenger.drop_pool = pool
	state.spent = true
	if not context.field.coordinator.request_elite_encounter(challenger):
		state.spent = false
		return {"success": false, "message": "当前无法挑战"}
	return {"success": true, "message": "试锋 · " + str(enemy.MonsterName)}
