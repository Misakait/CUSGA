extends Node

signal battle_ended(is_victory: bool)

#region onready
@onready var deck_manager = $DeckManager
@onready var player_hand = $PlayerHand
@onready var control_lock = $ControlLock
@onready var player_manager = $PlayerManager
@onready var monster_manager = $MonsterManager
@onready var action_timeline = $UI/ActionTimeline
## 战斗卡牌输入入口；详情面板显示期间必须停掉它的世界射线输入，避免点击穿透。
@onready var card_manager = $CardManager
## 怪物详情面板；整场战斗只有这一个实例，由本节点统一更新与关闭。
@onready var monster_detail_panel = $MonsterDetailLayer/MonsterDetailPanel
## 战斗反馈导演只负责播放行动与结算表现，不参与行动队列或伤害规则。
@onready var combat_feedback_director: CombatFeedbackDirector = $CombatFeedbackDirector
#endregion

#region exprot
@export_group("初始化参数")
@export var starting_deck_data: Array[Resource] ##初始携带的卡组 Resource，兼容 C# 与 GDScript SkillCardData。
@export var starting_monster_data: Array[Resource] ##初始怪物的卡牌数据，兼容旧 C# MonsterData 与 GDScript monster_data.gd。
@export var card_scene: PackedScene

@export_group("视觉缩放参数")
@export var monster_normal_scale: Vector2 = Vector2(1.5, 1.5) ## 怪物正常大小
@export var monster_turn_scale: Vector2 = Vector2(1.6, 1.6) ## 怪物回合时放大
@export var scale_tween_duration: float = 0.2 ## 缩放动画过渡时间

@export_group("游戏参数")
@export var turn_draw_count:int = 5 ##每回合摸牌数
@export var action_total:float = 500.0 ##行动值总值；与局外时间统一为 1 行动值 = 1 时间点

@export_group("局外时间联动")
## 每 1 点战斗行动值折算成多少点局外时间。
## 统一后固定为 1.0：1 点战斗行动值就是 1 点局外时间。保留导出参数用于调试或兼容
## 旧配置；设为 0 可关闭联动，负数按 0 处理。
@export_range(0.0, 1.0, 0.001, "or_greater") var battle_action_value_to_time_multiplier: float = 1.0
#endregion

#region 其他参数
const CONTEXT_SCRIPT_PATH : String = "res://core/combat/skills/skill_execution_context.gd"
const DAMAGE_PAYLOAD_SCRIPT_PATH : String = "res://core/combat/damage_payload.gd"
const SKILL_TARGETING_TYPE := preload("res://scripts/generated/SkillTargetingType.gd")
const SKILL_CARD_DIR_PATH : String = "res://resources/skill_cards" ## 技能卡资源目录，用于反查怪物技能的显示名
const TIME_SYSTEM_PATH: NodePath = ^"/root/TimeSystem"
const BATTLE_TIME_BRIDGE_SCRIPT: GDScript = preload("res://core/combat/battle_time_bridge.gd")
## 行为预告组件独立负责选牌缓存与分类展示，战斗管理器只通知回合边界。
const BATTLE_INTENT_CONTROLLER_SCRIPT: GDScript = preload("res://scripts/battle_scripts/battle_intent_controller.gd")

## 每场战斗拥有独立的预告计划，避免不同战斗共享怪物或技能选择。
var _battle_intents: RefCounted = BATTLE_INTENT_CONTROLLER_SCRIPT.new()

## 局外时间节点；默认解析 /root/TimeSystem，测试或特殊场景可在进入场景树前注入。
var TimeSystemNode: Node = null

## 换算桥只保存当前战斗内的小数余量，不持有局外时间权威。
var _battle_time_bridge: RefCounted = BATTLE_TIME_BRIDGE_SCRIPT.new()

## 缺少时间节点只告警一次，避免每个 ATB 回合都刷屏。
var _time_system_warning_emitted: bool = false

## 战斗状态机的状态定义
enum BattleState {
	COMBAT_START,    ## 战斗初始化
	CALCULATE_TURN,  ## 基于速度计算行动顺序（谁先到0谁行动）
	PLAYER_TURN,     ## 玩家回合（可拖拽卡牌）
	ENEMY_TURN,      ## 敌人回合（执行AI逻辑）
	EXECUTE_ACTIONS, ## 执行行动队列（结算动画与效果）
	TURN_END,        ## 回合结束清理与胜负判定
	COMBAT_END       ## 战斗完全结束
}
var current_state: BattleState = BattleState.COMBAT_START ## 当前战斗状态

## 行动队列：用于存放玩家打出的卡牌或敌人的攻击行为。
## 确保所有行为排队依次执行，方便做动画延时与视觉表现。
var action_queue: Array[Action] = []

## 当前正在行动的实体（玩家 player_manager 或某个特定的怪物实体）
var active_entity: Variant = null

## 通过技能卡资源反查怪物技能显示名的缓存
var _combat_skill_display_name_map: Dictionary = {}
var _combat_skill_display_name_map_ready: bool = false
#endregion

## 获取当前场上所有的战斗实体，用于传给 UI 行动轴等系统
func get_all_combatants() -> Array:
	var combatants = []
	if player_manager:
		combatants.append(player_manager)
	if monster_manager and monster_manager.active_monsters:
		combatants.append_array(monster_manager.active_monsters)
	return combatants

