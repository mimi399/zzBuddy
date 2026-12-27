extends RefCounted

## 只为可见控件创建短暂的过渡。重复操作从当前位置衔接。
static func enter(node: Control, delay := 0.0, initial_scale := 0.965) -> void:
	if not node.is_visible_in_tree():
		return
	var tween := _replace(node)
	node.modulate.a = 0.0
	node.scale = Vector2.ONE * initial_scale
	node.pivot_offset = node.size * 0.5
	tween.set_parallel()
	tween.tween_property(node, "modulate:a", 1.0, 0.14).set_delay(delay).set_trans(Tween.TRANS_SINE)
	tween.tween_property(node, "scale", Vector2.ONE, 0.22).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func press(button: Button, down: bool) -> void:
	button.pivot_offset = button.size / 2
	var tween := _replace(button)
	button.modulate.a = 1.0
	var target := 0.95 if down else 1.0
	var motion := tween.tween_property(button, "scale", Vector2.ONE * target, 0.07 if down else 0.18)
	motion.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD if down else Tween.TRANS_BACK)

static func _replace(node: Control) -> Tween:
	var old: Tween = node.get_meta(&"motion") if node.has_meta(&"motion") else null
	if old and old.is_valid():
		old.kill()
	var tween := node.create_tween()
	node.set_meta(&"motion", tween)
	return tween
