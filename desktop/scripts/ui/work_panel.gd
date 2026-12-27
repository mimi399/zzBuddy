extends VBoxContainer

## 工作面板和迷你卡片共用一只计时器。每次直接读取本地墙钟，休眠恢复后无需补帧。
signal page_requested(key: String)
signal mini_requested
signal subtitle_changed(text: String)
signal routine_changed(routine: String, speed: float)

const Style = preload("res://scripts/ui/buddy_ui.gd")
const Editor = preload("res://scripts/ui/work_editor.gd")
const Clock = preload("res://scripts/work/work_clock.gd")
const Farm = preload("res://scripts/ui/salary_farm.gd")
const Earnings = preload("res://scripts/work/earnings_tracker.gd")
const STATES := {"before": "未上班", "working": "工作中", "break": "午休中", "off": "已下班", "rest": "休息日"}

var style: Style
var editor := Editor.new()
var mini := PanelContainer.new()
var config_path := "user://work.cfg"
var cfg := Clock.defaults()
var now_provider: Callable = Time.get_datetime_dict_from_system
var amount_hidden := false
var pinned := false
var timer := Timer.new()
var farm := Farm.new()
var mini_farm := Farm.new()
var _earnings := Earnings.new()
var _configured := false
var _card: PanelContainer
var _title: Label
var _today: Label
var _month: Label
var _progress: ProgressBar
var _eye: Button
var _rows := {}
var _mini_today: Label
var _mini_end: Label
var _mini_holiday: Label
var _pin_button: Button
var subtitle := ""

func setup(s: Style, canvas: CanvasLayer) -> void:
	style = s
	_load_config()
	add_theme_constant_override("separation", s.px(8))
	_build_card()
	var counts := s.column(self, 1)
	counts.size_flags_vertical = SIZE_EXPAND_FILL
	_countdown(counts, "end", "clock", 1)
	_countdown(counts, "holiday", "holiday", 2)
	_countdown(counts, "payday", "payday", 0)
	var footer := s.row(self)
	_pin_button = s.button(footer, "迷你模式", "pin", "ghost")
	_pin_button.tooltip_text = "在小布身边显示计时卡片，点击卡片返回"
	_pin_button.pressed.connect(_toggle_pin)
	footer.add_spacer(false)
	s.button(footer, "工作设置", "settings", "primary").pressed.connect(edit.bind(0))
	_build_mini(canvas)
	apply_theme()
	editor.setup(style)
	editor.saved.connect(_save)
	editor.cancelled.connect(func(): page_requested.emit("work"))
	timer.wait_time = 1.0
	add_child(timer)
	timer.timeout.connect(refresh)
	visibility_changed.connect(_reset_earnings)
	mini.visibility_changed.connect(_reset_earnings)
	timer.start()
	refresh()

func _build_card() -> void:
	_card = PanelContainer.new()
	add_child(_card)
	var stack := style.column(_card, 6)
	var body := style.row(stack, 6)
	var numbers := style.column(body, 0)
	numbers.size_flags_horizontal = SIZE_EXPAND_FILL
	var heading := style.row(numbers, 5)
	_title = style.label(heading, "", 13, style.MUTED, true)
	_eye = style.button(heading, "", "eye", "ghost")
	_eye.custom_minimum_size = Vector2(style.px(28), style.px(24))
	_eye.add_theme_constant_override("icon_max_width", style.px(16))
	_eye.pressed.connect(_toggle_privacy)
	_today = style.label(numbers, "", 27, style.ACCENT, true)
	_today.clip_text = true
	_month = style.label(numbers, "", 14, style.INK)
	_month.clip_text = true
	numbers.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(farm)
	farm.setup(style.bold, style.px(154))
	_progress = ProgressBar.new()
	_progress.max_value = 1.0
	_progress.step = 0.00001
	_progress.show_percentage = false
	_progress.custom_minimum_size.y = style.px(5)
	stack.add_child(_progress)