func _unwrap_combat_entity(entity: Variant) -> Node:
	# 将包装器节点解包为真实的 C# 实体节点（用于技能结算）
	if entity and entity.has_method("get_combat_entity"):
		return entity.get_combat_entity()
	return entity

func _is_player_actor(actor: Variant) -> bool:
	# 判断是否是玩家行动实体（PlayerManager）
	return actor == player_manager

func _is_monster_actor(actor: Variant) -> bool:
	# 判断是否是场上怪物实体
	return monster_manager and monster_manager.active_monsters and monster_manager.active_monsters.has(actor)

func _get_enemies_for_source(source: Variant) -> Array:
	# 根据施法者/攻击者阵营动态取得敌人列表
	if _is_player_actor(source):
		if monster_manager and monster_manager.active_monsters:
			return monster_manager.active_monsters.duplicate()
		return []
	if _is_monster_actor(source):
		var enemies: Array = []
		if player_manager:
			enemies.append(player_manager)
		return enemies
	if monster_manager and monster_manager.active_monsters:
		return monster_manager.active_monsters.duplicate()
	return []

func _collect_real_enemy_candidates_for_source(source: Variant) -> Array[Node]:
	# 在技能开始时锁定敌方候选池，避免多段随机伤害命中新刷出的敌人。
	var candidates: Array[Node] = []
	for enemy in _get_enemies_for_source(source):
		var real_enemy = _unwrap_combat_entity(enemy)
		if real_enemy:
			candidates.append(real_enemy)
	return candidates

## 统一处理怪物视觉缩放：只缩放卡面与内部内容，血条不参与缩放。
## @param monster 需要缩放的怪物节点。
## @param target_scale 怪物卡面 Sprite2D 的目标缩放值。
## @return void 无返回值。
func _tween_monster_visual_scale(monster: Node, target_scale: Vector2) -> void:
	if not monster:
		return

	if monster.has_method("TweenVisualScale"):
		# 统一调用 Monster 自身的视觉缩放接口，只放大卡牌与内部内容，避免 HealthBar 被父节点 scale 连带放大。
		monster.call("TweenVisualScale", target_scale, scale_tween_duration)
	elif monster.has_node("Sprite2D"):
		# 兜底兼容旧节点结构：没有统一接口时至少保持卡面本体能放大/还原。
		var tween = create_tween()
		tween.tween_property(monster.get_node("Sprite2D"), "scale", target_scale, scale_tween_duration)

func _pick_random_from(list: Array):
	# 从列表中安全随机选择一个元素
	if not list or list.is_empty():
		return null
	return list.pick_random()


func _is_active_entity_valid() -> bool:
	# 避免引用已被销毁的节点，防止战斗流程中断
	if active_entity == null:
		return false
	if not is_instance_valid(active_entity):
		active_entity = null
		return false
	return true

## 获取行动来源的显示标签（玩家 / 敌人），用于统一日志格式。
## @param action_source 行动来源节点（PlayerManager 或怪物节点）。
## @return String 返回“玩家”或“敌人”。
func _get_action_actor_label(action_source: Variant) -> String:
	if action_source == player_manager:
		return "玩家"
	return "敌人"

## 获取行动所使用的卡牌显示名，便于在日志中统一输出。
## @param card_data 卡牌或技能资源。
## @return String 返回可显示的卡名，若不可用则返回空字符串。
func _get_action_card_display_name(card_data: Resource) -> String:
	if not card_data:
		return ""

	if card_data.get("DisplayName") != null and not str(card_data.DisplayName).is_empty():
		return str(card_data.DisplayName)

	if card_data.get("CardName") != null and not str(card_data.CardName).is_empty():
		return str(card_data.CardName)

	if card_data.get("CardId") != null and not str(card_data.CardId).is_empty():
		return str(card_data.CardId)

	# 兜底：怪物技能往往没有 CardName，需要通过技能卡资源反查中文名
	var res_path = str(card_data.resource_path)
	if not res_path.is_empty():
		var mapped_name = _get_combat_skill_display_name_from_map(res_path)
		if not mapped_name.is_empty():
			return mapped_name

	if card_data.resource_name != null and not str(card_data.resource_name).is_empty():
		return str(card_data.resource_name)

	if not res_path.is_empty():
		return res_path.get_file().get_basename()

	return ""

## 根据 CombatSkillData 的资源路径反查显示名。
## @param combat_skill_path CombatSkillData 的资源路径。
## @return String 返回中文显示名，找不到则返回空字符串。
func _get_combat_skill_display_name_from_map(combat_skill_path: String) -> String:
	if combat_skill_path.is_empty():
		return ""

	if not _combat_skill_display_name_map_ready:
		_build_combat_skill_display_name_map()

	if _combat_skill_display_name_map.has(combat_skill_path):
		return str(_combat_skill_display_name_map[combat_skill_path])

	return ""

