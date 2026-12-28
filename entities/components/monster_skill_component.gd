extends Node

## 怪物战斗技能集合组件的并行 GDScript 实现。
##
## 组件只读取 SkillSet 的 Skills 数组和条目协议，保留旧 C# MonsterSkillSetData、
## MonsterSkillEntryData 与 CombatSkillData 的 Resource 身份；战斗执行仍由技能本体负责。

## 怪物技能集合 Resource；可承载旧 C# 或 GDScript 实现。
@export var SkillSet: Resource

## 预览值对象脚本，避免声明会与 C# 类型冲突的 class_name。
const MONSTER_SKILL_PREVIEW_SCRIPT: GDScript = preload("res://resources/monster/monster_skill_preview.gd")

## 下一次计划在当前循环中的位置，从 0 开始。相同种类的怪物各走自己的进度。
var _next_step: int = 0
## 首领一旦转入半血招式就不再切回，避免靠回血重复触发首招。
var _desperate: bool = false


## 场景加载后校验技能集合，保持旧组件的诊断时机。
## 返回值：无。
func _ready() -> void:
	_validate_skill_set()


## 在运行时替换当前怪物技能集合并立即校验。
## 参数 skill_set：包含 Skills 数组的旧 C# 或 GDScript Resource。
## 返回值：无。
func Initialize(skill_set: Resource) -> void:
	# 只在初始化时准备一次，对手详情、意图锁定和实际施放必须看到同一组技能。
	SkillSet = (
		skill_set.prepare_for_battle()
		if skill_set != null and skill_set.has_method("prepare_for_battle") else skill_set
	)
	_next_step = 0
	_desperate = false
	_validate_skill_set()


## 获取当前怪物配置的非空战斗技能。
## 返回值：按配置顺序排列、仅包含有效 Skill Resource 的数组。
func GetCombatSkills() -> Array[Resource]:
	var result: Array[Resource] = []
	for entry: Resource in _read_skill_entries():
		var skill := _read_combat_skill(entry)
		if skill != null:
			result.append(skill)
	return result


## 为怪物自动回合选择一个已配置的战斗技能。
## 返回值：随机有效技能；没有技能时返回 null。
## 配有行动循环的技能集按顺序选招。调用会推进一次循环，展示时使用 GetSkillPreviews。
func GetRandomCombatSkill() -> Resource:
	var skills := GetCombatSkills()
	if skills.is_empty():
		return null
	# 预告控制器只为一次行动调用一次。已锁定的技能不因玩家随后打到半血而被替换。
	var order: PackedInt32Array = _read_order(&"action_order")
	if not order.is_empty():
		# 只有配了第二阶段才读取生命。掉血后从新循环首招开始，普通怪保持原顺序。
		var second: PackedInt32Array = _read_order(&"desperate_order")
		if not second.is_empty():
			if not _desperate and _at_half_health():
				_desperate = true
				_next_step = 0
			if _desperate:
				order = second
		# 允许检查器在运行时缩短循环，越界招式回退到原有随机选择。
		var number: int = order[_next_step % order.size()]
		_next_step = (_next_step + 1) % order.size()
		if number > 0 and number <= skills.size():
			return skills[number - 1]
	return skills[randi() % skills.size()]


## 旧技能集合可能只有 Skills 字段，缺少顺序视同随机行动。
func _read_order(field: StringName) -> PackedInt32Array:
	# 读取配置副本，战斗状态从不回写到共享的技能集。
	var value: Variant = SkillSet.get(field) if SkillSet != null else null
	return value if value is PackedInt32Array else PackedInt32Array()


## 正式场景的生命与技能组件同级，独立预览场景没有生命组件时不提前变招。
func _at_half_health() -> bool:
	# 每次计划只查看一次实际生命，避免注册跨战斗的事件。
	var health: Node = get_node_or_null("../HealthComponent")
	return health != null and health.MaxValue > 0 and health.CurrentValue * 2 <= health.MaxValue


