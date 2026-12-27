extends SceneTree

## --fixed-fps 30 --script res://tests/theme_test.gd
## 用独立配置切换主题，检查界面状态和主题持久化。可选渲染各主题的对照图。
const Themes = preload("res://scripts/ui/buddy_themes.gd")
var viewport: SubViewport
var pet
var destination := OS.get_environment("ZZBUDDY_PREVIEW")
var render := not destination.is_empty() and DisplayServer.get_name() != "headless"
var path := ""

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	viewport = SubViewport.new()
	viewport.size = Vector2i(646, 558)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var bg := ColorRect.new()
	bg.color = Color("#e7e9ee")
	bg.size = Vector2(1024, 830)
	viewport.add_child(bg)
	pet = load("res://scenes/desktop_pet.tscn").instantiate()
	viewport.add_child(pet)
	pet.art.set_static_preview(true)
	pet.pet_body.position = Vector2(535, 454)
	var ui = pet.ui
	path = OS.get_environment("TEMP").path_join("zzbuddy-theme-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()])
	ui.appearance_path = path
	assert(Themes.load_id(path) == Themes.DEFAULT)
	assert(not Themes.save_id("invalid", path))
	ui.open("chat")
	var greeting = ui.chat.history.get_child(0)
	var model = root.get_node("LLMManager")
	model.conversation_history = [{"role": "user", "content": "sample"}]
	var collage := Image.create_empty(1320, 870, false, Image.FORMAT_RGBA8)
	collage.fill(bg.color)
	var i := 0
	for id in Themes.STYLES:
		ui.chat.input.text = "还没发出的消息"
		ui._toggle_themes()
		assert(ui.page == "themes")
		ui.picker.tiles[id].pressed.emit()
		await process_frame
		assert(Themes.load_id(path) == id)
		assert(ui.style.current == id and ui.picker._marks[id].visible)
		assert(ui.picker.tiles.size() == 6)
		assert(not FileAccess.get_file_as_string(path).contains("sample"))
		ui.picker.back.emit()
		assert(ui.page == "chat" and ui.chat.input.text == "还没发出的消息")
		assert(ui.chat.history.get_child(0) == greeting and model.conversation_history.size() == 1)
		assert(greeting.get_meta("message").get_theme_color("font_color") == Themes.STYLES[id].ink)
		assert(ui.chat.input.get_theme_color("font_color") == Themes.STYLES[id].ink)
		assert(ui.chat.send.get_theme_stylebox("normal").bg_color == Themes.STYLES[id].primary)
		ui.chat.input.clear()
		ui.chat.input.release_focus()
		if render:
			pet.pet_body.hide()
			var frame := await _frame()
			pet.pet_body.show()
			var pos := Vector2i(ui.position) - Vector2i(22, 23)
			var start := Vector2i((i % 3) * 440, (i / 3) * 435)
			collage.blit_rect(frame, Rect2i(pos, Vector2i(440, 435)), start)
		i += 1
	if render:
		assert(collage.save_png(destination.path_join("zzBuddy-themes.png")) == OK)
	# 按真实控件位置投递鼠标事件，覆盖标题栏拖动及缩略图点击。
	await process_frame
	_click(ui.position + Vector2(296, 25))
	await process_frame
	await process_frame
	assert(ui.page == "themes")
	_click(ui.picker.tiles.night.get_global_rect().get_center())
	assert(ui.style.current == "night")
	await _capture("theme-picker-dark")
	ui.picker.back.emit()
	ui.chat.suggestions.hide()
	ui.chat.layout_changed.emit()
	ui.chat._bubble("晚上好，小布。", true)
	ui.chat._bubble("晚上好，今天过得怎么样？")
	await _capture("theme-chat-dark")
	ui.open("settings")
	await _capture("theme-settings-dark")
	ui.open("login")
	await _capture("theme-login-dark")
	ui.open("skins")
	await _capture("theme-skins-dark")
	ui._toggle_themes()
	ui.picker.tiles.meadow.pressed.emit()
	await _capture("theme-picker")
	assert(ui.size.x == 396 and ui.size.y <= 494)
	assert(ui.picker.get_global_rect().encloses(ui.picker.tiles.lantern.get_global_rect()))
	var config := ConfigFile.new()
	config.set_value("appearance", "theme", "unknown")
	assert(config.save(path) == OK)
	assert(Themes.load_id(path) == Themes.DEFAULT)
	print("PASS six themes, selection, chat, draft and config")
	quit()

func _click(at: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	viewport.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = at
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		viewport.push_input(event, true)

func _finalize() -> void:
	if path != "" and FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

func _frame() -> Image:
	await create_timer(0.5).timeout
	await RenderingServer.frame_post_draw
	var image := viewport.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	return image

func _capture(key: String) -> void:
	if render:
		var result := await _frame()
		assert(result.save_png(destination.path_join(key + ".png")) == OK)
	else:
		await process_frame
		await process_frame
