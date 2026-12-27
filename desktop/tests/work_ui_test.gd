extends SceneTree

## 用临时配置和固定的演示数据测试，绝不写入真实薪资或模型配置。
const Clock = preload("res://scripts/work/work_clock.gd")
const DAY := {"year": 2026, "month": 6, "day": 16, "hour": 15, "minute": 23, "second": 17}
var viewport: SubViewport
var pet
var path: String
var preview := OS.get_environment("ZZBUDDY_PREVIEW")
var render := not preview.is_empty() and DisplayServer.get_name() != "headless"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(646, 558)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var backdrop := ColorRect.new()
	backdrop.size = Vector2(1000, 840)
	backdrop.color = Color("#dcebe4")
	viewport.add_child(backdrop)
	path = OS.get_environment("TEMP").path_join("zzbuddy-work-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()])
	_install(Vector2(531, 453))
	var ui = pet.ui
	var work = ui.work
	var editor = work.editor
	await process_frame
	assert(not work.timer.is_stopped())
	var snapshots: Array = []
	work.routine_changed.connect(func(state: String, speed: float): snapshots.append([state, speed]))
	var overnight := DAY.merged({"hour": 22}, true)
	work.render_at(overnight)
	assert(snapshots.back() == ["sleep", 1.0] and not work.farm.is_processing())
	work.refresh()
	assert(snapshots.back() == ["work", 1.0])
	ui.open("chat")
	await _settle()
	_click(ui._tabs.work.get_global_rect().get_center())
	assert(ui.page == "work" and not work.timer.is_stopped())
	await _capture("work-start")
	work._rows.payday.button.pressed.emit()
	assert(ui.page == "work_edit" and not work.timer.is_stopped())
	editor.fields.amount.text = "18480"
	editor.fields.pay_time.text = "10:30"
	editor.fields.payday.text = "0"
	editor.saved.emit()
	assert(ui.page == "work_edit" and not editor._alert.text.is_empty())
	assert(not FileAccess.file_exists(path))
	editor.fields.payday.text = "25"
	editor.fields.payday.text_changed.emit("25")
	assert(editor._alert.text.is_empty())
	await _capture("work-salary")
	editor.section(1)
	editor.fields.break_end.text = "19:00"
	editor.saved.emit()
	assert(ui.page == "work_edit" and not editor._alert.text.is_empty())
	editor.fields.break_end.text = "13:00"
	editor.section(1)
	await _capture("work-hours")
	editor.section(2)
	editor.fields.holiday_name.text = "海边旅行"
	editor.fields.holiday.text = "2026-06-19"
	await _capture("work-holiday")
	editor.saved.emit()
	assert(ui.page == "work" and FileAccess.file_exists(path))
	await _capture("work-overview")
	assert(work._rows.end.time.text == "02:36:43")
	assert(work._rows.holiday.time.text == "2 天 08:36:43")
	assert(work._rows.payday.time.text == "8 天 19:06:43")
	assert(work._rows.payday.detail.text == "06/25  10:30")
	var earlier: String = work._today.text
	assert(snapshots.back()[1] > 1.0)
	var next := DAY.duplicate()
	next.second += 1
	work.render_at(next)
	assert(work._today.text != earlier)
	work._eye.pressed.emit()
	assert(work.amount_hidden and "•" in work._today.text and "•" in work._month.text)
	assert(snapshots.back() == ["work", 1.0])
	work.render_at(overnight)
	assert("睡觉" in work.farm.tooltip_text)
	work._pin_button.pressed.emit()
	await _capture("work-hidden")
	assert(not ui.visible and work.mini.visible and not work.timer.is_stopped())
	assert("•" in work._mini_today.text and pet.state_timer.is_stopped())
	assert(pet._last_region == work.mini.get_rect())
	_click(work.mini.get_rect().get_center())
	assert(ui.visible and ui.page == "work")
	work._eye.pressed.emit()
	work._pin_button.pressed.emit()
	assert(not work.pinned)
	work._pin_button.pressed.emit()
	await _capture("work-mini")
	pet.pet_body.position = Vector2(78, 78)
	pet._reposition()
	assert(Rect2(Vector2.ZERO, viewport.size).encloses(work.mini.get_rect()))
	var close = work.mini.find_children("*", "Button", true, false)[0]
	_click(close.get_global_rect().get_center())
	await process_frame
	assert(not ui.visible and not work.mini.visible and not work.timer.is_stopped())
	pet.free()
	viewport.size = Vector2i(3840, 2160)
	_install(Vector2(751, 658))
	viewport.size = Vector2i(920, 794)
	pet.ui.work._load_config()
	assert(pet.ui.work.cfg.amount == "18480" and pet.ui.work.cfg.holiday_name == "海边旅行")
	pet.ui.open("work")
	await _capture("zzBuddy-work")
	pet.ui.open("themes")
	pet.ui.picker.tiles.night.pressed.emit()
	pet.ui.picker.back.emit()
	assert(pet.ui.page == "work" and pet.ui.work.cfg.payday == 25)
	await _capture("zzBuddy-work-night")
	pet.ui.work.edit(1)
	await _capture("zzBuddy-work-hours")
	pet.ui.work.editor.fields.amount.text = "100"
	pet.ui.work.editor.cancelled.emit()
	assert(pet.ui.work.cfg.amount == "18480")
	print("PASS work UI, edit, mini, privacy, persistence and high DPI")
	quit()

func _install(pos: Vector2) -> void:
	pet = load("res://scenes/desktop_pet.tscn").instantiate()
	pet.get_node("ChatUI/Panel").work.config_path = path
	pet.get_node("ChatUI/Panel").work.now_provider = func(): return DAY
	pet.get_node("ChatUI/Panel").appearance_path = path + ".theme"
	viewport.add_child(pet)
	pet.pet_body.position = pos
	pet.art.set_static_preview(true)
	pet._reposition()

func _settle() -> void:
	await create_timer(0.36).timeout

func _capture(key: String) -> void:
	await _settle()
	var ui = pet.ui
	var running: bool = not ui.work.timer.is_stopped()
	ui.work.timer.stop()
	ui.work.render_at(DAY)
	for i in 3:
		await process_frame
	if ui.visible:
		print(key, " panel ", ui.size, " body ", ui._pages[ui.page].size, " minimum ", ui._pages[ui.page].get_combined_minimum_size())
		assert(ui.size.x == pet._style.px(396))
		assert(ui.size.y <= pet._style.px(495))
		assert(Rect2(Vector2.ZERO, viewport.size).encloses(ui.get_rect()))
	if render:
		await RenderingServer.frame_post_draw
		var frame := viewport.get_texture().get_image()
		if key in ["work-mini", "work-hidden"]:
			frame = frame.get_region(Rect2i(394, 152, 252, 397))
		assert(frame.save_png(preview.path_join(key + ".png")) == OK)
	if running:
		ui.work.timer.start()

func _click(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	viewport.push_input(move, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)

func _finalize() -> void:
	if not path.is_empty():
		for suffix in ["", ".theme"]:
			if FileAccess.file_exists(path + suffix):
				DirAccess.remove_absolute(path + suffix)