## 构建 CombatSkillData -> 技能卡显示名 的映射缓存。
## @return void 无返回值。
func _build_combat_skill_display_name_map() -> void:
	if _combat_skill_display_name_map_ready:
		return

	_combat_skill_display_name_map_ready = true
	_combat_skill_display_name_map.clear()

	var dir = DirAccess.open(SKILL_CARD_DIR_PATH)
	if dir == null:
		push_warning("无法打开技能卡目录：" + SKILL_CARD_DIR_PATH)
		return

	dir.list_dir_begin()
	var file_name = dir.get_next()
	while file_name != "":
		if not dir.current_is_dir():
			if file_name.ends_with(".tres") or file_name.ends_with(".res"):
				var res_path = SKILL_CARD_DIR_PATH + "/" + file_name
				var skill_card = load(res_path)
				if skill_card and skill_card.get("Skill") != null:
					var combat_skill = skill_card.Skill
					if combat_skill and combat_skill.resource_path != null:
						var combat_skill_path = str(combat_skill.resource_path)
						var display_name = _get_action_card_display_name(skill_card)
						if not combat_skill_path.is_empty() and not display_name.is_empty():
							_combat_skill_display_name_map[combat_skill_path] = display_name
		file_name = dir.get_next()

	dir.list_dir_end()

func _ready():
	# 战斗布局以屏幕左上角为原点；独立相机接管探索相机，避免跨房坐标挤走战斗内容。
	# 相机的 top_level 保持固定，战斗根节点震屏时不会把相机一起移动而抵消震动。
	$BattleCamera.make_current()
	#初始化摸牌堆
	deck_manager.initialize_deck(starting_deck_data)

	# 先连接信号，确保初次生成怪物时不会漏掉回调
	monster_manager.monsters_spawned.connect(_on_monsters_spawned)
	monster_manager.monster_defeated.connect(_on_monster_defeated)
	# 详情面板只接管输入与展示，不参与行动队列或战斗状态机。
	monster_detail_panel.PanelOpened.connect(_on_monster_detail_panel_opened)
	monster_detail_panel.PanelClosed.connect(_on_monster_detail_panel_closed)
	#初始化怪物
	monster_manager.initialize_monsters(starting_monster_data)

#未测试
	_connect_combatant_attribute_signals(player_manager)
	for monster in monster_manager.active_monsters:
		_connect_combatant_attribute_signals(monster)
		_connect_monster_detail_request(monster)

	change_state(BattleState.COMBAT_START)

#未测试
func _connect_combatant_attribute_signals(combatant: Variant):
	var real_entity = combatant.get_combat_entity() if combatant.has_method("get_combat_entity") else combatant
	if not real_entity or not real_entity.has_method("get_node_or_null"):
		return

	var attr_comp = real_entity.get_node_or_null("Components/AttributeComponent")
	if attr_comp and attr_comp.has_signal("AttributeChanged"):
		if not attr_comp.is_connected("AttributeChanged", _on_combatant_attribute_changed):
			attr_comp.connect("AttributeChanged", _on_combatant_attribute_changed.bind(combatant))

func _on_combatant_attribute_changed(event: RefCounted, combatant: Variant):
	# TypeId 4 是 Speed
	if event.get("TypeId") == 4:
		var old_speed = event.get("OldValue")
		var new_speed = event.get("NewValue")

		print("[BattleManager] 检测到速度变化! 实体: ", combatant.name, " old: ", old_speed, " new: ", new_speed)

		# 当速度发生改变时，按比例调整当前的行动值
		if old_speed != null and new_speed != null and old_speed > 0 and new_speed > 0:
			var ratio = float(old_speed) / float(new_speed)
			var current_av = null
			if combatant.has_method("get_meta") and combatant.has_meta("action_value"):
				current_av = combatant.get_meta("action_value")
			elif "action_value" in combatant:
				current_av = combatant.action_value

			if current_av != null:
				var new_av = current_av * ratio
				print("[BattleManager] 重算行动值! current_av: ", current_av, " ratio: ", ratio, " new_av: ", new_av)
				if combatant.has_method("set_meta") and combatant.has_meta("action_value"):
					combatant.set_meta("action_value", new_av)
				elif "action_value" in combatant:
					combatant.action_value = new_av
				else:
					if combatant.has_method("set_meta"):
						combatant.set_meta("action_value", new_av)

			# 更新行动轴UI，平滑重排
			if action_timeline:
				action_timeline.update_timeline(get_all_combatants(), active_entity, action_total)

## 处理中途生成的怪物（为新怪物分配初始行动值）

## 处理怪物死亡，立即刷新时间轴
func _on_monster_defeated(monster):
	_battle_intents.Forget(monster)
	if action_timeline:
		action_timeline.update_timeline(get_all_combatants(), active_entity, action_total)

func _on_monsters_spawned():
	for monster in monster_manager.active_monsters:
		if not monster.has_meta("action_value"):
			var speed = 100.0
			var real_entity = monster.get_combat_entity() if monster.has_method("get_combat_entity") else monster
			if real_entity and real_entity.has_method("get_node_or_null"):
				var attr_comp = real_entity.get_node_or_null("Components/AttributeComponent")
				if attr_comp and attr_comp.has_method("GetEffectiveValue"):
					var val = attr_comp.call("GetEffectiveValue", 4)
					if val != null and float(val) > 1.0:
						speed = float(val)
			monster.set_meta("action_value", action_total / speed)

		#未测试
		_connect_combatant_attribute_signals(monster)
		_connect_monster_detail_request(monster)

	_refresh_battle_intents()
	if action_timeline:
		action_timeline.update_timeline(get_all_combatants(), active_entity, action_total)

