extends SceneTree

## 仅用于 Windows 桌面图形测试。只向测试窗口投递输入，不读取桌面。
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() != "Windows":
		print("SKIP native Windows test")
		quit()
		return
	var pet = load("res://scenes/desktop_pet.tscn").instantiate()
	var work = pet.get_node("ChatUI/Panel").work
	work.config_path = OS.get_environment("TEMP").path_join("zzbuddy-window-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()])
	work.now_provider = func(): return Time.get_datetime_dict_from_datetime_string("2026-06-16T15:23:17", false)
	root.add_child(pet)
	for i in 8:
		await process_frame
	print("Window ", root.size, " use ", pet._area, " mode ", root.mode,
		" transparent ", root.transparent, " borderless ", root.borderless,
		" no focus ", root.unfocusable, " pet ", pet.pet_body.position)
	if pet._rdp:
		assert(not root.transparent and not root.transparent_bg)
	else:
		assert(root.transparent and root.transparent_bg and root.borderless and root.unfocusable)
		assert(root.size.x >= 396 and root.size.y >= 494)
		assert(Vector2(root.size) == pet._area)
		assert(Geometry2D.is_point_in_polygon(pet.pet_body.position, root.mouse_passthrough_polygon))
		assert(not Geometry2D.is_point_in_polygon(Vector2(10, 10), root.mouse_passthrough_polygon))
	_click(pet.pet_body.position)
	for i in 6:
		await process_frame
	print("Activated ", pet.ui.page, " at ", pet.ui.get_rect(), " focus ", root.has_focus())
	assert(pet.ui.page == "chat" and pet.ui.chat.input.has_focus())
	if not pet._rdp:
		assert(not root.unfocusable and root.transparent_bg)
		assert(Geometry2D.is_point_in_polygon(pet.ui.get_rect().get_center(), root.mouse_passthrough_polygon))
		assert(not Geometry2D.is_point_in_polygon(Vector2(10, 10), root.mouse_passthrough_polygon))
	pet.ui.chat.input.text = "未发送的草稿"
	await _test_system_minimize(pet)
	await _test_taskbar(pet, true)
	assert(pet.ui.visible and pet.ui.page == "chat" and pet.ui.chat.input.text == "未发送的草稿")
	assert(pet.ui.chat.input.has_focus())
	_click(pet.ui._tabs.work.get_global_rect().get_center())
	for i in 8:
		await process_frame
	assert(pet.ui.page == "work" and not pet.ui.work.timer.is_stopped())
	_click(pet.ui.work.farm.get_global_rect().get_center())
	await process_frame
	assert(pet._farm_mode == pet.Farm.Mode.CONTINUOUS and pet.ui.page == "work")
	await _test_background_close(pet)
	await _test_taskbar(pet)
	assert(pet.ui.page == "work" and pet.ui.visible)
	var phase_after_restore: float = pet.tilling.phase
	await create_timer(0.25).timeout
	assert(pet.art._tilling and pet.tilling.visible)
	assert(not is_equal_approx(pet.tilling.phase, phase_after_restore), "还原窗口后应继续挥锄")
	_click(pet.ui.work._pin_button.get_global_rect().get_center())
	for i in 16:
		await process_frame
	assert(pet.ui.work.mini.visible and not pet.ui.visible)
	await _test_taskbar(pet)
	assert(pet.ui.work.mini.visible and not pet.ui.visible)
	var center: Vector2 = pet.ui.work.mini.get_global_rect().get_center()
	if not pet._rdp:
		assert(Geometry2D.is_point_in_polygon(center, root.mouse_passthrough_polygon))
		assert(Geometry2D.is_point_in_polygon(pet.pet_body.position, root.mouse_passthrough_polygon))
	_click(center)
	for i in 8:
		await process_frame
	assert(pet.ui.visible and pet.ui.page == "work")
	_click(pet.ui.work.farm.get_global_rect().get_center())
	await process_frame
	assert(pet._farm_mode == pet.Farm.Mode.STOPPED and not pet.tilling.visible)
	_click(pet.ui.work._pin_button.get_global_rect().get_center())
	assert(not pet.ui.work.pinned)
	_click(pet.ui._tabs.skins.get_global_rect().get_center())
	for i in 5:
		await process_frame
	assert(pet.ui.page == "skins")
	print("Wardrobe ", pet.ui.get_rect(), " view ", pet.ui.wardrobe.grid.size)
	var sample := OS.get_environment("ZZBUDDY_TEST_SKIN_FILE")
	if not sample.is_empty():
		var original: String = root.get_node("SkinManager").current_skin_id
		if OS.get_environment("ZZBUDDY_TEST_PICKER") == "1":
			for i in 18:
				await process_frame
			pet.ui.wardrobe._upload.pressed.connect(func(): print("Open picker ", pet.ui.wardrobe._dialog.title))
			_click(pet.ui.wardrobe._upload.get_global_rect().get_center())
			for i in 800:
				if pet.ui.page == "skin_edit":
					break
				await process_frame
			assert(pet.ui.wardrobe._name.text == sample.get_file().get_basename())
			print("PASS Windows native file picker")
		else:
			root.files_dropped.emit(PackedStringArray([sample]))
		for i in 14:
			await process_frame
		assert(pet.ui.page == "skin_edit" and pet._sprite.visible and not pet.art.visible)
		if not pet._rdp:
			assert(Geometry2D.is_point_in_polygon(pet.ui.wardrobe._apply.get_global_rect().get_center(), root.mouse_passthrough_polygon))
		_click(pet.ui._tabs.skins.get_global_rect().get_center())
		for i in 8:
			await process_frame
		assert(pet.ui.page == "skins" and root.get_node("SkinManager").current_skin_id == original)
		assert(pet.ui.wardrobe._picture.texture == null)
		print("PASS Windows skin preview and cancellation")
	if not pet._rdp:
		pet.ui.position = Vector2(45, 45)
		pet._update_passthrough()
		var region := root.mouse_passthrough_polygon
		assert(Geometry2D.is_point_in_polygon(pet.ui.get_rect().get_center(), region))
		assert(Geometry2D.is_point_in_polygon(pet.pet_body.position, region))
		assert(not Geometry2D.is_point_in_polygon(Vector2(root.size) / 2 + Vector2(0, 100), region))
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	assert(not pet.ui.visible)
	if not pet._rdp:
		assert(root.unfocusable and root.mouse_passthrough_polygon.size() == 16)
		pet._action("farm")
		for i in 6:
			await process_frame
		assert(pet._farm_mode == pet.Farm.Mode.CONTINUOUS and pet.art._tilling and pet.tilling.visible)
		var region := root.mouse_passthrough_polygon
		for point in [Vector2(-57,-65), Vector2(106,60), Vector2(96,0)]:
			assert(Geometry2D.is_point_in_polygon(pet.tilling.to_global(point), region))
		await _test_taskbar(pet)
		assert(pet.art._tilling and pet.tilling.visible)
		pet._action("farm")
		await process_frame
		assert(not pet.tilling.visible and root.mouse_passthrough_polygon.size() == 16)
		print("PASS native pet tilling bounds, minimize and restore")
		var work_clock: Callable = pet.ui.work.now_provider
		pet.ui.work.now_provider = func(): return Time.get_datetime_dict_from_datetime_string("2026-06-16T22:00:00", false)
		pet.ui.work.refresh()
		await process_frame
		assert(pet._routine == "sleep")
		assert(Geometry2D.is_point_in_polygon(pet.art.to_global(Vector2(-89, -10)), root.mouse_passthrough_polygon))
		pet.ui.work.now_provider = work_clock
		pet.ui.work.refresh()
		var original := root.size
		pet._action("window")
		for i in 4:
			await process_frame
		print("Compact ", root.size)
		assert(root.size.x < original.x and root.size.y < original.y)
		await _test_taskbar(pet)
		assert(not pet.ui.visible and root.unfocusable)
		pet._action("window")
		for i in 4:
			await process_frame
		print("Expanded ", root.size)
		# 无边框窗口可能按普通窗口铺满，或以原生最大化占满工作区。
		if root.mode == Window.MODE_MAXIMIZED:
			assert(Rect2i(root.position, root.size) == DisplayServer.screen_get_usable_rect())
		else:
			assert(root.size == original)
	print("PASS desktop Windows window and input")
	pet._action("quit")

func _test_background_close(pet) -> void:
	var work_clock: Callable = pet.ui.work.now_provider
	_click(pet.ui._close_button.get_global_rect().get_center())
	await create_timer(0.3).timeout
	assert(pet._in_tray and not pet._tray_window_visible() and pet._tray.visible)
	pet.ui.work.now_provider = func(): return Time.get_datetime_dict_from_datetime_string("2026-06-16T12:10:00", false)
	await create_timer(1.2).timeout
	assert(pet._routine == "rest" and pet._farm_mode == pet.Farm.Mode.CONTINUOUS)
	pet._tray.pressed.emit(MOUSE_BUTTON_LEFT, Vector2i.ZERO)
	await create_timer(0.2).timeout
	assert(pet.ui.page == "work" and pet.ui.visible and pet._tray_window_visible())
	assert(not pet.tilling.visible and pet.ui.chat.input.text == "未发送的草稿")
	pet.ui.work.now_provider = work_clock
	pet.ui.work.refresh()
	assert(pet.tilling.visible)
	print("PASS main panel close to tray, background schedule, restore page and resume work")

func _test_taskbar(pet, from_panel := false) -> void:
	var bounds := Rect2i(root.position, root.size)
	var position: Vector2 = pet.pet_body.position
	var unfocusable := root.unfocusable
	assert(pet._tray != null and pet._tray.visible and pet._tray.icon != null)
	if from_panel:
		_click(pet.ui._minimize_button.get_global_rect().get_center())
	else:
		pet._tray.pressed.emit(MOUSE_BUTTON_LEFT, Vector2i.ZERO)
	# 留出 Windows 分发窗口激活事件的时间。
	await create_timer(0.3).timeout
	assert(pet._tray.visible)
	assert(not pet._tray_window_visible(), "收起到通知区域后 Windows 应隐藏主窗口")
	var focused := root.has_focus()
	pet._tray.pressed.emit(MOUSE_BUTTON_LEFT, Vector2i.ZERO)
	await create_timer(0.2).timeout
	print("Restored ", bounds, " -> ", Rect2i(root.position, root.size), " mode ", root.mode)
	assert(pet._tray_window_visible(), "点击通知区域图标后 Windows 应显示主窗口")
	assert(root.mode != Window.MODE_MINIMIZED and root.unfocusable == unfocusable)
	assert(Rect2i(root.position, root.size) == bounds, "托盘恢复应保留窗口位置和尺寸")
	assert(pet.pet_body.position == position, "托盘恢复应保留桌宠位置 %s -> %s，作息 %s，拖动 %s" % [position, pet.pet_body.position, pet._routine, pet._drag])
	if unfocusable and not focused:
		assert(not root.has_focus(), "恢复桌宠时不应抢走其他应用的键盘焦点")
	if not pet._rdp:
		assert(root.transparent and root.transparent_bg and root.borderless)
		assert(Geometry2D.is_point_in_polygon(position, root.mouse_passthrough_polygon))
		assert(not Geometry2D.is_point_in_polygon(Vector2(10, 10), root.mouse_passthrough_polygon))

func _test_system_minimize(pet) -> void:
	var original_mode := root.mode
	var bounds := Rect2i(root.position, root.size)
	for restore_using_tray in [false, true]:
		root.mode = Window.MODE_MINIMIZED
		await create_timer(0.3).timeout
		assert(root.mode == Window.MODE_MINIMIZED and pet._tray_window_visible())
		if restore_using_tray:
			pet._tray.pressed.emit(MOUSE_BUTTON_LEFT, Vector2i.ZERO)
		else:
			root.mode = original_mode
		await create_timer(0.2).timeout
		assert(root.mode != Window.MODE_MINIMIZED and pet._tray_window_visible())
		print("System minimize restored via tray=", restore_using_tray, " bounds=", Rect2i(root.position, root.size), " original=", bounds)
		assert(Rect2i(root.position, root.size) == bounds and pet.ui.page == "chat")
		assert(pet.ui.chat.input.text == "未发送的草稿")

func _click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	root.push_input(motion)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event)
