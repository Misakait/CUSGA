extends Node2D

## 独立游戏进程验证真实视图状态和动画，并展示全部资源点外观。

var _checks: int = 0
var _failures: int = 0

class HoverBoard extends Node:
	signal CardHoverStarted(card: Node2D)
	signal CardHoverEnded(card: Node2D)
	signal CardRemoved(card: Node2D)

class InspectionGate extends Node:
	var allowed: bool = true
	## 无参数；返回测试场景当前是否允许世界交互。
	func CanUseWorld() -> bool:
		return allowed and not get_tree().paused

## 无参数，无返回值；延后一帧执行以便场景、字体与时间单例就绪。
func _ready() -> void:
	call_deferred("_run")

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("资源外观测试：" + message)

func _card(data: Resource, position_value: Vector2) -> Node2D:
	var instance: RefCounted = load("res://resources/interaction/terrain_instance.gd").new()
	instance.set("TerrainData", data)
	data.get("InteractionBehavior").ensure_state(instance)
	var card: Node2D = load("res://scenes/ItemTerrian/Item.tscn").instantiate()
	add_child(card)
	card.position = position_value
	# 展示倍率模拟主场景相机的1.5倍缩放，不修改生产场景尺寸。
	card.scale *= 1.5
	card.call("InitializeTerrain", instance)
	return card