## 为怪物连接右键查看详情请求；重复生成回调不会产生重复连接。
##
## @param monster 场上怪物实例。
## @return 无返回值。
func _connect_monster_detail_request(monster: Node) -> void:
	if monster == null or not monster.has_signal("MonsterDetailRequested"):
		return

	var callback: Callable = Callable(self, "_on_monster_detail_requested")
	if not monster.is_connected("MonsterDetailRequested", callback):
		monster.connect("MonsterDetailRequested", callback)


## 怪物右键请求到来时把目标交给详情面板；面板内部负责切换与去重。
##
## @param monster 被请求查看的怪物实例。
## @return 无返回值。
func _on_monster_detail_requested(monster: Node) -> void:
	monster_detail_panel.ShowMonster(monster)


## 详情面板打开时暂停卡牌世界输入并清理残留表现；战斗本身继续推进。
##
## @return 无返回值。
func _on_monster_detail_panel_opened() -> void:
	# 面板是全屏遮罩：停掉 CardManager 的 _input 才能彻底阻断“点遮罩抓到下面手牌”的穿透路径。
	card_manager.set_process_input(false)
	card_manager.clear_click_selection()
	if card_manager.has_method("_cancel_active_drag"):
		card_manager.call("_cancel_active_drag")
	_hide_shared_tooltip()


## 详情面板关闭后恢复卡牌世界输入。
##
## @return 无返回值。
func _on_monster_detail_panel_closed() -> void:
	card_manager.set_process_input(true)


## 隐藏共享悬停提示，避免旧气泡压在详情遮罩之上。
##
## @return 无返回值。
func _hide_shared_tooltip() -> void:
	var tooltip_panels: Array[Node] = get_tree().get_nodes_in_group("tooltip_panel")
	for panel: Node in tooltip_panels:
		if panel.has_method("hide_tooltip"):
			panel.call("hide_tooltip")

## 统一的状态切换入口，负责状态流转的分发
func change_state(new_state: BattleState):
	current_state = new_state
	_refresh_battle_intents()
	match current_state:
		BattleState.COMBAT_START:
			_handle_combat_start()
		BattleState.CALCULATE_TURN:
			_handle_calculate_turn()
		BattleState.PLAYER_TURN:
			_handle_player_turn()
		BattleState.ENEMY_TURN:
			_handle_enemy_turn()
		BattleState.EXECUTE_ACTIONS:
			_handle_execute_actions()
		BattleState.TURN_END:
			_handle_turn_end()
		BattleState.COMBAT_END:
			_handle_combat_end()

## 玩家出牌动画仍属于该玩家回合；仅真正结束回合或战斗后隐藏预告。
## 返回值：无。
func _refresh_battle_intents() -> void:
	if monster_manager == null:
		return
	# EXECUTE_ACTIONS 同时供敌我使用，必须连同行动者判断，避免敌人行动时泄露后续计划。
	var show_intents: bool = current_state == BattleState.PLAYER_TURN or (
		current_state == BattleState.EXECUTE_ACTIONS and active_entity == player_manager
	)
	_battle_intents.Refresh(monster_manager.active_monsters, show_intents)

## 处理战斗初始化：为所有场上实体分配初始的 action_value（行动值）。
## action_value = action_total / 速度，值越小说明越快到达行动点。
func _handle_combat_start():
	print("--- 战斗开始 ---")
	player_manager.reset_action_value(action_total)
	for monster in monster_manager.active_monsters:
		var speed = 100.0
		var real_entity = monster.get_combat_entity() if monster.has_method("get_combat_entity") else monster
		if real_entity and real_entity.has_method("get_node_or_null"):
			var attr_comp = real_entity.get_node_or_null("Components/AttributeComponent")
			if attr_comp and attr_comp.has_method("GetEffectiveValue"):
				var val = attr_comp.call("GetEffectiveValue", 4)
				if val != null and float(val) > 1.0:
					speed = float(val)

		monster.set_meta("action_value", action_total / speed)

	# 初始化完成后，进入计算回合阶段
	if action_timeline:
		action_timeline.update_timeline(get_all_combatants(), active_entity, action_total)
	change_state(BattleState.CALCULATE_TURN)

## 计算行动顺位（ATB系统）：找出当前场上 action_value 最小的实体。
## 将所有实体的 action_value 减去这个最小值，让最快的实体数值归零并获得行动权。
func _handle_calculate_turn():
	var min_av_entity = player_manager
	var min_av = player_manager.action_value

	# 遍历所有怪物，寻找最小行动值
	for monster in monster_manager.active_monsters:
		var av = monster.get_meta("action_value", 100.0)
		if av < min_av:
			min_av = av
			min_av_entity = monster

	# 全体扣除此最小行动值，模拟时间流逝
	player_manager.action_value -= min_av
	for monster in monster_manager.active_monsters:
		var current_av = monster.get_meta("action_value", 100.0)
		monster.set_meta("action_value", current_av - min_av)

	# ATB 的这次等待同样是局外时间：按导出倍率折算后推进 TimeSystem。
	_advance_world_time_for_battle_action(min_av)

	# 记录当前获得回合的实体并进入对应回合
	active_entity = min_av_entity
	if action_timeline:
		action_timeline.update_timeline(get_all_combatants(), active_entity, action_total)

	_notify_turn_started()

	# 孢毒和灼烧会在行动者回合开始时结算。最后一个敌人可能已经离场，
	# 此时不能继续消费预告或递归进入没有敌人的新回合。
	if player_manager.hp <= 0 or (monster_manager.active_monsters.is_empty() and monster_manager.upcoming_monsters.is_empty()):
		change_state(BattleState.COMBAT_END)
		return
	if active_entity != player_manager and not monster_manager.active_monsters.has(active_entity):
		change_state(BattleState.CALCULATE_TURN)
		return
	if active_entity == player_manager:
		change_state(BattleState.PLAYER_TURN)
	else:
		change_state(BattleState.ENEMY_TURN)


