extends SceneTree

## 用临时用户目录验证装扮页。显式启用才允许保存及移除测试副本。
var viewport := SubViewport.new()
var pet
var ui
var wardrobe
var skins
var preview := OS.get_environment("ZZBUDDY_PREVIEW")
var source: String

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var temp := OS.get_environment("TEMP").replace("\\", "/").simplify_path().trim_suffix("/")
	var data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	skins = root.get_node("SkinManager")
	if not (OS.get_environment("ZZBUDDY_TEST_SKINS") == "1" and temp.is_absolute_path() and data.to_lower().begins_with(temp.to_lower() + "/")) or FileAccess.file_exists(skins.SKINS_CONFIG_PATH) or not skins.get_custom_skins().is_empty():
		print("SKIP wardrobe test requires new temporary user directory")
		quit()
		return
	var png := Image.new()
	assert(png.load_svg_from_string(FileAccess.get_file_as_string("res://tests/fixtures/blue_penguin.svg")) == OK)
	source = data.path_join("蓝莓企鹅.png")
	assert(not FileAccess.file_exists(source))
	assert(png.save_png(source) == OK)
	viewport.size = Vector2i(646, 558)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	var bg := ColorRect.new()
	bg.size = Vector2(960, 840)
	bg.color = Color("#dcebe4")
	viewport.add_child(bg)
	_install(Vector2(528, 455))
	ui.open("chat")
	root.files_dropped.emit(PackedStringArray([source]))
	assert(ui.page == "chat" and not pet._sprite.visible)
	await _settle()
	_click(ui._tabs.skins.get_global_rect().get_center())
	await _capture("wardrobe-upload")
	assert(ui.page == "skins" and wardrobe._upload.visible and not wardrobe._remove.visible)
	assert(wardrobe._dialog.use_native_dialog and wardrobe._dialog.file_selected.is_connected(wardrobe.prepare))
	root.files_dropped.emit(PackedStringArray([source, source]))
	assert("一张" in wardrobe._hint.text)
	root.files_dropped.emit(PackedStringArray([source + ".txt"]))
	assert(ui.page == "skins" and "PNG" in wardrobe._hint.text)
	wardrobe._dialog.file_selected.emit(source)
	assert(ui.page == "skin_edit" and pet._sprite.visible and not pet.art.visible)
	assert(wardrobe._name.text == "蓝莓企鹅" and skins.get_custom_skins().is_empty())
	await _capture("wardrobe-try")
	wardrobe._name.text = "  "
	_click(wardrobe._apply.get_global_rect().get_center())
	assert(ui.page == "skin_edit" and "名字" in wardrobe._notice.text)
	ui.hide_window()
	assert(pet.art.visible and not pet._sprite.visible and skins.get_custom_skins().is_empty())
	ui.open("skins")
	root.files_dropped.emit(PackedStringArray([source]))
	wardrobe._name.text = "  蓝莓企鹅  "
	ui.open("themes")
	ui.picker.tiles.night.pressed.emit()
	ui.picker.back.emit()
	assert(ui.page == "skin_edit" and wardrobe._name.text == "  蓝莓企鹅  ")
	wardrobe._name.text = "蓝莓企鹅"
	await _capture("wardrobe-night")
	_click(wardrobe._apply.get_global_rect().get_center())
	await _capture("wardrobe-applied")
	var id: String = skins.current_skin_id
	assert(ui.page == "skins" and wardrobe._remove.visible and skins.get_current_skin().name == "蓝莓企鹅")
	assert(pet._sprite.visible and skins.get_custom_skins().size() == 1)
	# 重新创建管理器读取磁盘，验证重启后的选择和贴图。
	var fresh = load("res://scripts/pet/skin_manager.gd").new()
	root.add_child(fresh)
	assert(fresh.current_skin_id == id and fresh.load_skin_texture(id) != null)
	fresh.free()
	_click(wardrobe.grid.get_child(1).get_global_rect().get_center())
	assert(pet.art.visible and not wardrobe._remove.visible)
	wardrobe._dialog.file_selected.emit(source)
	assert(wardrobe._name.text == "蓝莓企鹅" and not wardrobe._name.editable)
	wardrobe._apply.pressed.emit()
	assert(skins.current_skin_id == id and skins.get_custom_skins().size() == 1)
	pet.free()
	viewport.size = Vector2i(3840, 2160)
	_install(Vector2(751, 658))
	viewport.size = Vector2i(920, 794)
	ui.open("skins")
	assert(pet._sprite.visible and not pet.art.visible)
	await _capture("zzBuddy-wardrobe")
	_click(wardrobe._remove.get_global_rect().get_center())
	await _capture("wardrobe-remove")
	assert(ui.page == "skin_edit" and skins.current_skin_id == id)
	ui.open("skins")
	assert(skins.current_skin_id == id)
	wardrobe._remove.pressed.emit()
	wardrobe._apply.pressed.emit()
	assert(pet.art.visible and skins.get_custom_skins().is_empty() and FileAccess.file_exists(source))
	root.files_dropped.emit(PackedStringArray([source]))
	await _capture("zzBuddy-try-skin")
	ui.open("work")
	assert(pet.art.visible and wardrobe._picture.texture == null)
	assert(DirAccess.remove_absolute(source) == OK)
	assert(DirAccess.remove_absolute(ProjectSettings.globalize_path(skins.SKINS_CONFIG_PATH)) == OK)
	print("PASS wardrobe import, drop, preview, cancel, save, restore, duplicates, removal and high DPI")
	quit()

func _install(position: Vector2) -> void:
	pet = load("res://scenes/desktop_pet.tscn").instantiate()
	pet.get_node("ChatUI/Panel").appearance_path = "user://skin-test-theme.cfg"
	viewport.add_child(pet)
	pet.pet_body.position = position
	pet.art.set_static_preview(true)
	ui = pet.ui
	wardrobe = ui.wardrobe

func _settle() -> void:
	await create_timer(0.64).timeout

func _capture(key: String) -> void:
	await _settle()
	print(key, " panel ", ui.size, " minimum ", ui._pages[ui.page].get_combined_minimum_size())
	assert(ui.size.x == pet._style.px(396) and ui.size.y <= pet._style.px(495))
	assert(Rect2(Vector2.ZERO, viewport.size).encloses(ui.get_rect()))
	if not preview.is_empty() and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var image := viewport.get_texture().get_image()
		assert(image.save_png(preview.path_join(key + ".png")) == OK)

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
