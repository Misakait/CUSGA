extends RefCounted

## 刻印规则：先按星级权重、再在同星级中等概率抽取，材料优先使用属性卡胚。
## 物品和库存均通过 Resource 与库存组件协议传入，避免持有界面状态。

## 每次刻印消耗的卡胚数量。
const COST_PER_DRAW: int = 1
## 地图选档与星级抽签分开，避免新地图把旧档权重一起稀释。
const POOLS := preload("res://core/imprint/biome_card_pool.gd")
## 技能卡资源目录。
const CARD_DIRECTORY: String = POOLS.SKILL_DIRECTORY
## 各星级的基础权重；未配置卡牌的星级不参与当次抽取。
const STAR_WEIGHTS: Dictionary = {3: 780, 4: 200, 5: 20}
## 每局每个生态的一次免费选择，三张同属性牌互不重复，给低遭遇率的探索路线保底。
const FIRST_OFFER_SIZE: int = 3
## 只对本次服务实例生效。独立测试没有地图时使用首档，不把进度写回卡牌。
var biome: String = POOLS.BIOMES[0]
## 一局对应一个服务实例。只记录已揭晓的生态名，切换属性和重开面板都不重置。
var _offered_biomes: Dictionary = {}


## 查询当前地图的免费机会，不读取背包也不消耗卡胚。
## @return 只有受支持且本局尚未出过首印的地图才返回 true。
func has_first_offer() -> bool:
	return biome in POOLS.BIOMES and not _offered_biomes.has(biome)


## 抽取本境首印。先按现有星级权重选牌，再从本轮候选中移除该牌。
## @param element 玩家选中的技能五行，与当前生态相互独立。
## @return 与付费刻印一致的结果字典，失败时保留免费机会。
func draw_first_offer(element: int) -> Dictionary:
	if not has_first_offer():
		return {"cards": [], "message": "本境首印已领取"}
	# 副本只用于这一批无放回抽取。正式池和普通刻印始终保留完整候选。
	var pool: Array[Resource] = _pool_for_element(element)
	if pool.size() < FIRST_OFFER_SIZE:
		return {"cards": [], "message": "该属性首印候选不足"}
	# 揭晓后即锁定三张，关闭、换地图或再次调用都不能刷新候选。
	var cards: Array[Resource] = []
	for index in FIRST_OFFER_SIZE:
		# 已选牌不会在同一批次再次出现。
		var card: Resource = _pick_card(pool)
		if card == null:
			return {"cards": [], "message": "首印星级配置无效"}
		cards.append(card)
		pool.erase(card)
	_offered_biomes[biome] = true
	return {"cards": cards, "message": "首印成功"}

## 执行一批刻印；任何预检查失败时均不消耗材料。
## 参数 inventory：玩家库存；element：五行枚举值；specific：属性卡胚；universal：通用卡胚；count：抽取次数。
## 返回值：包含 cards 和 message 的字典。
func draw(inventory: Node, element: int, specific: Resource, universal: Resource, count: int) -> Dictionary:
	if inventory == null or specific == null or universal == null or count <= 0:
		return {"cards": [], "message": "刻印配置无效"}
	var pool: Array[Resource] = _pool_for_element(element)
	if pool.is_empty():
		return {"cards": [], "message": "该属性暂无可刻印的技能卡"}
	var cost: int = count * COST_PER_DRAW
	var specific_count: int = mini(int(inventory.call("ItemCnt", specific)), cost)
	var universal_count: int = cost - specific_count
	if int(inventory.call("ItemCnt", universal)) < universal_count:
		return {"cards": [], "message": "卡胚不足"}
	var selected: Array[Resource] = []
	for index in count:
		selected.append(_pick_card(pool))
	var payment: Dictionary = {}
	if specific_count > 0:
		payment[specific] = specific_count
	if universal_count > 0:
		payment[universal] = universal_count
	if not bool(inventory.call("TryRemoveItems", payment)):
		return {"cards": [], "message": "卡胚不足"}
	# 抽中的卡先交给界面暂存，只有玩家确认选择后才写入库存。
	return {"cards": selected, "message": "刻印成功"}

## 先按星级权重抽取，再在该星级内等概率选择卡牌。
## 参数 pool：同属性且已配置权重的候选卡；返回值：被选中的技能卡。
func _pick_card(pool: Array[Resource]) -> Resource:
	var groups: Dictionary = {}
	for card in pool:
		var star: int = int(card.get("StarLevel"))
		if not STAR_WEIGHTS.has(star):
			continue
		if not groups.has(star):
			groups[star] = []
		groups[star].append(card)
	var total: int = 0
	for star in groups:
		total += int(STAR_WEIGHTS[star])
	if total <= 0:
		return null
	var roll: int = randi_range(1, total)
	for star in STAR_WEIGHTS:
		if groups.has(star):
			roll -= int(STAR_WEIGHTS[star])
			if roll <= 0:
				return groups[star].pick_random()
	return null

## 枚举指定五行且配置了抽取权重的技能卡。
## 参数 element：五行枚举值；返回值：可抽取的卡牌资源数组。
func _pool_for_element(element: int) -> Array[Resource]:
	var result: Array[Resource] = []
	for card: Resource in POOLS.cards_for(biome, element):
		# 目录也可能包含尚未迁移或无星级字段的资源，不能将空值当作整数。
		var card_element: Variant = card.get("Element")
		var card_star: Variant = card.get("StarLevel")
		if card_element is int and card_star is int and card_element == element and STAR_WEIGHTS.has(card_star):
			result.append(card)
	return result