## 构建用于 UI 预览的只读展示数据。
## 返回值：按配置顺序排列、仅包含可见且有效技能的预览值对象。
func GetSkillPreviews() -> Array[RefCounted]:
	var result: Array[RefCounted] = []
	for entry: Resource in _read_skill_entries():
		if entry == null or not _read_visible_in_preview(entry):
			continue
		var skill := _read_combat_skill(entry)
		if skill == null:
			continue
		result.append(MONSTER_SKILL_PREVIEW_SCRIPT.new(skill, _read_preview_description(entry)))
	# 只在全部招式都可见时解释编号，隐藏技能的旧集合仍遵守原来的可见性约定。
	var order: PackedInt32Array = _read_order(&"action_order")
	if not result.is_empty() and not order.is_empty() and result.size() == GetCombatSkills().size():
		# 第一项旁只列一遍循环，玩家可以对照头顶预告与面板技能编号。
		# 编号只用于关联配置，两个界面均直接显示对应的招式名，原名和说明不拼接展示前缀。
		var caption: String = _order_text(order, result)
		result[0].NormalOrderText = caption
		# 第二阶段按实际配置展示，同一行保留首领变招条件。
		# 详情区用独立阶段栏承载条件和技能顺序，避免与常规动作串在一起。
		var second: PackedInt32Array = _read_order(&"desperate_order")
		if not caption.is_empty() and not second.is_empty():
			result[0].DesperateOrderText = _order_text(second, result)
	return result


## 招式顺序仅用于显示，打开详情不会推进计划。
## 参数 order 是从 1 开始的槽位，previews 为完整可见预览。返回按实际顺序连接的名称，越界时不猜测随机招式。
func _order_text(order: PackedInt32Array, previews: Array[RefCounted]) -> String:
	# 逐项转成文本，兼容检查器配置的多位招式编号。
	var numbers: PackedStringArray = []
	for number in order:
		if number < 1 or number > previews.size():
			return ""
		# 空白技能名与详情面板采用相同的占位文案，保留重复出手及其原有位置。
		var move_name := String(previews[number - 1].DisplayName).strip_edges()
		numbers.append(move_name if not move_name.is_empty() else "未命名技能")
	return " → ".join(numbers)


## 校验集合及条目，保留旧 C# 组件的 warning 语义而不阻断战斗启动。
func _validate_skill_set() -> void:
	if SkillSet == null:
		push_warning("%s has no MonsterSkillSetData." % _host_name())
		return
	for entry: Resource in _read_skill_entries():
		if entry == null:
			push_warning("%s has null skill entry in MonsterSkillSetData." % _host_name())
			continue
		if _read_combat_skill(entry) == null:
			push_warning("%s has MonsterSkillEntryData with null CombatSkillData." % _host_name())


## 读取技能集合中的条目数组，并兼容 C# Godot.Collections.Array。
## 返回值：过滤掉非 Resource 值后的技能条目数组。
func _read_skill_entries() -> Array[Resource]:
	var result: Array[Resource] = []
	if SkillSet == null:
		return result
	var raw_skills: Variant = SkillSet.get("Skills")
	if raw_skills == null or not (raw_skills is Array):
		return result
	for value: Variant in raw_skills:
		if value is Resource:
			result.append(value as Resource)
		else:
			# 保留空值的位置供校验诊断，但公开技能列表会自动跳过它。
			result.append(null)
	return result


## 从技能条目中读取 CombatSkillData 或兼容的技能 Resource。
## 参数 entry：待读取的技能条目 Resource。
## 返回值：条目中的技能 Resource；字段缺失或为空时返回 null。
func _read_combat_skill(entry: Resource) -> Resource:
	if entry == null:
		return null
	var value: Variant = entry.get("Skill")
	return value as Resource


## 读取预览可见标志；字段缺失时按旧默认值 true 处理。
## 参数 entry：待读取的技能条目 Resource。
## 返回值：是否应显示在技能预览中。
func _read_visible_in_preview(entry: Resource) -> bool:
	if entry == null:
		return false
	var value: Variant = entry.get("VisibleInPreview")
	return true if value == null else bool(value)


## 读取技能条目的预览说明，保持覆盖文本和技能描述回退顺序。
## 参数 entry：待读取的技能条目 Resource。
## 返回值：预览说明；缺少方法时返回空字符串。
func _read_preview_description(entry: Resource) -> String:
	if entry == null or not entry.has_method("GetPreviewDescription"):
		return ""
	return str(entry.call("GetPreviewDescription"))


## 返回宿主节点名称，供 warning 保持旧诊断上下文。
## 返回值：父节点名称；没有父节点时返回空字符串。
func _host_name() -> String:
	var host := get_parent()
	return "" if host == null else str(host.name)