## 把本次 ATB 结算消耗的战斗行动值折算成局外时间并交给 TimeSystem。
##
## 为什么放在 `_handle_calculate_turn`：只有这里同时知道全体实体本次被扣除的最小
## 行动值 `min_av`，它代表两个回合之间实际流逝的战斗时间；卡牌结算内部不改变 ATB，
## 因此不应在每张卡牌上重复扣时间。
##
## 参数 battle_action_value：本次 ATB 结算扣除的行动值。
## 返回值：无；缺少 TimeSystem 时只告警一次并跳过本次推进。
func _advance_world_time_for_battle_action(battle_action_value: float) -> void:
	if battle_action_value <= 0.0 or battle_action_value_to_time_multiplier <= 0.0:
		return

	var time_system: Node = _resolve_time_system()
	if time_system == null or not time_system.has_method("PassTime"):
		if not _time_system_warning_emitted:
			push_warning("BattleManager 未找到可用的 TimeSystem.PassTime，战斗行动值不会推进局外时间。")
			_time_system_warning_emitted = true
		return

	var points: int = int(_battle_time_bridge.call(
		"Accumulate",
		battle_action_value,
		battle_action_value_to_time_multiplier
	))
	if points > 0:
		time_system.call("PassTime", points)


## 解析局外时间节点，优先使用显式注入的测试/特殊场景节点。
##
## 返回值：可用的时间节点；不在场景树且没有注入时返回 null。
func _resolve_time_system() -> Node:
	if TimeSystemNode != null and is_instance_valid(TimeSystemNode):
		return TimeSystemNode

	TimeSystemNode = null
	# 独立实例（例如契约测试直接 new 出来）没有场景树，绝对路径解析会失败。
	if not is_inside_tree():
		return null
	TimeSystemNode = get_node_or_null(TIME_SYSTEM_PATH)
	return TimeSystemNode

#专门用于分发回合开始/结束信号的函数
func _notify_turn_status(method_name: String):
	if not _is_active_entity_valid():
		return

	var current_actor = active_entity.get_combat_entity() if active_entity.has_method("get_combat_entity") else active_entity
	var combatants = get_all_combatants()
	for c in combatants:
		var entity = c.get_combat_entity() if c.has_method("get_combat_entity") else c
		if entity:
			var status_comp = entity.get("Status")
			if not status_comp:
				status_comp = entity.get_node_or_null("Components/StatusComponent")
			if not status_comp:
				status_comp = entity.get_node_or_null("StatusComponent")

			if status_comp and status_comp.has_method(method_name):
				status_comp.call(method_name, current_actor)

func _notify_turn_started():
	_notify_turn_status("OnTurnStarted")

func _notify_turn_ended():
	_notify_turn_status("OnTurnEnded")

## 玩家回合逻辑：重置玩家行动值、恢复能量、抽牌并解锁控制让玩家出牌。
func _handle_player_turn():
	print("--- 玩家回合开始 ---")
	if not _is_active_entity_valid():
		change_state(BattleState.CALCULATE_TURN)
		return
	player_manager.reset_action_value(action_total)
	player_manager.recover_energy(player_manager.max_energy)
	# need_draw_interval=false 时不会 yield，避免 await 非协程返回值
	deck_manager.draw_cards(turn_draw_count, false)
	control_lock.unlock()

## 敌方回合逻辑：锁定玩家控制，生成敌方的行动放入队列，随后进入执行状态。
func _handle_enemy_turn():
	print("--- 敌人回合开始 ---")
	control_lock.lock()

	if not _is_active_entity_valid():
		change_state(BattleState.CALCULATE_TURN)
		return

	_tween_monster_visual_scale(active_entity, monster_turn_scale)

	# 怪物回合只读取 CombatSkillData；玩家 SkillCardData 在玩家出牌路径处理。
	# 消费玩家已经看见的那份计划，不能在敌人回合重新随机而改变预告。
	var combat_skill: Resource = _battle_intents.Consume(active_entity)

	if combat_skill:
		var action = Action.new(active_entity, [], combat_skill, "skill", "SKILL")
		enqueue_action(action)
	else:
		# 兜底：没有技能时执行基础攻击
		var action = Action.new(active_entity, [player_manager], null, "attack", "ATTACK")
		enqueue_action(action)

	# 重置怪物的行动值
	var speed = 100.0
	var real_entity = active_entity.get_combat_entity() if active_entity.has_method("get_combat_entity") else active_entity
	if real_entity and real_entity.has_method("get_node_or_null"):
		var attr_comp = real_entity.get_node_or_null("Components/AttributeComponent")
		if attr_comp and attr_comp.has_method("GetEffectiveValue"):
			var val = attr_comp.call("GetEffectiveValue", 4)
			if val != null and float(val) > 1.0:
				speed = float(val)
	active_entity.set_meta("action_value", action_total / speed)

	if action_timeline:
		action_timeline.update_timeline(get_all_combatants(), active_entity, action_total)
	change_state(BattleState.EXECUTE_ACTIONS)

