extends VBoxContainer

## 分页编辑同一份草稿。所有字段通过校验、写入本机后才替换正在使用的配置。
signal saved
signal cancelled
const Clock = preload("res://scripts/work/work_clock.gd")
const Style = preload("res://scripts/ui/buddy_ui.gd")
const Motion = preload("res://scripts/ui/buddy_motion.gd")
const SECTIONS := ["计薪", "作息", "假期"]
var style: Style
var fields := {}
var _sections := []
var _tabs := []
var _alert: Label
var _week_buttons := []
var _modes := {}
var _mode: String
var _unit: Label
var _help: Label

func setup(s: Style) -> void:
	style = s
	add_theme_constant_override("separation", s.px(6))
	var tabs := s.row(self, 4)
	for i in SECTIONS.size():
		var btn := s.button(tabs, SECTIONS[i], ["payday", "clock", "holiday"][i], "ghost")
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		btn.pressed.connect(section.bind(i))
		_tabs.append(btn)
		var content := s.column(self, 7)
		content.size_flags_vertical = SIZE_EXPAND_FILL
		_sections.append(content)
	_salary(_sections[0])
	_hours(_sections[1])
	_holiday(_sections[2])
	_alert = s.label(self, "", 13, s.ACCENT)
	_alert.clip_text = true
	_alert.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var footer := s.row(self)
	s.button(footer, "取消", "back", "ghost").pressed.connect(cancelled.emit)
	footer.add_spacer(false)
	s.button(footer, "保存全部", "check", "primary").pressed.connect(saved.emit)
	section(0)

func _salary(form: VBoxContainer) -> void:
	var row := style.row(form, 6)
	for id in ["monthly", "daily"]:
		var button := style.button(row, "按月薪" if id == "monthly" else "按日薪")
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(_choose_mode.bind(id))
		_modes[id] = button
	var amount := style.row(form, 8)
	_unit = _caption(amount, "月薪")
	_add_field(amount, "amount", "选填，单位为元", 13)
	var pay := style.row(form, 6)
	_caption(pay, "每月发薪")
	_add_field(pay, "payday", "1–31", 2)
	style.label(pay, "日", 14, style.MUTED)
	_add_field(pay, "pay_time", "09:00", 5)
	_help = _note(form, "")

func _hours(form: VBoxContainer) -> void:
	_range(form, "上下班", "start", "end")
	_range(form, "午休", "break_start", "break_end")
	var row := style.row(form, 5)
	for i in 7:
		var btn := style.button(row, "一二三四五六日"[i])
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		btn.tooltip_text = "星期" + btn.text
		btn.pressed.connect(_mark_day.bind(i))
		_week_buttons.append(btn)
	_note(form, "选择每周工作日。时间用 24 小时制，不午休可将两栏留空。")

func _holiday(form: VBoxContainer) -> void:
	var name_row := style.row(form)
	_caption(name_row, "假期名称")
	_add_field(name_row, "holiday_name", "例如：年假", 12)
	var date_row := style.row(form)
	_caption(date_row, "开始日期")
	_add_field(date_row, "holiday", "YYYY-MM-DD", 10)
	var clear := style.button(form, "改用下次周休", "holiday", "soft")
	clear.pressed.connect(func():
		fields.holiday_name.clear()
		fields.holiday.clear()
		show_error(""))
	_note(form, "指定日期按当天零点倒计时，不改变计薪排班。日期留空或已过期时，倒数到周休前下班。")

func _caption(parent: Control, value: String) -> Label:
	var label := style.label(parent, value, 14, style.INK, true)
	label.custom_minimum_size.x = style.px(70)
	return label

func _add_field(parent: Control, key: String, hint: String, limit: int) -> void:
	var node := style.field(parent, hint)
	node.max_length = limit
	node.text_changed.connect(func(_value: String): show_error(""))
	node.custom_minimum_size.y = style.px(37)
	fields[key] = node

func _note(parent: Control, value: String) -> Label:
	var note := style.label(parent, value, 13, style.MUTED)
	# 隐藏页首次显示前先给出排版宽度，避免按单字换行计算窗口高度。
	note.size.x = style.px(350)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return note

func _range(parent: VBoxContainer, caption: String, first: String, last: String) -> void:
	var row := style.row(parent, 6)
	_caption(row, caption)
	_add_field(row, first, "HH:MM", 5)
	style.label(row, "至", 13, style.MUTED)
	_add_field(row, last, "HH:MM", 5)

func section(index: int) -> void:
	for i in SECTIONS.size():
		_sections[i].visible = i == index
		style.paint(_tabs[i], "soft" if i == index else "ghost")
	Motion.enter(_sections[index])
	show_error("")

func _choose_mode(mode: String) -> void:
	_mode = mode
	for id in _modes:
		style.paint(_modes[id], "active" if id == mode else "plain")
	_unit.text = "月薪" if mode == "monthly" else "日薪"
	_help.text = ("月薪按本月工作日均摊。" if mode == "monthly" else "每个工作日按同一日薪计算。") + "小月无对应发薪日时取月末。金额只存本机。"

func _mark_day(index: int) -> void:
	_set_day(index, not _week_buttons[index].get_meta("selected"))
	show_error("")

func _set_day(index: int, on: bool) -> void:
	var btn: Button = _week_buttons[index]
	btn.set_meta("selected", on)
	style.paint(btn, "primary" if on else "plain")

func begin(cfg: Dictionary, amount_hidden: bool, index := 0) -> void:
	_choose_mode(cfg.mode)
	for id in fields:
		fields[id].text = str(cfg[id])
	fields.amount.secret = amount_hidden
	for i in 7:
		_set_day(i, cfg.weekdays.has(i + 1))
	section(index)

func values() -> Dictionary:
	var draft := Clock.defaults()
	draft.mode = _mode
	for id in fields:
		var value: String = fields[id].text.strip_edges().replace("：", ":")
		if id == "payday":
			draft.payday = value.to_int() if value.is_valid_int() else 0
		else:
			draft[id] = value
	draft.weekdays = []
	for i in 7:
		if _week_buttons[i].get_meta("selected"):
			draft.weekdays.append(i + 1)
	return draft

func validate(draft: Dictionary) -> bool:
	var keys := [["mode", "amount", "payday", "pay_time"], ["start", "end", "break_start", "break_end", "weekdays"], ["holiday", "holiday_name"]]
	for i in keys.size():
		var partial := Clock.defaults()
		for key in keys[i]:
			partial[key] = draft[key]
		var error := Clock.validate(partial)
		if not error.is_empty():
			section(i)
			show_error(error)
			return false
	return true

func show_error(message: String) -> void:
	_alert.text = message
	_alert.tooltip_text = message
