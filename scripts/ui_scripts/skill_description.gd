@tool
extends RefCounted

## 背包悬浮窗与怪物详情共用的技能排版。仅识别制表工具生成的目标和段落，不推算实际伤害。
## 目标短名必须与制表工具的 AIMS 对齐。扩散规则保留在效果下方，避免长标题挤掉技能名。
const TARGETS: Array[String] = ["自身", "单体", "全体", "随机单体", "逐段随机", "扩散"]
## 暖色标出直接攻击和生命代价，避免与下方状态说明的青色混淆。
const IMPACT: String = "#ffab86"
## 状态名和增益关键词共用青色，方便从效果找到对应的解释。
const STATUS: String = "#86e2c5"
## 顺序箭头用低亮金色，强调先后但不盖过数值。
const ARROW: String = "[color=#dcad64]→[/color]"


## 将原文 source 写入正文 body、目标 target 和注解 notes。compact 用于窄悬窗，每步独占一行。
## 普通物品和已有富文本原样传递。返回值为空，连续复用控件时也会清空上一条的附注。
static func present(source: String, body: RichTextLabel, target: Label, notes: RichTextLabel, compact: bool) -> void:
	target.hide()
	target.text = ""
	notes.hide()
	notes.text = ""
	# 只处理带标准目标前缀的纯文本。含有标记的内容由调用方决定样式。
	# 分隔符只切一次，避免后文同样出现间隔点时丢字。
	var parts := source.split(" · ", true, 1)
	if parts.size() != 2 or source.contains("[") or parts[1].is_empty():
		body.text = source
		return
	# 目标的括号内可能有邻位倍率等规则，需要完整保留。
	var heading := parts[0].split("（", true, 1)
	if heading[0] not in TARGETS or (heading.size() == 2 and not parts[0].ends_with("）")):
		body.text = source
		return

	target.text = heading[0]
	target.show()
	# 生成器只在第一段之后写状态解释，后续有多个状态时按原顺序逐条显示。
	var sections := parts[1].split("\n", true, 1)
	# 保留条件括号和动作顺序，窄面板将箭头放到下一行之首，避免折行后孤悬。
	var steps := sections[0].trim_suffix("。").split(" → ")
	for index: int in steps.size():
		steps[index] = _effect(steps[index])
	body.text = (("\n" if compact else "  ") + ARROW + " ").join(steps)

	# 每个状态只解释一次，按原文保留持续回合、层数上限和触发时点。
	var details := PackedStringArray()
	if heading.size() == 2:
		details.append(heading[1].trim_suffix("）"))
	if sections.size() == 2:
		for sentence: String in sections[1].split("。", false):
			# 状态解释按首个空格分出名称，对没有名称的备注保留整句。
			var pair := sentence.strip_edges().split(" ", false, 1)
			if pair.size() == 2:
				details.append("[color=%s]%s[/color]  %s" % [STATUS, pair[0], _explain(pair[1])])
			elif pair.size() == 1:
				details.append(pair[0])
	notes.text = "\n".join(details)
	notes.visible = not details.is_empty()


## 参数 step 为单个结算步骤，返回保留原数值的富文本。仅直接伤害换用威力单位，条件句保持完整。
static func _effect(step: String) -> String:
	if step.begins_with("物伤") or step.begins_with("法伤"):
		# 数字为每段基础威力，不能当成已扣除防御的固定伤害。
		var hits := step.substr(2).split("×", true, 1)
		if hits[0].is_valid_int() and (hits.size() == 1 or hits[1].is_valid_int()):
			# 物理和法术共用相同排版，多段招式额外注明段数。
			var kind := "物理" if step.begins_with("物伤") else "法术"
			# 单段只保留威力，多段保留乘号，避免把两段合计误读为单段。
			var amount: String = hits[0] if hits.size() == 1 else "%s × %s 段" % [hits[0], hits[1]]
			return "%s威力 [color=%s]%s[/color]" % [kind, IMPACT, amount]
	if step.begins_with("失去"):
		return "[color=%s]%s[/color]" % [IMPACT, step]
	if step.begins_with("获得") or step.begins_with("施加"):
		return "%s [color=%s]%s[/color]" % [step.left(2), STATUS, step.substr(2)]
	return step


## 参数 text 为单条状态解释。仅展开末尾独立的回合数，避免误改每回合和每隔数回合触发的规则。
static func _explain(text: String) -> String:
	# 末尾未写固定回合数时不补持续时间，护盾消失和叠层衰减规则沿用原文。
	var duration := text.rsplit("，", true, 1)
	if duration.size() == 2 and duration[1].ends_with("回合"):
		# 只接受纯数字，排除“每回合”“至下回合”等时机说明。
		var turns := duration[1].trim_suffix("回合")
		if turns.is_valid_int():
			return "%s，持续 %s 回合" % [duration[0], turns]
	return text