## 将一个产生的行动压入队列。
## 玩家出牌时会立刻切入 EXECUTE_ACTIONS 去结算那张牌。
func enqueue_action(action: Action):
	action_queue.append(action)
	if current_state == BattleState.PLAYER_TURN:
		change_state(BattleState.EXECUTE_ACTIONS)

## 递归执行行动队列中的每个行动，直到队列为空
func _handle_execute_actions():
	control_lock.lock()

	# 队列为空时判断去向
	if action_queue.is_empty():
		if not _is_active_entity_valid():
			change_state(BattleState.CALCULATE_TURN)
			return
		if active_entity == player_manager:
			# 玩家出牌动画演示完毕，返还控制权让玩家继续出牌
			current_state = BattleState.PLAYER_TURN
			_refresh_battle_intents()
			control_lock.unlock()
		else:
			# 敌方动作播完，直接进入回合结束判定
			change_state(BattleState.TURN_END)
		return

	# 取出首个行动进行执行，并等待执行完成（await 阻塞）
	var action = action_queue.pop_front()
	await _execute_single_action(action)

	# 每次行动后检测是否导致一方死亡而结束战斗
	if player_manager.hp <= 0 or (monster_manager.active_monsters.is_empty() and monster_manager.upcoming_monsters.is_empty()):
		change_state(BattleState.COMBAT_END)
		return

	# 递归调用自身，继续执行队列中的下一个行动
	_handle_execute_actions()

