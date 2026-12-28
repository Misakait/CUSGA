extends PanelContainer
class_name TooltipPanel

# ==========================================
# 悬停提示框组件 (Tooltip Panel)
# ==========================================
# 负责在鼠标悬停在特定物体上时显示详细文本。
# 加入了延迟显示逻辑，并强制设置了鼠标穿透以防止闪烁。
# 修复了 RichTextLabel 首次加载长文本时布局被拉伸的 Bug（使用 request_id 追踪与帧延迟）。
# ==========================================

## 按同一套格式展示卡牌和战斗招式，普通物品保留原文。
const SKILL_DESCRIPTION = preload("res://scripts/ui_scripts/skill_description.gd")
## 视口边距按逻辑像素计算，避免贴边时外框与游戏窗口重叠。
const EDGE_INSET := Vector2(5, 5)

@export_category("UI节点绑定")
## 提示框标题节点（如卡牌名称或怪物名称）
@export var title_label: Label
## 提示框描述节点（如卡牌效果描述或怪物属性）
@export var description_label: RichTextLabel

@export_category("位置与动画参数")
## 提示框相对于鼠标的偏移量
@export var mouse_offset: Vector2 = Vector2(15, 15)
## 显示/隐藏的渐变动画过渡时间（秒）
@export var fade_duration: float = 0.15
## 鼠标悬停多长时间后才显示提示框（秒）
@export var hover_delay: float = 0.8

# ==========================================
# 内部状态变量
# ==========================================
var _is_visible: bool = false
var _screen_size: Vector2

var _pending_show: bool = false
var _hover_time: float = 0.0
var _target_title: String = ""
var _target_desc: String = ""
var _has_fixed_anchor: bool = false
var _fixed_anchor: Vector2 = Vector2.ZERO

var _current_tween: Tween
var _request_id: int = 0

## 目标只在标准技能说明中出现，切换物品时自动收起，给长标题让出宽度。
@onready var _target_label: Label = $MarginContainer/VBoxContainer/Header/TargetLabel
## 下方状态说明按内容自适应高度，无附注时不占用间距。
@onready var _notes_label: RichTextLabel = $MarginContainer/VBoxContainer/NotesLabel

func _ready() -> void:
	# 【修订说明】本节点的 process_mode 在 TooltipPanel.tscn 里设为 ALWAYS。
	# 原因是延迟显示（_pending_show 累计 _hover_time）与跟随鼠标都跑在 _process 里，
	# 渐现又依赖 Tween，而暂停会把它们一并冻住——表现为"游戏暂停时悬停什么都不显示"。
	# 开局抽卡界面正是暂停态，悬停必须能看到卡名与描述，因此这里必须无视暂停。
	# 提示框是纯反馈层，不受游戏暂停影响本就是它的正确语义。

	# 强制设置鼠标穿透，防止提示框挡住鼠标导致目标触发 mouse_exited 引起闪烁
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 初始化时隐藏，并设置透明度为0
	modulate.a = 0.0
	hide()

	# 确保提示框置于最顶层，不受父级变换影响
	top_level = true
	z_index = 100

	# 获取屏幕尺寸用于边界检测
	_screen_size = get_viewport_rect().size
	get_viewport().size_changed.connect(_on_viewport_size_changed)

func _process(delta: float) -> void:
	# 处理延迟显示逻辑
	if _pending_show:
		_hover_time += delta
		if _hover_time >= hover_delay:
			_pending_show = false
			_actually_show_tooltip()

	# 仅在显示状态下实时跟随鼠标
	if _is_visible:
		_update_position()

## 请求显示提示框，并在悬停延迟后跟随鼠标显示。
## 参数 title_text：标题内容。
## 参数 desc_text：描述内容。
## 返回值：无。
func show_tooltip(title_text: String, desc_text: String) -> void:
	clear_fixed_anchor()
	# 每次请求都自增 ID，确保异步延迟期间能认出是否还是这次请求
	_request_id += 1

	# 记录目标文本，开始计时
	_target_title = title_text
	_target_desc = desc_text
	_hover_time = 0.0
	_pending_show = true

	# 如果当前已经显示了，且内容不同，则直接刷新内容而不等待，保持连续浏览的顺畅感
	if _is_visible:
		_pending_show = false
		_actually_show_tooltip()

## 立即显示提示框并恢复默认鼠标跟随定位。
## 参数 title_text：标题内容。
## 参数 desc_text：描述内容。
## 返回值：无。
func show_tooltip_now(title_text: String, desc_text: String) -> void:
	clear_fixed_anchor()
	# 每次请求都自增 ID，确保异步延迟期间能认出是否还是这次请求
	_request_id += 1

	_target_title = title_text
	_target_desc = desc_text
	_pending_show = false
	_actually_show_tooltip()