func _run() -> void:
	await get_tree().process_frame
	var bg := ColorRect.new()
	bg.color = Color("17222a")
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.size = Vector2(1280, 720)
	bg.z_index = -10
	add_child(bg)
	var title := Label.new()
	title.text = "圆角资源卡 · 大字名称 · 可采集 / 恢复中 · 小卡为可拾取掉落物"
	title.position = Vector2(28, 14)
	title.add_theme_font_size_override("font_size", 22)
	add_child(title)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://resources/content/content_manifest.json"))
	var unique: Dictionary = {}
	for map: Dictionary in manifest.maps:
		var profile: Resource = load("res://" + map.profile)
		for entry: Resource in profile.get("TerrainPool"):
			var data: Resource = entry.get("TerrainData")
			unique[data.get("CardIcon").resource_path.get_file().get_basename()] = data
	var keys: Array = unique.keys()
	keys.sort()
	var views: Array[Node2D] = []
	for index: int in range(keys.size()):
		var card: Node2D = _card(unique[keys[index]], Vector2(70 + (index % 9) * 140, 115 + (index / 9) * 118))
		views.append(card)
		_check(card.get_node("Visuals/PlayerView/Amount").text == "3/3", "新资源点显示完整次数。")
		_check(card.get_node("Visuals/PlayerView/StateLabel").text == "可采集", "可采状态在独立底栏显示。")
		_check(card.get_node("Visuals").scale.is_equal_approx(card.get_node("Interaction").scale), "命中区域必须随配置尺寸变化。")
		var name_label: Label = card.get_node("Visuals/PlayerView/Label")
		var lines: PackedStringArray = name_label.text.split("\n")
		var name_fits: bool = lines.size() <= 2
		for line: String in lines:
			name_fits = name_fits and name_label.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, name_label.get_theme_font_size("font_size")).x <= 106.0
		_check(name_fits and name_label.text.replace("\n", "") == card.call("GetCardDisplayName"), "全部生产资源名称按两行完整显示，不缩成小字。")
		_check(name_label.position.y + name_label.size.y <= 64.0, "大字标题不得挤入中央图标区域。")
		_check(name_label.get_theme_font_size("font_size") >= 26, "生产资源名称至少26号，明显大于旧版。")
		_check(card.get_node("Visuals/PlayerView/StateLabel").get_theme_font_size("font_size") == 22, "底栏状态字号从11提高到22。")
		_check(not card.get_node("AnimationPlayer").is_playing(), "资源点在鼠标进入前不播放呼吸。")
	_check(views.size() == 45, "应加载全部45类资源。")
	var sample: Node2D = views[0]
	var instance: RefCounted = sample.call("GetTerrainInstanceOrNull")
	var behavior: Resource = instance.get("TerrainData").get("InteractionBehavior")
	var normal_tint: Color = sample.get_node("Visuals/PlayerView").material.get_shader_parameter("template_tint")
	var icon_scale: Vector2 = sample.get_node("Visuals/PlayerView/Icon").scale
	var origin: Vector2 = sample.position
	var normal_scale: Vector2 = sample.get_node("Visuals").scale
	await _test_enter_bounce(sample, normal_scale)
	var time: Node = get_node("/root/TimeSystem")
	var now: int = int(time.get("TotalTimePassed"))
	for index: int in range(3):
		behavior.record_successful_harvest(instance, now)
		sample.call("SetInteractionDisabled", not behavior.can_harvest(instance, now))
		if index < 2:
			_check(sample.get_node("Visuals/PlayerView/Amount").text == "%d/3" % (2 - index), "部分采集刷新次数。")
	_check(sample.get_node("Visuals/PlayerView/StateLabel").text == "恢复中", "耗尽切换底栏状态。")
	_check(sample.get_node("Interaction").input_pickable, "耗尽仍保留鼠标检测供详情使用，采集由状态门禁阻止。")
	_check(not sample.get_node("AnimationPlayer").is_playing(), "耗尽停止呼吸与悬停。")
	_check(sample.get_node("Visuals/PlayerView/Icon").scale.x < icon_scale.x, "耗尽图标收缩。")
	_check(sample.get_node("Visuals/PlayerView").material.get_shader_parameter("restoring"), "耗尽使用独立恢复配色。")
	await _test_enter_bounce(sample, normal_scale * 0.72)
	await get_tree().create_timer(2.0).timeout
	_check(sample.get_node("Visuals/PlayerView/StateLabel").text == "恢复中", "现实等待不会恢复资源。")
	_check(not sample.get_node("AnimationPlayer").is_playing(), "待机动画不能覆盖耗尽状态。")
	_check(sample.position == origin and int(sample.get("collision_layer")) == 32, "外观切换不改变位置和物理层。")
	_check(not sample.get_node("Collision").disabled, "耗尽资源保留实体阻挡。")
	# 重建同一个状态，复现离开活动窗口后返回；新视图不能丢掉冷却状态。
	var restored: Node2D = load("res://scenes/ItemTerrian/Item.tscn").instantiate()
	add_child(restored)
	restored.call("InitializeTerrain", instance)
	restored.call("SetInteractionDisabled", not behavior.can_harvest(instance, now))
	_check(restored.get_node("Visuals/PlayerView/StateLabel").text == "恢复中", "重建视图保留耗尽态。")
	_check(int(instance.get("RemainingGatheringCount")) == 0, "外观重建不产生采集次数。")
	restored.queue_free()
	var refresh: int = int(behavior.get("RefreshTimeCost"))
	time.call("PassTime", 40)
	sample.call("SetInteractionDisabled", not behavior.can_harvest(instance, now + 40))
	_check(sample.get_node("Visuals/PlayerView/Amount").text == str(refresh - 40), "行动时间推进刷新剩余值。")
	time.call("PassTime", refresh - 40)
	sample.call("SetInteractionDisabled", not behavior.can_harvest(instance, now + refresh))
	_check(sample.get_node("Visuals/PlayerView/StateLabel").text == "可采集", "到期切回可采状态。")
	_check(sample.get_node("Visuals/PlayerView/Amount").text == "3/3", "到期恢复完整次数。")
	_check(sample.get_node("Interaction").input_pickable, "到期恢复鼠标输入。")
	_check(not sample.get_node("AnimationPlayer").is_playing(), "到期恢复后仍保持静止。")
	_check(sample.get_node("Visuals/PlayerView/Icon").scale.is_equal_approx(icon_scale), "到期恢复原图标尺寸。")
	_check(sample.get_node("Visuals/PlayerView").material.get_shader_parameter("template_tint") == normal_tint, "到期恢复原材质色。")
	_check(not sample.get_node("Visuals/PlayerView").material.get_shader_parameter("restoring"), "到期关闭恢复配色。")
	var stack: RefCounted = load("res://resources/item/item_stack.gd").new()
	stack.set("Item", load("res://items/items/branch.tres"))
	stack.set("Amount", 2)
	var loot: Node2D = load("res://scenes/Loot/Loot.tscn").instantiate()
	add_child(loot)
	loot.call("InitializeLoot", stack)
	_check(loot.get_node("Visuals/PlayerView/StateLabel").text == "可拾取", "掉落物使用独立拾取状态。")
	_check(loot.get_node("Visuals/PlayerView/Amount").text == "2", "旧多件堆叠仍能显示数量。")
	await _test_enter_bounce(loot, Vector2.ONE * 0.26)
	await _test_hover_details(sample, loot)
	loot.call("PlayScatterFrom", Vector2(1160, 660), Vector2(1220, 660))
	await get_tree().create_timer(0.6).timeout
	_check(loot.get_node("Visuals").scale.x < 0.28, "散射结束保持较小掉落卡尺寸。")
	_check(not loot.get_node("AnimationPlayer").is_playing(), "落地后不再播放呼吸。")
	_check(loot.call("IsPickupAvailable"), "落地可拾取。")
	loot.call("_on_mouse_entered")
	await get_tree().create_timer(0.3).timeout
	_check(loot.get_node("Visuals/PlayerView/Label").visible, "悬停可查看掉落名称。")
	_check(loot.get_node("Visuals").scale.is_equal_approx(Vector2.ONE * 0.26), "悬停保持掉落卡固定倍率。")
	loot.call("_on_mouse_exited")
	_check(loot.get_node("Visuals/PlayerView/Label").visible, "圆角模板始终保留掉落名称。")
	var finished: Array = [false]
	loot.call("PlayFlyTo", Vector2(1250, 680), func() -> void: finished[0] = true)
	await get_tree().create_timer(0.5).timeout
	# Godot会把零缩放钳制到约0.00001；验证不可见阈值，不能要求浮点向量严格等于零。
	_check(finished[0] and loot.get_node("Visuals").scale.length() < 0.001, "拾取飞入仍能缩小到消失。")
	_check(not loot.call("IsPickupAvailable"), "飞入期间不可重复拾取。")
	loot.queue_free()
	# 留下耗尽示例供截图对比；所有验证均已完成，不继续改变玩法时间。
	for index: int in [0, 10, 20, 30, 40]:
		var card: Node2D = views[index]
		var terrain: RefCounted = card.call("GetTerrainInstanceOrNull")
		var rule: Resource = terrain.get("TerrainData").get("InteractionBehavior")
		for count: int in range(3):
			rule.record_successful_harvest(terrain, int(time.get("TotalTimePassed")))
		card.call("SetInteractionDisabled", true)
	# 留下五行掉落卡供实机截图；只生成视图，不修改玩家背包或持久化存档。
	var examples: Array[String] = ["res://items/items/branch.tres", "res://resources/content/items/earth_clay.tres", "res://resources/content/items/water_pearl.tres", "res://resources/content/items/fire_ember.tres", "res://resources/content/items/gold_iron.tres"]
	for index: int in range(examples.size()):
		var drop_stack: RefCounted = load("res://resources/item/item_stack.gd").new()
		drop_stack.set("Item", load(examples[index]))
		drop_stack.set("Amount", 1)
		var drop: Node2D = load("res://scenes/Loot/Loot.tscn").instantiate()
		add_child(drop)
		drop.position = Vector2(650 + index * 110, 670)
		drop.scale *= 1.5
		drop.call("InitializeLoot", drop_stack)
		_check(not drop.get_node("Visuals/PlayerView/Amount").visible, "单件掉落不显示虚假的数量。")
		_check(drop.get_node("Visuals/PlayerView/StateLabel").text == "可拾取", "各生态掉落显示拾取状态。")
	print("RESOURCE_VISUAL_RESULT checks=%d failed=%d" % [_checks, _failures])