## 真正结算和表现单一行动的逻辑
## @param action 行动数据，包含来源/目标/卡牌等信息。
## @return void 无返回值。
func _execute_single_action(action: Action):
	print(action.source, " 执行行动 ", action.action_type, " 目标 ", action.targets)
	# 本行动的显式首个目标；卡牌结算仍可按目标类型扩展为随机、范围或扩散目标。
	var target: Node = action.targets[0] if action.targets.size() > 0 else null
	# 标记当前玩家卡牌是否必须随机敌人；随机结果要在表现开始前确定，才能与后续效果共用同一目标。
	var card_targets_random_enemy: bool = action.action_type == "CARD" \
		and action.card_data \
		and action.card_data.get("Skill") != null \
		and action.card_data.Skill.get("TargetingType") != null \
		and int(action.card_data.Skill.TargetingType) == SKILL_TARGETING_TYPE.Value.RandomEnemy
	if card_targets_random_enemy:
		# 随机卡牌忽略输入阶段点中的敌人，始终从当前敌对单位中选择一次，保持卡牌固有的随机语义。
		target = _pick_random_from(_get_enemies_for_source(action.source))
	# 展示层只接受二维场景节点；类型转换让卡牌飞行与受击反馈不依赖未验证的通用目标引用。
	var monster_target: Node2D = target as Node2D
	# 只有玩家卡牌明确命中仍在场的怪物时，才播放飞向敌人与敌人受击表现。
	# 自身、范围和无效目标继续跳过表现；提前解析的随机敌人则复用同一条单体表现路径。
	var has_enemy_card_presentation: bool = action.action_type == "CARD" \
		and action.presentation_card != null \
		and is_instance_valid(action.presentation_card) \
		and monster_target != null \
		and is_instance_valid(monster_target) \
		and not monster_target.is_queued_for_deletion() \
		and _is_monster_actor(monster_target)
	if has_enemy_card_presentation:
		await deck_manager.play_card_to_enemy(action.presentation_card, monster_target)
		# 命中表现必须等待真实伤害结果；飞卡只表达施放，不再在结算前假定目标一定受击。

	# 使用可读性更高的显示名输出，便于战斗日志定位敌人使用的技能卡
	if action.action_type == "SKILL":
		var action_card_name := _get_action_card_display_name(action.card_data)
		if not action_card_name.is_empty():
			var actor_label = _get_action_actor_label(action.source)
			print(actor_label + "打出了卡牌：" + action_card_name)

	if (action.action_type == "SKILL" or action.action_type == "ATTACK") and _is_monster_actor(action.source) and combat_feedback_director:
		# 怪物在权威伤害结算前开始下冲；Tween 不 await，避免表现动画阻塞伤害与回合队列。
		combat_feedback_director.play_monster_attack_feedback(_unwrap_combat_entity(action.source))

	if action.action_type == "CARD" or action.action_type == "SKILL":
		# 玩家卡牌和怪物技能共享目标解析；结算时分别调用 SkillCardData 或 CombatSkillData。
		var combat_skill = null
		if action.action_type == "CARD" and action.card_data and action.card_data.get("Skill") != null:
			combat_skill = action.card_data.Skill
		elif action.action_type == "SKILL":
			combat_skill = action.card_data

		if combat_skill:
			var ContextClass = load(CONTEXT_SCRIPT_PATH)
			var context = null

			# 使用编辑器生成的原生枚举，避免战斗结算期间读取和解析 C# 源文件。
			var target_self = SKILL_TARGETING_TYPE.Value.Self
			var target_single_enemy = SKILL_TARGETING_TYPE.Value.SingleEnemy
			var target_all_enemies = SKILL_TARGETING_TYPE.Value.AllEnemies
			var target_any_single = SKILL_TARGETING_TYPE.Value.AnySingleUnit
			var target_all_units = SKILL_TARGETING_TYPE.Value.AllUnits
			var target_random_enemy = SKILL_TARGETING_TYPE.Value.RandomEnemy
			var target_spread_from_enemy = SKILL_TARGETING_TYPE.Value.SpreadFromEnemy

			var targeting_type: int = target_self
			if combat_skill.get("TargetingType") != null:
				targeting_type = int(combat_skill.TargetingType)

			# ---------------------------------------------------------
			# 【重要：C# 实体解包】
			# 由于目前的 action.source (行动发起者) 和 target (技能目标)
			# 可能是 GDScript 的包装器节点（如 PlayerManager ），而 C# 侧的
			# 技能特效组件（如 DamageEffect）在应用效果时，需要去获取
			# 目标身上的特定 C# 组件（如 DamageReceiverComponent 等）。
			# 所以在将 target 传入 SkillExecutionContext 之前，必须
			# 调用包装器提供的 get_combat_entity() 提取出真正的 C# 实体节点。
			# ---------------------------------------------------------
			var real_source = _unwrap_combat_entity(action.source)
			var real_target = _unwrap_combat_entity(target)
			var real_enemy_candidates: Array[Node] = _collect_real_enemy_candidates_for_source(action.source)

			# 基于解析到的类型，动态收集场上目标并分配至对应上下文工厂
			match targeting_type:
				target_self:
					# 目标为自身：直接传入卡牌施放者
					context = ContextClass.Self(real_source, real_enemy_candidates)

				target_single_enemy:
					# 单体敌人：若未显式指定目标，则自动从敌方中随机选择
					if not real_target:
						real_target = _pick_random_from(real_enemy_candidates)
					if real_target:
						context = ContextClass.FromSingleTarget(real_source, real_target, real_enemy_candidates)
					else:
						push_warning("单体技能未找到目标，退化为以自身为目标")
						context = ContextClass.Self(real_source, real_enemy_candidates)

				target_any_single:
					# 任意单体：若未显式指定目标，则从场上所有单位中随机选择
					if not real_target:
						var any_unit = _pick_random_from(get_all_combatants())
						real_target = _unwrap_combat_entity(any_unit)
					if real_target:
						context = ContextClass.FromSingleTarget(real_source, real_target, real_enemy_candidates)
					else:
						push_warning("任意单体技能未找到目标，退化为以自身为目标")
						context = ContextClass.Self(real_source, real_enemy_candidates)

				target_all_enemies:
					# 全体敌人：根据施放者阵营动态选择敌对单位
					var enemies: Array[Node] = []
					enemies.assign(real_enemy_candidates)
					if enemies.is_empty():
						context = ContextClass.Self(real_source, real_enemy_candidates)
					else:
						context = ContextClass.FromPrimaryTargets(real_source, enemies, real_enemy_candidates)

				target_all_units:
					# 全体单位：复用写好的 get_all_combatants() 获取包含玩家在内的所有人
					var all_units: Array[Node] = []
					for unit in get_all_combatants():
						var real_unit = _unwrap_combat_entity(unit)
						if real_unit:
							all_units.append(real_unit)
					if all_units.is_empty():
						context = ContextClass.Self(real_source, real_enemy_candidates)
					else:
						context = ContextClass.FromPrimaryTargets(real_source, all_units, real_enemy_candidates)

				target_random_enemy:
					# 玩家卡牌已在表现前锁定随机目标；其他行动或回退路径才在这里按原规则随机。
					var random_enemy = real_target if real_target else _pick_random_from(real_enemy_candidates)
					if random_enemy:
						context = ContextClass.FromSingleTarget(real_source, random_enemy, real_enemy_candidates)
					else:
						context = ContextClass.Self(real_source, real_enemy_candidates)

				target_spread_from_enemy:
					# 扩散类型：获取主目标，并根据其在怪物列表中的位置，提取相邻（左右）的敌人作为次要目标
					var spread_primary = target
					if not spread_primary:
						spread_primary = _pick_random_from(_get_enemies_for_source(action.source))
					var real_primary = _unwrap_combat_entity(spread_primary)
					var secondary_targets: Array[Node] = []
					if spread_primary and monster_manager and monster_manager.active_monsters:
						var monsters = monster_manager.active_monsters
						var target_index = monsters.find(spread_primary)

						# 如果主目标存在于当前怪物列表中（find 返回 -1 表示未找到）
						if target_index != -1:
							# 提取左侧相邻敌人，并确保其不越过左边界 (index 0)
							if target_index > 0:
								var left_enemy = monsters[target_index - 1]
								var real_left = _unwrap_combat_entity(left_enemy)
								if real_left:
									secondary_targets.append(real_left)
							# 提取右侧相邻敌人，并确保其不越过右边界 (最大 size - 1)
							if target_index < monsters.size() - 1:
								var right_enemy = monsters[target_index + 1]
								var real_right = _unwrap_combat_entity(right_enemy)
								if real_right:
									secondary_targets.append(real_right)

					# 封装为上下文对象，将找出的左右侧相邻敌人作为 secondary_targets 传入
					if real_primary:
						context = ContextClass.FromSpread(real_source, real_primary, secondary_targets, real_enemy_candidates)
					else:
						context = ContextClass.Self(real_source, real_enemy_candidates)

				_:
					# 兜底情况的容错处理
					if real_target:
						context = ContextClass.FromSingleTarget(real_source, real_target, real_enemy_candidates)
					else:
						context = ContextClass.Self(real_source, real_enemy_candidates)

			if context != null and action.action_type == "CARD" and action.card_data and action.card_data.has_method("ApplyEffect"):
				# 只在这次动作中借用牌库。当前卡尚未入弃牌堆，不会被自己的抽牌效果重新抽回。
				context.DrawCards = Callable(deck_manager, "draw_from_skill")
				action.card_data.ApplyEffect(context)
			elif context != null and action.action_type == "SKILL" and combat_skill.has_method("Execute"):
				combat_skill.Execute(context)

	elif action.action_type == "ATTACK":
		# 临时普通攻击也通过标准伤害载荷进入 C# 结算，确保玩家受击能获得与技能相同的结果事件。
		var attack_target: Node = action.targets[0] if action.targets.size() > 0 else null
		var real_attack_source: Node = _unwrap_combat_entity(action.source)
		var real_attack_target: Node = _unwrap_combat_entity(attack_target)
		var attack_receiver: Node = real_attack_target.get_node_or_null("Components/DamageReceiverComponent") if real_attack_target else null
		if attack_receiver and attack_receiver.has_method("ReceiveDamage"):
			var DamagePayloadClass = load(DAMAGE_PAYLOAD_SCRIPT_PATH)
			var payload = DamagePayloadClass.new()
			payload.Source = real_attack_source
			payload.Target = real_attack_target
			payload.Damage = 10
			payload.Type = 0
			payload.Element = 0
			attack_receiver.ReceiveDamage(payload)
		else:
			push_warning("普通攻击目标缺少 DamageReceiverComponent，已跳过反馈与结算。")

	# 玩家卡牌无论是否存在显式敌人目标，都只在本行动的唯一收尾处进入弃牌堆并渐隐销毁。
	if action.action_type == "CARD" and action.presentation_card != null:
		await deck_manager.complete_played_card(action.presentation_card)

	# 模拟动画或效果执行时间。将来可替换为 await 动画节点(AnimationPlayer)发出的 finished 信号
	await get_tree().create_timer(0.5).timeout

