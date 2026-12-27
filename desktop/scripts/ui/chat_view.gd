extends VBoxContainer

signal reaction(emotion: String, action: String)
signal settings_requested
signal layout_changed
signal thinking_changed(active: bool)

const Style = preload("res://scripts/ui/buddy_ui.gd")
const Motion = preload("res://scripts/ui/buddy_motion.gd")
const AVATAR = preload("res://icon.svg")
const MAX_MESSAGES := 40
var style: Style
var input: LineEdit
var send: Button
var history: VBoxContainer
var suggestions: HBoxContainer
var recovery: HBoxContainer
var _scroll: ScrollContainer
var _pending: Label
var _timer := Timer.new()
var _dots := 0
var _last_text := ""

func setup(s: Style) -> void:
	style = s
	add_theme_constant_override("separation", s.px(12))
	_scroll = style.scroll(self)
	history = style.column(_scroll, 12)
	history.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.get_v_scroll_bar().changed.connect(_scroll_to_bottom)
	suggestions = style.row(self, 8)
	for item in [["讲个笑话", "chat"], ["给我打气", "heart"], ["灵感一刻", "spark"]]:
		var button := style.button(suggestions, item[0], item[1], "plain")
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = s.px(34)
		button.pressed.connect(submit.bind(item[0]))
	recovery = style.row(self)
	style.button(recovery, "重新发送", "send", "soft").pressed.connect(func(): submit(_last_text))
	style.button(recovery, "检查设置", "settings", "ghost").pressed.connect(settings_requested.emit)
	var compose := style.row(self)
	input = style.field(compose, "和小布说点什么…")
	input.max_length = 4000
	input.custom_minimum_size.y = s.px(46)
	input.text_submitted.connect(submit)
	send = style.button(compose, "", "send", "primary")
	send.custom_minimum_size = Vector2.ONE * s.px(46)
	send.add_theme_constant_override("icon_max_width", s.px(22))
	send.pressed.connect(_send_or_stop)
	_timer.wait_time = 0.45
	add_child(_timer)
	_timer.timeout.connect(_tick)
	LLMManager.response_received.connect(_on_response)
	LLMManager.error_occurred.connect(_on_error)
	reset()

func _scroll_to_bottom() -> void:
	_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)

func _font_size() -> int:
	return style.px(15) if LLMManager.font_size == 0 else clampi(LLMManager.font_size, 12, 32)

func apply_font() -> void:
	input.add_theme_font_size_override("font_size", _font_size())
	for item in history.get_children():
		item.get_meta("message").add_theme_font_size_override("font_size", _font_size())

func reset() -> void:
	if LLMManager.is_busy:
		LLMManager.cancel()
	LLMManager.clear_history()
	_timer.stop()
	for child in history.get_children():
		history.remove_child(child)
		child.queue_free()
	_last_text = ""
	suggestions.show()
	recovery.hide()
	_bubble("嗨，我是小布！\n今天过得怎么样呀？")
	apply_font()
	_set_busy(false)
	layout_changed.emit()

func _bubble(message: String, mine := false) -> Label:
	if history.get_child_count() >= MAX_MESSAGES:
		var oldest := history.get_child(0)
		history.remove_child(oldest)
		oldest.queue_free()
	var line := style.row(history, 10)
	if mine:
		line.add_spacer(false)
	else:
		var avatar := TextureRect.new()
		avatar.texture = AVATAR
		avatar.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		avatar.size_flags_vertical = SIZE_SHRINK_BEGIN
		avatar.custom_minimum_size = Vector2.ONE * style.px(40)
		line.add_child(avatar)
	var bubble := PanelContainer.new()
	line.add_child(bubble)
	bubble.theme_type_variation = &"UserMessage" if mine else &"PetReply"
	var body := style.label(bubble, message)
	line.set_meta("message", body)
	body.add_theme_constant_override("line_spacing", style.px(3))
	body.add_theme_font_size_override("font_size", _font_size())
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 限制气泡宽度，避免长链接和模型回复撑开整个窗口。
	body.custom_minimum_size.x = minf(style.px(245), ceilf(style.regular.get_multiline_string_size(
		message, HORIZONTAL_ALIGNMENT_LEFT, -1, _font_size()).x) + 2)
	Motion.enter(line, 0.0, 0.96)
	return body

func _send_or_stop() -> void:
	if not LLMManager.is_busy:
		submit(input.text)
		return
	LLMManager.cancel()
	_pending.text = "已停止回复"
	_set_busy(false)

func submit(value: String) -> void:
	var message := value.strip_edges()
	if message.is_empty() or LLMManager.is_busy:
		return
	suggestions.hide()
	recovery.hide()
	layout_changed.emit()
	_last_text = message
	input.clear()
	_bubble(message, true)
	_pending = _bubble("小布正在想…")
	_pending.custom_minimum_size.x = style.px(245)
	_set_busy(true)
	LLMManager.chat(message)

func _set_busy(busy: bool) -> void:
	thinking_changed.emit(busy)
	input.editable = not busy
	send.icon = style.icon("stop" if busy else "send")
	send.tooltip_text = "停止回复" if busy else "发送（Enter）"
	if busy:
		_timer.start()
	else:
		_timer.stop()
		if is_visible_in_tree():
			input.grab_focus()

func _tick() -> void:
	_dots = (_dots + 1) % 3
	_pending.text = "小布正在想" + "·".repeat(_dots + 1)

func _on_response(data: Dictionary) -> void:
	if not is_instance_valid(_pending):
		return
	_pending.text = str(data.get("text", "嗯，我在听。"))
	Motion.enter(_pending.get_parent())
	if is_visible_in_tree():
		_pending.visible_ratio = 0.0
		_pending.create_tween().tween_property(_pending, "visible_ratio", 1.0, clampf(_pending.text.length() * 0.024, 0.15, 0.75))
	_set_busy(false)
	reaction.emit(str(data.get("emotion", "neutral")), str(data.get("action", "idle")))

func _on_error(error: String) -> void:
	if not is_instance_valid(_pending):
		return
	if "cc-omlx" in error or "HTTP 401" in error or "HTTP 403" in error:
		_pending.text = "请检查 cc-omlx 的地址和登录配置。" if LLMManager.provider == "omlx" else "服务拒绝访问，请检查权限。"
	elif "HTTP 404" in error:
		_pending.text = "没有找到这个模型，请检查模型名称。"
	elif "request" in error.to_lower():
		_pending.text = "请确认 Mac 在线且 oMLX 服务已启动。" if LLMManager.provider == "omlx" else "暂时连不上模型，请检查 Ollama 服务和地址。"
	else:
		_pending.text = "这次没有收到有效回复，请再试一次。"
	_pending.tooltip_text = error
	recovery.show()
	_set_busy(false)