func _test_enter_bounce(card: Node2D, resting_scale: Vector2) -> void:
	var visual: Node2D = card.get_node("Visuals")
	var player: AnimationPlayer = card.get_node("AnimationPlayer")
	var location: Vector2 = card.position
	var hit_scale: Vector2 = card.get_node("Interaction").scale
	var color: Color = visual.modulate
	card.call("_on_mouse_entered")
	await get_tree().create_timer(0.09).timeout
	_check(player.is_playing() and not visual.scale.is_equal_approx(resting_scale), "鼠标进入后确实出现短促挤压回弹。")
	_check(card.position == location and card.get_node("Interaction").scale == hit_scale, "弹跳只影响外观，不改变根坐标和鼠标命中。")
	card.call("_on_mouse_entered")
	await get_tree().create_timer(0.20).timeout
	_check(not player.is_playing() and visual.scale.is_equal_approx(resting_scale), "重复进入信号不会重播，0.25秒后精确回到原大小。")
	await get_tree().create_timer(0.5).timeout
	_check(not player.is_playing() and visual.scale.is_equal_approx(resting_scale) and visual.modulate == color, "停留后保持静止，不呼吸也不染色。")
	card.call("_on_mouse_exited")
	card.call("_on_mouse_entered")
	await get_tree().create_timer(0.04).timeout
	card.call("_on_mouse_exited")
	_check(not player.is_playing() and visual.scale.is_equal_approx(resting_scale), "快速离开时取消未完成的弹跳并立即复位。")
	await get_tree().create_timer(0.3).timeout
	_check(visual.scale.is_equal_approx(resting_scale), "取消后旧动画不会再次改变卡片大小。")


