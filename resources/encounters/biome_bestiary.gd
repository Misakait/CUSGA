extends Resource

## 命中采集规则后才抽取怪物。按生态标签保存资源路径，进主场景时无需加载全部招式和掉落。
## 每境的第一组是本地属性，其余是外来属性。每组按四种普通怪、精英、首领排列。

## 与制表工具 RANKS 的槽位顺序一致。按索引挑候选，避免为一次预览读完整境的招式。
const ELITE_SLOT := 4

## 原有怪物组的保留百分比。0 全用新池，100 全用原组，调整在下一次命中后生效。
@export_range(0, 100, 1) var legacy_percent: int = 15
## 本地属性相对每种外来属性的权重。4 对应五行各一组时本地占一半，下次选怪生效。
@export_range(1, 100, 1) var native_weight: int = 4
## 白天优先遇到第一种普通怪。非负整数按总和归一化，下一次白天遭遇读取。
## 显式构造同类型默认值，保证导出包保留检查器内另行调整的昼夜权重。
@export var day_weights := PackedInt32Array([30, 12, 20, 20, 14, 4])
## 入夜第二种普通怪、精英和首领更常见。与日间槽位一一对应，下一次夜间遭遇读取。
@export var night_weights := PackedInt32Array([12, 30, 18, 16, 18, 6])
## 标签到有序路径表的映射。默认空表不干预原有规则，修改后下次抽取生效。
@export var habitats: Dictionary[StringName, PackedStringArray] = {}
## 旧怪按原有生态清单分境，每条路径等权。空表沿用命中的旧规则，修改在下次抽取时生效。
@export var legacy_habitats: Dictionary[StringName, PackedStringArray] = {}


## 参数为采集标签和规则中的怪物数组，返回是否已由原组索引覆盖。多怪编队永远独立保留。
func includes_rule(tag: StringName, monsters: Array) -> bool:
	return monsters.size() == 1 and monsters[0] is Resource and legacy_habitats.has(tag) \
		and legacy_habitats[tag].has(monsters[0].resource_path)


## 读取当前生态各组的精英位置，预览阶段不加载怪物或抽取随机数。
## @param tag 正式生态的采集标签。@return 精英候选的路径，空池或不完整分组返回空表。
func elite_paths(tag: StringName) -> PackedStringArray:
	# 分组长度与正式采集使用同一份权重配置，昼夜只改变概率，不改变精英位置。
	var slots := day_weights.size()
	# 只保留当前境中的路径，不允许外部传入跨境对手。
	var paths: PackedStringArray = habitats.get(tag, PackedStringArray())
	# 独立返回结果，后续打乱挑战顺序不会改写共享表格。
	var result := PackedStringArray()
	if slots <= ELITE_SLOT or slots != night_weights.size() or paths.size() % slots != 0:
		return result
	for index in range(ELITE_SLOT, paths.size(), slots):
		result.append(paths[index])
	return result


## 在一次成功的单怪采集遭遇中决定是否替换原来的怪物。
## @param tag 已经命中的采集标签，night 表示本次判定是否为夜间。
## @return 新怪物的只读资源。返回 null 时调用方保留原组和原提示。
## 选中原组时也使用索引内的只读资源，旧存量规则仅作为无索引时的后备。
func pick_gathering(tag: StringName, night: bool) -> Resource:
	if not habitats.has(tag):
		return null
	if randi_range(0, 99) < legacy_percent:
		# 不增加采集判定，只在已经命中且选中旧组后抽一次本境候选。
		var local: PackedStringArray = legacy_habitats.get(tag, PackedStringArray())
		return null if local.is_empty() else _load_monster(local[randi_range(0, local.size() - 1)])
	# 每组槽位数决定切片边界，配置缺项时不得把外来怪误作本地怪。
	var slots: int = day_weights.size()
	# 路径按属性分组，只有最后选中者需要实际加载。
	var paths: PackedStringArray = habitats[tag]
	if slots == 0 or slots != night_weights.size() or paths.is_empty() or paths.size() % slots != 0:
		return null
	# 随机区间中前 native_weight 个值归同一组，剩余每组各占一个值。
	var groups: int = paths.size() / slots
	# 本地组优先，其他组的相对顺序只由资源中的路径决定。
	var group: int = maxi(0, randi_range(1, native_weight + groups - 1) - native_weight)
	# 昼夜只改变槽位权重，不改变已经通过的采集概率。
	var slot: int = _draw_slot(night_weights if night else day_weights)
	return _load_monster(paths[group * slots + slot]) if slot >= 0 else null