## 将提示框固定在指定视口坐标的锚点旁；后续普通悬停显示会自动恢复跟随鼠标。
## 参数 anchor：锚点右上角的视口坐标。
## 返回值：无。
func set_fixed_anchor(anchor: Vector2) -> void:
	_has_fixed_anchor = true
	_fixed_anchor = anchor
	if _is_visible:
		_update_position()

## 清除固定锚点并恢复默认的鼠标跟随定位。
## 返回值：无。
func clear_fixed_anchor() -> void:
	_has_fixed_anchor = false

## 内部逻辑：时间到达后真正执行显示
func _actually_show_tooltip() -> void:
	# 请求号快照仅对本次排版有效，切换目标时旧请求不能重新显示。
	var current_request: int = _request_id
	# 旧淡出的回调会隐藏正在等待排版的新面板，需要在等待之前取消。
	# 如果有正在播放的动画，先终止它
	if _current_tween and _current_tween.is_valid():
		_current_tween.kill()

	if title_label:
		title_label.text = _target_title
	if description_label:
		# 逐行左对齐，避免两端对齐把较短的末行拉成分散的单字。
		SKILL_DESCRIPTION.present(_target_desc, description_label, _target_label, _notes_label, true)

	# 必须先调用 show() 并且保持透明，让 Godot 的 UI 排版引擎开始工作
	modulate.a = 0.0
	show()

	# 为了解决 RichTextLabel 首次填入长文本时高度计算不准确导致布局异常拉伸的 Bug
	# 我们必须让引擎先在后台走两帧的排版计算 (layout process)
	await get_tree().process_frame
	if not is_inside_tree() or _request_id != current_request:
		return
	await get_tree().process_frame

	# 在等待的这几帧中，如果玩家移开了鼠标，或者悬停到了另一张牌上，request_id 就会改变
	if not is_inside_tree() or _request_id != current_request:
		return

	_is_visible = true

	# 强制更新一次布局，以便即时获取正确的尺寸用于接下来的边界限制
	reset_size()
	_update_position()

	# 渐现动画
	_current_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_current_tween.tween_property(self, "modulate:a", 1.0, fade_duration)

## 对外接口：隐藏提示框（并取消任何正在等待的显示）
func hide_tooltip() -> void:
	clear_fixed_anchor()
	# 取消挂起的显示，同时自增 ID 以废弃之前可能正在 await 的显示请求
	_request_id += 1
	_pending_show = false
	_hover_time = 0.0

	if not _is_visible:
		# 显示请求已提前 show() 以计算排版，但两帧等待结束前还没有标记为可见。
		# 此时取消也必须真正隐藏节点，并终止旧渐变，避免留下透明但 visible 的提示框。
		if _current_tween and _current_tween.is_valid():
			_current_tween.kill()
		hide()
		return

	_is_visible = false

	if _current_tween and _current_tween.is_valid():
		_current_tween.kill()

	_current_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_current_tween.tween_property(self, "modulate:a", 0.0, fade_duration)
	_current_tween.tween_callback(hide)

## 内部逻辑：根据鼠标位置更新提示框坐标，并防止超出屏幕边界
func _update_position() -> void:
	var mouse_pos: Vector2 = _fixed_anchor if _has_fixed_anchor else get_viewport().get_mouse_position()
	var target_pos: Vector2 = mouse_pos + mouse_offset

	# 获取当前提示框的实际渲染宽高
	var panel_size: Vector2 = size

	# 屏幕右侧边界检测：如果超出了右侧，则将提示框翻转到鼠标左侧
	if target_pos.x + panel_size.x > _screen_size.x - EDGE_INSET.x:
		target_pos.x = mouse_pos.x - panel_size.x - mouse_offset.x

	# 屏幕下侧边界检测：如果超出了下侧，则将提示框翻转到鼠标上方
	if target_pos.y + panel_size.y > _screen_size.y - EDGE_INSET.y:
		target_pos.y = mouse_pos.y - panel_size.y - mouse_offset.y

	# 屏幕左侧与上侧的极限保护（兜底）
	# 极小视口优先保住左上角，固定锚点移出视口时同时限制另一端。
	var limit: Vector2 = (_screen_size - panel_size - EDGE_INSET).max(Vector2.ZERO)
	target_pos = target_pos.clamp(EDGE_INSET.min(limit), limit)

	# 赋值坐标
	global_position = target_pos.round()

## 当窗口大小改变时刷新缓存的屏幕尺寸
func _on_viewport_size_changed() -> void:
	_screen_size = get_viewport_rect().size