func _test_hover_details(sample: Node2D, loot: Node2D) -> void:
	var board := HoverBoard.new()
	var gate := InspectionGate.new()
	var panel: TooltipPanel = load("res://scenes/ui_scenes/TooltipPanel.tscn").instantiate()
	add_child(board)
	add_child(gate)
	add_child(panel)
	var binding: Node = load("res://core/ui/world_resource_tooltip.gd").new()
	binding.process_mode = Node.PROCESS_MODE_ALWAYS
	binding.set("BoardControllerPath", board.get_path())
	binding.set("CoordinatorPath", gate.get_path())
	binding.set("TooltipPanelPath", panel.get_path())
	binding.set("PlayerPath", NodePath(""))
	add_child(binding)
	var bindings: Array = []
	for card: Node2D in [sample, loot]:
		var entered: Callable = func(target: Node2D) -> void: board.CardHoverStarted.emit(target)
		var exited: Callable = func(target: Node2D) -> void: board.CardHoverEnded.emit(target)
		card.connect("HoverStarted", entered)
		card.connect("HoverEnded", exited)
		bindings.append([card, entered, exited])
	sample.call("_on_mouse_entered")
	await get_tree().create_timer(0.2).timeout
	_check(not panel._is_visible and panel._pending_show, "未达到0.8秒时不显示详情。")
	sample.call("_on_mouse_exited")
	await get_tree().create_timer(0.9).timeout
	_check(not panel.visible and not panel._pending_show, "提前移开会取消延迟，不留下幽灵提示。")
	sample.call("_on_mouse_entered")
	await get_tree().create_timer(1.05).timeout
	_check(panel._is_visible and panel.title_label.text == sample.call("GetCardDisplayName"), "资源详情复用原面板并显示完整名称。")
	_check(panel.description_label.text.contains("剩余采集：3/3") and panel.description_label.text.contains("本次采集消耗"), "详情显示实际次数与行动消耗。")
	var terrain: RefCounted = sample.call("GetTerrainInstanceOrNull")
	var rule: Resource = terrain.get("TerrainData").get("InteractionBehavior")
	var time: Node = get_node("/root/TimeSystem")
	var now: int = int(time.get("TotalTimePassed"))
	for index: int in range(3):
		rule.record_successful_harvest(terrain, now)
	sample.call("SetInteractionDisabled", true)
	await get_tree().create_timer(0.25).timeout
	_check(panel._is_visible and panel.description_label.text.contains("恢复中"), "已显示的资源详情跟随耗尽状态刷新。")
	sample.call("_on_mouse_exited")
	sample.call("_on_mouse_entered")
	await get_tree().create_timer(1.05).timeout
	_check(panel._is_visible and panel.description_label.text.contains("距离恢复"), "冷却中的资源也能悬停查看恢复时间。")
	time.call("PassTime", int(rule.get("RefreshTimeCost")))
	sample.call("SetInteractionDisabled", not rule.can_harvest(terrain, int(time.get("TotalTimePassed"))))
	await get_tree().create_timer(0.25).timeout
	_check(panel.description_label.text.contains("剩余采集：3/3") and not panel.description_label.text.contains("状态：恢复中"), "恢复后详情更新为完整次数。")
	# 切换目标后重新等待，旧目标迟到的退出信号不能关闭新目标提示。
	loot.call("_on_mouse_entered")
	sample.call("_on_mouse_exited")
	await get_tree().create_timer(0.2).timeout
	_check(not panel._is_visible and panel._pending_show, "切换掉落物重新等待悬停延迟。")
	await get_tree().create_timer(0.85).timeout
	_check(panel._is_visible and panel.title_label.text == "树枝" and panel.description_label.text.contains("数量：2"), "掉落详情显示真实名称、数量与说明。")
	loot.call("DisableForPickup")
	await get_tree().create_timer(0.2).timeout
	_check(not panel._is_visible and not panel._pending_show, "开始拾取立即取消详情及延迟。")
	loot.call("SetInteractionDisabled", false)
	loot.call("_on_mouse_entered")
	board.CardRemoved.emit(loot)
	await get_tree().create_timer(0.9).timeout
	_check(not panel.visible and not panel._pending_show, "房间移除目标后不能弹出旧详情。")
	loot.call("_on_mouse_exited")
	sample.call("_on_mouse_entered")
	get_tree().paused = true
	await get_tree().create_timer(0.2).timeout
	_check(not panel._pending_show, "暂停时也能取消世界悬停，不能延迟显示到菜单上。")
	get_tree().paused = false
	sample.call("_on_mouse_exited")
	sample.call("_on_mouse_entered")
	panel.show_tooltip("背包物品", "其他界面接管的提示")
	sample.call("_on_mouse_exited")
	_check(panel._pending_show and panel._target_title == "背包物品", "世界悬停清理不能关闭其他界面刚接管的详情。")
	panel.hide_tooltip()
	for entry: Array in bindings:
		entry[0].disconnect("HoverStarted", entry[1])
		entry[0].disconnect("HoverEnded", entry[2])
	binding.queue_free()
	await get_tree().process_frame
	board.queue_free()
	gate.queue_free()
	panel.queue_free()