func _countdown(parent: Node, key: String, icon: String, section: int) -> void:
	var btn := style.button(parent, "", "", "ghost")
	btn.size_flags_vertical = SIZE_EXPAND_FILL
	btn.pressed.connect(edit.bind(section))
	var line := style.row(btn, 8)
	line.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	line.offset_left = style.px(5)
	line.offset_right = -style.px(5)
	line.mouse_filter = MOUSE_FILTER_IGNORE
	var symbol := TextureRect.new()
	symbol.texture = style.icon(icon)
	symbol.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	symbol.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	symbol.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	symbol.mouse_filter = MOUSE_FILTER_IGNORE
	symbol.custom_minimum_size = Vector2.ONE * style.px(19)
	line.add_child(symbol)
	var title := style.label(line, "", 14, style.INK, true)
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	var detail := style.label(line, "", 13, style.MUTED)
	var time := style.label(line, "", 16, style.ACCENT if key == "end" else style.INK, true)
	time.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	time.custom_minimum_size.x = style.px(131)
	_rows[key] = {"button": btn, "title": title, "detail": detail, "time": time, "symbol": symbol}

func _build_mini(canvas: CanvasLayer) -> void:
	mini.hide()
	canvas.add_child(mini)
	mini.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	mini.custom_minimum_size.x = style.px(212)
	var stack := style.column(mini, 1)
	stack.mouse_filter = MOUSE_FILTER_IGNORE
	var heading := style.row(stack, 4)
	heading.mouse_filter = MOUSE_FILTER_IGNORE
	_mini_today = style.label(heading, "", 15, style.ACCENT, true)
	_mini_today.size_flags_horizontal = SIZE_EXPAND_FILL
	_mini_today.clip_text = true
	var close := style.button(heading, "", "close", "ghost")
	close.custom_minimum_size = Vector2.ONE * style.px(24)
	close.tooltip_text = "关闭迷你模式"
	close.pressed.connect(_toggle_pin)
	stack.add_child(mini_farm)
	mini_farm.setup(style.bold, style.px(186), true)
	_mini_end = style.label(stack, "", 14, style.INK, true)
	_mini_holiday = style.label(stack, "", 13, style.MUTED)
	_mini_holiday.clip_text = true
	mini.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			mini.accept_event()
			page_requested.emit("work"))

func apply_theme() -> void:
	farm.set_night(style._dark())
	mini_farm.set_night(style._dark())
	_card.add_theme_stylebox_override("panel", style.box(style.colors.reply, 16, Color.TRANSPARENT, 15, 10))
	_progress.add_theme_stylebox_override("background", style.box(style.colors.paper, 3))
	_progress.add_theme_stylebox_override("fill", style.box(style.colors.primary, 3))
	for row in _rows.values():
		row.symbol.modulate = style.colors.accent
	mini.theme = style.theme
	var bg := style.surface(16)
	bg.set_content_margin_all(style.px(13))
	bg.content_margin_top = style.px(8)
	bg.content_margin_bottom = style.px(10)
	mini.add_theme_stylebox_override("panel", bg)
	mini.reset_size()

func _load_config() -> void:
	var file := ConfigFile.new()
	if not FileAccess.file_exists(config_path) or file.load(config_path) != OK:
		return
	var stored = file.get_value("work", "schedule", {})
	if stored is Dictionary and Clock.validate(stored).is_empty():
		cfg = stored
		_configured = true
		amount_hidden = file.get_value("work", "hidden", false) == true

func _persist(schedule: Dictionary) -> bool:
	var file := ConfigFile.new()
	file.set_value("work", "schedule", schedule)
	file.set_value("work", "hidden", amount_hidden)
	return file.save(config_path) == OK

func edit(section: int) -> void:
	editor.begin(cfg, amount_hidden, section)
	page_requested.emit("work_edit")

func _save() -> void:
	var draft := editor.values()
	if not editor.validate(draft):
		return
	if not _persist(draft):
		editor.show_error("无法写入本机工作配置，请检查文件权限")
		return
	cfg = draft
	_configured = true
	page_requested.emit("work")

func _toggle_pin() -> void:
	pinned = not pinned
	_pin_button.text = "关闭迷你模式" if pinned else "迷你模式"
	if pinned:
		mini_requested.emit()
	else:
		mini.hide()

func _toggle_privacy() -> void:
	amount_hidden = not amount_hidden
	refresh()
	if not _persist(cfg):
		_eye.tooltip_text = "隐藏状态仅在本次运行生效"

