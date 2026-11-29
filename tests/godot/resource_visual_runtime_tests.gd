extends Node2D

## 独立游戏进程验证真实视图状态和动画，并展示全部资源点外观。

var _checks: int = 0
var _failures: int = 0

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
	bg.size = Vector2(1280, 720)
	bg.z_index = -10
	add_child(bg)
	var title := Label.new()
	title.text = "资源点材质与尺寸预览 · 沿用原卡牌模板 · 变灰缩小表示再生中"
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
		_check(card.get_node("Visuals/PlayerView/Amount").text == "可采 3/3", "新资源点显示完整次数。")
		_check(not card.get_node("Visuals/PlayerView/Amount").visible, "可采资源不能显示再生提示。")
		_check(card.get_node("Visuals").scale.is_equal_approx(card.get_node("Interaction").scale), "命中区域必须随配置尺寸变化。")
	_check(views.size() == 45, "应加载全部45类资源。")
	var sample: Node2D = views[0]
	var instance: RefCounted = sample.call("GetTerrainInstanceOrNull")
	var behavior: Resource = instance.get("TerrainData").get("InteractionBehavior")
	var normal_tint: Color = sample.get_node("Visuals/PlayerView").material.get_shader_parameter("template_tint")
	var icon_scale: Vector2 = sample.get_node("Visuals/PlayerView/Icon").scale
	var origin: Vector2 = sample.position
	var time: Node = get_node("/root/TimeSystem")
	var now: int = int(time.get("TotalTimePassed"))
	for index: int in range(3):
		behavior.record_successful_harvest(instance, now)
		sample.call("SetInteractionDisabled", not behavior.can_harvest(instance, now))
		if index < 2:
			_check(sample.get_node("Visuals/PlayerView/Amount").text == "可采 %d/3" % (2 - index), "部分采集刷新次数。")
	_check(sample.get_node("Visuals/PlayerView/Amount").visible, "耗尽显示再生提示。")
	_check(not sample.get_node("Interaction").input_pickable, "耗尽关闭采集输入。")
	_check(not sample.get_node("AnimationPlayer").is_playing(), "耗尽停止呼吸与悬停。")
	_check(sample.get_node("Visuals/PlayerView/Icon").scale.x < icon_scale.x, "耗尽图标收缩。")
	_check(sample.get_node("Visuals/PlayerView").material.get_shader_parameter("template_tint") != normal_tint, "耗尽使用独立灰色卡框。")
	await get_tree().create_timer(2.0).timeout
	_check(sample.get_node("Visuals/PlayerView/Amount").visible, "现实等待不会恢复资源。")
	_check(not sample.get_node("AnimationPlayer").is_playing(), "待机动画不能覆盖耗尽状态。")
	_check(sample.position == origin and int(sample.get("collision_layer")) == 32, "外观切换不改变位置和物理层。")
	_check(not sample.get_node("Collision").disabled, "耗尽资源保留实体阻挡。")
	# 重建同一个状态，复现离开活动窗口后返回；新视图不能丢掉冷却状态。
	var restored: Node2D = load("res://scenes/ItemTerrian/Item.tscn").instantiate()
	add_child(restored)
	restored.call("InitializeTerrain", instance)
	restored.call("SetInteractionDisabled", not behavior.can_harvest(instance, now))
	_check(restored.get_node("Visuals/PlayerView/Amount").visible, "重建视图保留耗尽态。")
	_check(int(instance.get("RemainingGatheringCount")) == 0, "外观重建不产生采集次数。")
	restored.queue_free()
	var refresh: int = int(behavior.get("RefreshTimeCost"))
	time.call("PassTime", 40)
	sample.call("SetInteractionDisabled", not behavior.can_harvest(instance, now + 40))
	_check(sample.get_node("Visuals/PlayerView/Amount").text == "再生 %d" % (refresh - 40), "行动时间推进刷新剩余值。")
	time.call("PassTime", refresh - 40)
	sample.call("SetInteractionDisabled", not behavior.can_harvest(instance, now + refresh))
	_check(not sample.get_node("Visuals/PlayerView/Amount").visible, "到期隐藏再生提示。")
	_check(sample.get_node("Visuals/PlayerView/Amount").text == "可采 3/3", "到期恢复完整次数。")
	_check(sample.get_node("Interaction").input_pickable, "到期恢复鼠标输入。")
	_check(sample.get_node("AnimationPlayer").is_playing(), "到期恢复待机。")
	_check(sample.get_node("Visuals/PlayerView/Icon").scale.is_equal_approx(icon_scale), "到期恢复原图标尺寸。")
	_check(sample.get_node("Visuals/PlayerView").material.get_shader_parameter("template_tint") == normal_tint, "到期恢复原材质色。")
	var stack: RefCounted = load("res://resources/item/item_stack.gd").new()
	stack.set("Item", load("res://items/items/branch.tres"))
	stack.set("Amount", 2)
	var loot: Node2D = load("res://scenes/Loot/Loot.tscn").instantiate()
	add_child(loot)
	loot.call("InitializeLoot", stack)
	loot.call("PlayScatterFrom", Vector2(1160, 660), Vector2(1220, 660))
	await get_tree().create_timer(0.6).timeout
	_check(loot.get_node("Visuals").scale.x < 0.28, "散射结束保持较小掉落卡尺寸。")
	_check(loot.call("IsPickupAvailable"), "落地可拾取。")
	loot.call("_on_mouse_entered")
	await get_tree().create_timer(0.3).timeout
	_check(loot.get_node("Visuals/PlayerView/Label").visible, "悬停可查看掉落名称。")
	_check(loot.get_node("Visuals").scale.x < 0.29, "悬停不会弹回大卡框。")
	loot.call("_on_mouse_exited")
	_check(loot.get_node("Visuals/PlayerView/Label").visible, "原模板始终保留掉落名称。")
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
	print("RESOURCE_VISUAL_RESULT checks=%d failed=%d" % [_checks, _failures])