## 开发者即时遭遇一次等概率覆盖旧组和全部新怪，便于测试低概率首领。
## @param original_count 可用的旧组数。每个旧组与一只新怪各占一票。
## @return 新怪资源，抽到旧组时返回 null 交由原逻辑等概率挑选。
## 已被索引覆盖的旧怪与新怪一样按单只计票，original_count 只计未收录的规则。
func pick_immediate(original_count: int) -> Resource:
	# 汇总路径数量，无需在运行时建立第二份怪物清单。
	var total: int = original_count
	for table: Dictionary in [habitats, legacy_habitats]:
		for tag in table:
			total += table[tag].size()
	if total <= original_count:
		return null
	# 将旧组放在区间开头，后续按表长逐段定位。
	var ticket: int = randi_range(0, total - 1) - original_count
	if ticket < 0:
		return null
	for table: Dictionary in [habitats, legacy_habitats]:
		for tag in table:
			if ticket < table[tag].size():
				return _load_monster(table[tag][ticket])
			ticket -= table[tag].size()
	return null


## 使用整数权重避免边界舍入。空表或全部关闭时回退原组。
func _draw_slot(weights: PackedInt32Array) -> int:
	# 负权重与禁用槽位等价。
	var total: int = 0
	for weight in weights:
		total += maxi(0, weight)
	if total == 0:
		return -1
	# 从一开始计数，零权重不会在区间首尾被选中。
	var ticket: int = randi_range(1, total)
	for index in weights.size():
		ticket -= maxi(0, weights[index])
		if ticket <= 0:
			return index
	return -1


## 仅在开发者主动选择地图时读取该境名称，避免主场景初始化时预载全部新怪。
## @param tag 开发者面板指定的采集生态标签。
## @return 每项只含身份、战斗五行和显示名，不保留怪物与招式的运行时引用。
func list_choices(tag: StringName) -> Array[Dictionary]:
	# 用同一张正式序列表生成候选。只取轻量文本，切换地图后整组即可释放。
	var choices: Array[Dictionary] = []
	for path: String in habitats.get(tag, PackedStringArray()):
		# 展示值直接读取怪物，避免额外维护一份会在改名时失效的名单。
		var data: Resource = _load_monster(path)
		if data != null:
			# 普通怪不加前缀，精英和首领与战斗内保持一致。
			var prefix: String = "" if data.rank_label.is_empty() else data.rank_label + "·"
			choices.append({
				"id": path, "element": data.ElementalProperty, "label": prefix + data.MonsterName
			})
	for path: String in legacy_habitats.get(tag, PackedStringArray()):
		# 原组保留独立菜单，避免旧怪的战斗五行改变新池每组六只的排列。
		var original: Resource = _load_monster(path)
		if original != null:
			choices.append({"id": path, "element": 0, "label": original.MonsterName})
	return choices


## 从当前索引中指定一只新怪。菜单失效或输入了其他路径时不触发战斗。
## @param choice 由 list_choices 返回的资源标识。
## @return 属于本池的怪物资源，否则为 null。
func pick_specific(choice: String) -> Resource:
	for table: Dictionary in [habitats, legacy_habitats]:
		for paths: PackedStringArray in table.values():
			if paths.has(choice):
				return _load_monster(choice)
	return null


## 缺失路径由调用方回退，导出包内的资源重映射交给 ResourceLoader。
func _load_monster(path: String) -> Resource:
	if not ResourceLoader.exists(path):
		push_warning("遭遇资源缺失，沿用原组 " + path)
		return null
	return load(path) as Resource