func _reset_earnings() -> void:
	_earnings.reset()
	refresh()

func refresh() -> void:
	render_at(now_provider.call())

func render_at(now: Dictionary) -> void:
	var data := Clock.snapshot(cfg, now, amount_hidden)
	routine_changed.emit(data.routine, data.tilling_speed)
	# 桌宠一直需要作息信号；只有可见的卡片才采样收入差额、更新控件。
	if not is_visible_in_tree() and not mini.is_visible_in_tree():
		return
	var status := "%d月%d日 · %s" % [now.month, now.day, STATES[data.state]]
	if subtitle != status:
		subtitle = status
		subtitle_changed.emit(subtitle)
	var known: bool = not cfg.amount.is_empty()
	_eye.visible = known
	_eye.icon = style.icon("hidden" if amount_hidden else "eye")
	_eye.tooltip_text = "显示金额" if amount_hidden else "隐藏金额"
	_title.text = "今日薪资 · 估算" if known else "今日与本月薪资"
	var daily := "¥ ••••" if amount_hidden else money(data.today_cents)
	var monthly := "¥ ••••" if amount_hidden else money(data.month_cents)
	_today.text = daily if known else "待设置"
	_today.add_theme_font_size_override("font_size", style.px(27 if _today.text.length() < 13 else 21))
	_month.text = "本月累计  " + monthly if known else "点工作设置填写薪资"
	_month.add_theme_font_size_override("font_size", style.px(12 if _month.text.length() > 18 else 14))
	var earned := _earnings.advance(cfg, now, data)
	var active: bool = data.state == "working"
	var reward := ("+" + money(earned).replace(" ", "")) if earned > 0 and not amount_hidden else ""
	var scene := mini_farm if mini.is_visible_in_tree() else farm
	# 隐藏金额后固定按工作节奏出金币，避免通过出币频率推算收入。
	var show_coin := (active and float(cfg.amount) > 0.0) if amount_hidden else earned > 0
	scene.tick(active, show_coin, reward, data.routine)
	_progress.value = data.fraction
	_progress.tooltip_text = "今日工时 %.1f%% · 本月 %d 个工作日" % [data.fraction * 100, data.workdays]
	var end_text := duration(data.end_seconds)
	if data.state == "off":
		end_text = "已下班"
	elif data.state == "rest":
		end_text = "今天休息"
	var vacation := duration(data.holiday_seconds)
	if data.holiday_seconds == 0:
		vacation = "休假中"
	elif data.holiday_seconds < 0:
		vacation = "设置日期"
	var payday := duration(data.payday_seconds) if data.payday_seconds else "今日发薪"
	if not _configured:
		payday = "设置发薪日"
	_fill("end", "下班", cfg.end, end_text)
	_fill("holiday", data.holiday_name, _date(data.holiday_date), vacation)
	_fill("payday", "发薪", _date(data.payday_date) + "  " + cfg.pay_time if _configured else "", payday)
	_mini_today.text = "今日  " + daily if known else subtitle
	_mini_end.text = "下班    " + end_text
	_mini_holiday.text = ("周休" if data.holiday_name == "周休" else "假期") + "    " + vacation

func _fill(key: String, title: String, target: String, value: String) -> void:
	var item: Dictionary = _rows[key]
	item.title.text = title
	item.detail.text = target
	item.time.text = value
	item.button.tooltip_text = "%s  %s · 点击调整" % [title, target]
	item.button.accessibility_name = title + " " + value

static func _date(iso: String) -> String:
	return iso.substr(5).replace("-", "/") if not iso.is_empty() else ""

@warning_ignore("integer_division")
static func duration(seconds: int) -> String:
	seconds = maxi(seconds, 0)
	var days := seconds / 86400
	var hours := (seconds / 3600) % 24
	if days > 999:
		return "%d 天" % days
	var clock := "%02d:%02d:%02d" % [hours, seconds / 60 % 60, seconds % 60]
	return ("%d 天 " % days if days > 0 else "") + clock

@warning_ignore("integer_division")
static func money(cents: int) -> String:
	var whole := str(cents / 100)
	for i in range(whole.length() - 3, 0, -3):
		whole = whole.insert(i, ",")
	return "¥ %s.%02d" % [whole, cents % 100]
