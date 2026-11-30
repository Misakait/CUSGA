extends Node2D

## 单件景物的靠近淡化；摆动由场景里的 AnimationPlayer 负责。

## 玩家进入检测区后景物保留的不透明度。
@export_range(0.0, 1.0, 0.05) var nearby_opacity: float = 0.35
## 靠近淡化和离开恢复的时间，单位为秒。
@export_range(0.01, 1.0, 0.01) var fade_duration: float = 0.18

var _fade_tween: Tween


func _ready() -> void:
	var animation := $AnimationPlayer as AnimationPlayer
	if animation.has_animation(&"sway"):
		animation.play(&"sway")
		# 同一种植物在不同位置错开起始时间，避免整片竹林齐步摆动。
		animation.seek(fposmod(global_position.x * 0.013 + global_position.y * 0.007,
			animation.get_animation(&"sway").length), true)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group(&"Player"):
		_fade_to(nearby_opacity)


func _on_body_exited(body: Node2D) -> void:
	if body.is_in_group(&"Player"):
		_fade_to(1.0)


func _fade_to(opacity: float) -> void:
	# 快速进出时从当前透明度重新过渡，防止两段动画互相覆盖。
	if _fade_tween != null and _fade_tween.is_valid():
		_fade_tween.kill()
	_fade_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fade_tween.tween_property(self, ^"modulate:a", opacity, fade_duration)
