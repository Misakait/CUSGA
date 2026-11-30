@tool
extends RefCounted

## 资源点和掉落物共用的卡面配色与标题排版，不持有采集或拾取状态。

## 根据原有材质色生成明亮主题色。
## @param tint 资源配置中的材质色。
## @return 保留色相、提升饱和度与亮度的卡框颜色。
static func BrightTint(tint: Color) -> Color:
	return Color.from_hsv(tint.h, maxf(tint.s, 0.68), maxf(tint.v, 0.92))


## 根据物品标签选择掉落卡颜色；未分类物品使用金橙色。
## @param item 实际掉落的物品配置。
## @return 与物品生态对应的明亮主题色。
static func LootTint(item: Resource) -> Color:
	var tags: Variant = item.get("ItemTags")
	if tags != null:
		for entry: StringName in tags:
			match String(entry):
				"wood": return Color("65ce25")
				"earth", "stone": return Color("ffae22")
				"water", "fishing": return Color("1dbef8")
				"fire": return Color("f57342")
				"gold": return Color("edc52d")
	return Color("ffae22")


## 为卡名保留大字，长名称按实际字宽分成两行。
## @param label 卡面独立标题节点。
## @param value 来自资源的真实名称。
## @return 无返回值。
static func SetName(label: Label, value: String) -> void:
	var font: Font = label.get_theme_font("font")
	var font_size: int = 28
	# 四字名称若仅差一点宽度，使用26号单行，避免只把“丛”等最后一个字挤到第二行。
	if font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x > 106.0 \
		and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x <= 106.0:
		font_size = 26
	var lines: PackedStringArray = _name_lines(font, value, font_size)
	# 两行仍放不下的旧物品只小幅缩字，不能再退回原来的11号小字。
	while font_size > 24 and lines.size() > 2:
		font_size -= 1
		lines = _name_lines(font, value, font_size)
	label.text = "\n".join(lines)
	label.add_theme_font_size_override("font_size", font_size)


static func _name_lines(font: Font, value: String, font_size: int) -> PackedStringArray:
	# “矿脉”作为完整词放在第二行，玩家更容易把材料名与资源点类型对应起来。
	if value.ends_with("矿脉") and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > 106.0:
		var material_name: String = value.trim_suffix("矿脉")
		if font.get_string_size(material_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= 106.0:
			return PackedStringArray([material_name, "矿脉"])
	var lines: PackedStringArray = []
	var line: String = ""
	for letter: String in value:
		if not line.is_empty() and font.get_string_size(line + letter, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > 106.0:
			lines.append(line)
			line = ""
		line += letter
	lines.append(line)
	return lines


## 播放一次悬停挤压回弹，结束时精确回到静止大小，不启动呼吸或染色。
## @param player 当前卡片的动画播放器，动画库按实例复制。
## @param resting_scale 当前正常或恢复态的静止缩放。
## @param config 现有动作参数，读取悬停时长与两段挤压倍率。
## @return 无返回值。
static func PlayHoverBounce(player: AnimationPlayer, resting_scale: Vector2, config: Resource) -> void:
	player.stop()
	var library: AnimationLibrary = player.get_animation_library("")
	if library == null or not library.has_animation("Hover"):
		return
	library = library.duplicate(true) as AnimationLibrary
	player.remove_animation_library("")
	player.add_animation_library("", library)
	var hover: Animation = library.get_animation("Hover")
	var duration: float = float(config.get("HoverDuration")) if config != null else 0.25
	var squash: Vector2 = config.get("HoverSquash") if config != null else Vector2(0.92, 1.08)
	var stretch: Vector2 = config.get("HoverStretch") if config != null else Vector2(1.08, 0.95)
	var moments: Array[float] = [0.0, duration * 0.28, duration * 0.64, duration]
	var values: Array[Vector2] = [resting_scale, resting_scale * squash, resting_scale * stretch, resting_scale]
	for index: int in range(moments.size()):
		hover.track_set_key_time(0, index, moments[index])
		hover.track_set_key_value(0, index, values[index])
	# 原悬停轨道还会染色；只保留一次尺寸弹跳，避免文字在查看详情时闪动。
	hover.track_set_enabled(1, false)
	hover.loop_mode = Animation.LOOP_NONE
	hover.length = duration
	player.active = true
	player.play("Hover")
	player.advance(0.0)
