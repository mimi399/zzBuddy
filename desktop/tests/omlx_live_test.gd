extends SceneTree

## 显式运行的本机连通测试。只发一条固定问候，不写桌宠配置或打印凭据。
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var client = root.get_node("LLMManager")
	var profile: Dictionary = client.omlx_defaults()
	if profile.is_empty():
		print("SKIP cc-omlx profile unavailable")
		quit(1)
		return
	client.provider = "omlx"
	client.api_url = profile.url
	client.model_name = profile.model if get_cmdline_model().is_empty() else get_cmdline_model()
	var pet = load("res://scenes/desktop_pet.tscn").instantiate()
	root.add_child(pet)
	pet.ui.open("settings")
	await pet.ui._show_models()
	var models: Array = pet.ui._model_list.get_children()
	var match_button: Button
	for item in models:
		if item.text == client.model_name:
			match_button = item
	if not match_button:
		_failed("Selected model unavailable")
		return
	match_button.pressed.emit()
	if pet.ui.page != "settings" or pet.ui._model.text != client.model_name:
		_failed("Failed to select model")
		return
	print("PASS Mac model picker ", models.size())
	client.clear_history()
	client.response_received.connect(_received)
	client.error_occurred.connect(_failed)
	print("Testing ", client.model_name)
	client.chat("你好，请用一句中文打招呼，回复 JSON，包含 text、emotion、action 三个字段。", "/no_think\n你是桌宠小布。只用指定的 JSON 对象回答。")

func get_cmdline_model() -> String:
	var args := OS.get_cmdline_user_args()
	return args[0] if not args.is_empty() else ""

func _received(reply: Dictionary) -> void:
	if str(reply.get("text", "")).strip_edges() in ["", "..."]:
		_failed("Empty reply")
		return
	print("PASS real cc-omlx chat ", str(reply.get("text", "")).length(), " chars, ", reply.keys())
	quit()

func _failed(error: String) -> void:
	print("FAIL real cc-omlx chat ", error)
	quit(1)