## 处理回合结束阶段的清理：如丢弃手牌、结算Buff/Debuff等
func _handle_turn_end():
	print("--- 回合结束 ---")
	_notify_turn_ended()

	# 防止回合结束时引用已销毁的行动者节点
	var has_valid_actor := _is_active_entity_valid()

	if has_valid_actor and active_entity == player_manager:
		deck_manager.discard_hand() # 玩家回合结束必定弃置所有手牌
	elif has_valid_actor:
		_tween_monster_visual_scale(active_entity, monster_normal_scale)

	# 再次做一次安全检测，确认是否应该转入战斗结束
	if player_manager.hp <= 0 or (monster_manager.active_monsters.is_empty() and monster_manager.upcoming_monsters.is_empty()):
		change_state(BattleState.COMBAT_END)
	else:
		# 未结束则转入重新计算回合权
		if action_timeline:
			action_timeline.update_timeline(get_all_combatants(), active_entity, action_total)
		change_state(BattleState.CALCULATE_TURN)

## 战斗结束结算（可扩展弹出结算界面或回到大地图）
func _handle_combat_end():
	print("--- 战斗结束 ---")
	# 同一名玩家会回到地图，未消耗的护盾和蓄力不能带进下一场。
	_clear_encounter_statuses()
	_battle_intents.Clear(monster_manager.active_monsters)
	# 战斗结束时先关闭详情面板，避免遮罩残留或继续引用已经退出战斗的怪物。
	monster_detail_panel.ClosePanel()
	control_lock.lock()

	var is_victory = monster_manager.active_monsters.is_empty() and monster_manager.upcoming_monsters.is_empty()
	battle_ended.emit(is_victory)


func _clear_encounter_statuses() -> void:
	# 只清理由五境技能创建的临时状态，保留其它系统施加的跨战效果。
	var source: Node = player_manager.get_combat_entity()
	if not is_instance_valid(source):
		return
	# 快照允许移除时同步触发属性重算，不会改变遍历中的集合。
	var statuses: Node = source.get_node_or_null("Components/StatusComponent")
	if statuses == null:
		return
	for status: RefCounted in statuses.call("GetActiveStatusesSnapshot"):
		# 以配置编号标识本场状态，不依赖图标或中文显示名。
		var status_id: StringName = status.get("Id")
		if String(status_id).begins_with("wx_"):
			statuses.call("RemoveStatus", status_id)

## 玩家点击"结束回合"按钮触发
func _on_turn_end_pressed() -> void:
	# 仅在明确处于 PLAYER_TURN 状态且未被锁定时允许直接结束回合
	if control_lock.is_lock or current_state != BattleState.PLAYER_TURN:
		return
	change_state(BattleState.TURN_END)

## 临时调试用的摸牌按钮
func _on_draw_card_pressed() -> void:
	# 同样必须是玩家回合阶段才允许使用
	if control_lock.is_lock or current_state != BattleState.PLAYER_TURN:
		return
	await deck_manager.draw_cards(3)
