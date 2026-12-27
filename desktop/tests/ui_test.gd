extends SceneTree

## --script res://tests/ui_test.gd 可无窗口回归。使用图形驱动并设置
## ZZBUDDY_PREVIEW 为输出目录时，额外保存同一场景的实际绘制结果。
var viewport: SubViewport
var pet
var preview := OS.get_environment("ZZBUDDY_PREVIEW")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(646, 558)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var backdrop := ColorRect.new()
	backdrop.color = Color("#dcebe4")
	backdrop.size = viewport.size
	viewport.add_child(backdrop)
	pet = load("res://scenes/desktop_pet.tscn").instantiate()
	pet.get_node("ChatUI/Panel").work.now_provider = _work_time
	viewport.add_child(pet)
	pet.art.set_static_preview(true)
	pet.pet_body.position = Vector2(528, 455)
	pet._reposition()
	await _capture("welcome")
	_click(MOUSE_BUTTON_LEFT)
	assert(pet.ui.visible and pet.ui.page == "chat")
	await _capture("chat")
	for key in ["skins", "settings", "plaza"]:
		pet.ui._tabs[key].pressed.emit()
		await _capture(key)
	assert(pet.ui.page == "login")
	pet.ui.social._mode_button.pressed.emit()
	await _capture("register")
	_click(MOUSE_BUTTON_RIGHT)
	assert(pet.ui.page == "menu")
	await _capture("menu")
	assert(pet.ui._farm_button.text == "开始耕地" and pet.ui._farm_button.icon != null)
	var actions: Array[String] = []
	pet.ui.action_requested.connect(func(key: String): actions.append(key), CONNECT_ONE_SHOT)
	pet.ui._farm_button.pressed.emit()
	assert(actions == ["farm"])
	pet.ui.show_menu(false, false, true)
	assert(pet.ui._farm_button.text == "停止耕地")
	pet.ui._farm_button.pressed.emit()
	_click(MOUSE_BUTTON_RIGHT)
	pet.ui._walk_button.pressed.emit()
	assert(not pet.ui.visible and pet._paused and pet.state_timer.is_stopped())
	_click(MOUSE_BUTTON_RIGHT)
	pet.ui._walk_button.pressed.emit()
	assert(not pet._paused and not pet.state_timer.is_stopped())
	_click(MOUSE_BUTTON_LEFT)
	var chat = pet.ui.chat
	for i in 45:
		chat._bubble("0123456789".repeat(40), i % 2 == 0)
	assert(chat.history.get_child_count() == 40)
	root.get_node("LLMManager").font_size = 32
	chat.apply_font()
	await _capture("long")
	assert(chat.send.get_global_rect().end.x < pet.ui.get_rect().end.x)
	chat.reset()
	root.get_node("LLMManager").font_size = 0
	pet.ui.hide_window()
	var original: Vector2 = pet.pet_body.position
	var press := InputEventMouseButton.new()
	press.position = original
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	pet._input(press)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(5, 5)
	pet._input(drag)
	press.pressed = false
	pet._input(press)
	assert(not pet.ui.visible and pet.pet_body.position != original)
	assert(pet.pet_body.position.x >= 78 and pet.pet_body.position.y >= 78)
	pet.ui.open("skins")
	await _capture("edge")
	# 在大屏创建新场景，缩小可视区域检查四周留白和缩放后的最小尺寸。
	pet.free()
	viewport.size = Vector2i(3840, 2160)
	pet = load("res://scenes/desktop_pet.tscn").instantiate()
	pet.get_node("ChatUI/Panel").work.now_provider = _work_time
	viewport.add_child(pet)
	pet.art.set_static_preview(true)
	viewport.size = Vector2i(920, 634)
	backdrop.size = viewport.size
	pet.pet_body.position = Vector2(751, 498)
	pet.ui.open("chat")
	await _capture("zzBuddy-chat")
	viewport.size = Vector2i(920, 794)
	backdrop.size = viewport.size
	pet.pet_body.position = Vector2(751, 658)
	pet.ui.open("skins")
	await _capture("zzBuddy-skins")
	pet.ui.open("settings")
	await _capture("zzBuddy-settings")
	pet.ui._providers.omlx.pressed.emit()
	assert(not pet.ui._url.editable and pet.ui._browse_models.visible)
	await _capture("zzBuddy-mac")
	pet.ui._providers.ollama.pressed.emit()
	assert(pet.ui._url.editable and not pet.ui._browse_models.visible)
	pet.ui._toggle_themes()
	await _capture("zzBuddy-picker")
	assert(pet.ui.picker.get_global_rect().encloses(pet.ui.picker.tiles.lantern.get_global_rect()))
	pet.ui.picker.back.emit()
	assert(pet.ui.page == "settings")
	print("PASS desktop UI")
	quit()

func _work_time() -> Dictionary:
	return Time.get_datetime_dict_from_datetime_string("2026-06-16T15:23:17", false)

func _click(button: MouseButton) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = pet.pet_body.position
	event.pressed = true
	pet._input(event)
	event.pressed = false
	pet._input(event)

func _capture(key: String) -> void:
	for i in 6:
		await process_frame
	if not preview.is_empty() and DisplayServer.get_name() != "headless":
		await create_timer(0.48).timeout
	if pet.ui.visible:
		var rect: Rect2 = pet.ui.get_rect()
		print(key, " ", rect, " body ", pet.ui._pages[pet.ui.page].size)
		assert(Rect2(Vector2.ZERO, viewport.size).encloses(rect))
		assert(rect.size.x == pet._style.px(396))
	if not preview.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		assert(image.save_png(preview.path_join(key + ".png")) == OK)
