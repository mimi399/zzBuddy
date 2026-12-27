extends SceneTree

## --fixed-fps 30 --script res://tests/motion_test.gd
## ZZBUDDY_FRAMES 指向现有目录时渲染演示帧，聊天内容用固定样本，不请求服务。
var pet
var dest := OS.get_environment("ZZBUDDY_FRAMES")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage := SubViewport.new()
	stage.size = Vector2i(3840, 2160)
	stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(stage)
	var bg := ColorRect.new()
	bg.color = Color("#dcebe4")
	bg.size = Vector2(920, 794)
	stage.add_child(bg)
	pet = load("res://scenes/desktop_pet.tscn").instantiate()
	pet.get_node("ChatUI/Panel").work.now_provider = func(): return Time.get_datetime_dict_from_datetime_string("2026-06-16T15:23:17", false)
	stage.add_child(pet)
	stage.size = Vector2i(920, 794)
	pet.pet_body.position = Vector2(460, 473)
	pet._reposition()
	pet._paused = true
	for i in 300:
		match i:
			40: _press(true)
			76:
				_press(false)
				assert(not pet.ui.visible and not pet.art._dragging)
			99:
				_press(true)
				_press(false)
				assert(pet.ui.page == "chat" and pet.effects.is_processing())
			144:
				var chat = pet.ui.chat
				chat.suggestions.hide()
				chat.layout_changed.emit()
				chat._bubble("小布，今天有什么好玩的？", true)
				chat._pending = chat._bubble("小布正在想…")
				chat._pending.custom_minimum_size.x = pet._style.px(245)
				chat._set_busy(true)
				assert(pet.art._thinking)
			192:
				pet.ui.chat._on_response({"text": "我刚学会了一个新动作，跳给你看！", "emotion": "excited", "action": "jump"})
				assert(not pet.art._thinking)
			232:
				pet.ui._tabs.skins.pressed.emit()
			276:
				assert(pet.ui.page == "skins" and not pet.effects.is_processing())
				for tile in pet.ui.wardrobe.grid.get_children():
					assert(is_equal_approx(tile.modulate.a, 1.0) and tile.scale.is_equal_approx(Vector2.ONE))
		if i > 40 and i <= 75:
			var t := smoothstep(40, 75, i)
			var move := InputEventMouseMotion.new()
			move.position = Vector2(460, 473).lerp(Vector2(751, 658), t) - Vector2(0, 104 * sin(PI * t))
			pet._input(move)
		await process_frame
		if not dest.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var image := stage.get_texture().get_image()
			assert(image.save_png(dest.path_join("%04d.png" % i)) == OK)
	print("PASS motion, drag, chat, jump and wardrobe")
	quit()

func _press(down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = pet.pet_body.position
	event.pressed = down
	pet._input(event)
