extends SceneTree

## godot --headless --path desktop --script res://tests/network_test.gd
## 独立客户端仅连接本地临时端口，不修改真实账号配置。
var _server := TCPServer.new()
var _client
var _result: Dictionary = {}
var _omlx_test_profile := ""


func _initialize() -> void:
	_run.call_deferred()


func _finalize() -> void:
	# 超时退出时也只移除本次测试成功创建的文件。
	if not _omlx_test_profile.is_empty():
		DirAccess.remove_absolute(_omlx_test_profile)


func _run() -> void:
	create_timer(8).timeout.connect(func():
		push_error("网络测试超时")
		quit(1)
	)
	_client = load("res://scripts/network/network_manager.gd").new()
	root.add_child(_client)
	assert(_client.set_server_base("wss://Example.org/app/ws/"))
	assert(_client.get_server_display() == "https://example.org/app")
	assert(_client.set_server_base(_client.get_server_display()))
	assert(_client.api_base_url == "https://example.org/app/api")
	assert(_client.server_url == "wss://example.org/app/ws")
	for invalid in ["", "https://", "localhost:70000", "http://a@b", "host/api?token=0"]:
		assert(not _client.set_server_base(invalid))
		assert(_client.server_url == "wss://example.org/app/ws")

	assert(_server.listen(0, "127.0.0.1") == OK)
	var address := "127.0.0.1:%d" % _server.get_local_port()
	assert(_client.set_server_base(address + "/api"))
	_client.login("a@example.org", " 123456 ", _on_response)
	var request := await _http_reply({"message": "login endpoint"})
	assert(request.begins_with("POST /api/auth/login "))
	assert(JSON.parse_string(request.get_slice("\r\n\r\n", 1)).password == " 123456 ")
	assert(not _result.success and _client.auth_token.is_empty())

	var session := {"token": "test-token", "user": {"id": "u1", "username": "abc", "email": "a@example.org"}}
	_client.login("a@example.org", "123456", _on_response)
	await _http_reply(session)
	assert(_client.auth_token == "test-token")
	_client.get_pet(_on_response)
	request = await _http_reply({"name": "Pet"})
	assert(request.begins_with("GET /api/pet "))
	assert(request.contains("Authorization: Bearer test-token"))

	# 检查实际出站握手，并在连接尚未完成时主动取消。
	_client.connect_to_server()
	var pending := await _accept()
	var handshake := await _read_request(pending)
	assert(handshake.begins_with("GET /ws "))
	assert(handshake.contains("Authorization: Bearer test-token"))
	assert(not handshake.to_lower().contains("\r\norigin:"))
	_client.disconnect_from_server()
	assert(_client._retry_timer.is_stopped() and not _client.is_processing())
	pending.disconnect_from_host()

	_client.connect_to_server()
	var ws := WebSocketPeer.new()
	assert(ws.accept_stream(await _accept()) == OK)
	while not _client.is_connected_to_server():
		ws.poll()
		await process_frame
	assert(ws.get_requested_url().ends_with("/ws"))
	_client.join_room("room1", "password")
	request = await _http_reply({"message": "Joined room successfully"}, false)
	assert(request.begins_with("POST /api/rooms/room1/join "))
	while ws.get_available_packet_count() == 0:
		ws.poll()
		await process_frame
	var join = JSON.parse_string(ws.get_packet().get_string_from_utf8())
	assert(join == {"type": "room:join", "payload": {"room_id": "room1"}})
	_client._handle_room_join({"user_id": "u2", "room_id": "other"})
	assert(_client.current_room_id.is_empty())
	_client._handle_room_join({"user_id": "u1", "room_id": "room1"})
	assert(_client.current_room_id == "room1")
	ws.close()
	while _client.is_connected_to_server():
		ws.poll()
		await process_frame
	assert(not _client._retry_timer.is_stopped())
	_client.login("a@example.org", "123456", _on_response)
	assert(_client.set_server_base("localhost:3001"))
	await _http_reply(session)
	assert(not _result.success and _client.auth_token.is_empty())
	assert(_client._retry_timer.is_stopped() and not _client.is_processing())
	_client.set_auth_token("expired", "u1", "abc", 1)
	_client.connect_to_server()
	assert(_client.auth_token.is_empty() and not _client.is_processing())

	var model = root.get_node("LLMManager")
	await _test_omlx(model, "http://" + address)
	var previous_provider: String = model.provider
	model.provider = "ollama"

	# 触发真实面板的连接通知和连续消息，检查节点路径与标签复用。
	var pet = load("res://scenes/desktop_pet.tscn").instantiate()
	root.add_child(pet)
	model.api_url = "http://" + address
	model.system_prompt = "Test"
	model.model_name = "test"
	pet.ui.open("chat")
	var chat = pet.ui.chat
	chat.submit("hello")
	assert(model.is_busy and not chat.input.editable)
	await _chat_response({"message": null})
	assert(chat.recovery.visible and chat.input.editable)
	assert(model.conversation_history.is_empty())
	chat.recovery.get_child(0).pressed.emit()
	var retry := await _chat_response({"message": {"content": "Hello!"}})
	assert(retry.begins_with("POST /api/chat "))
	assert(JSON.parse_string(retry.get_slice("\r\n\r\n", 1)).messages.size() == 2)
	assert(chat._pending.text == "Hello!" and model.conversation_history.size() == 2)
	chat.submit("cancel")
	chat.send.pressed.emit()
	assert(not model.is_busy and chat.input.editable)
	assert(model.conversation_history.size() == 2)
	model.provider = previous_provider
	_server.stop()

	var plaza = pet.ui.social
	plaza._on_network_connected()
	assert(plaza._online_connect_button.text == "断开")
	plaza._on_plaza_pet_joined({"user_id": "u2", "pet_id": "p2", "name": "Lily", "skin_id": "cat"})
	plaza._on_plaza_pet_joined({"user_id": "u3", "pet_id": "p3", "skin_id": "custom_unknown"})
	assert(plaza._other_pets.u2.skin == "cat")
	assert(plaza._other_pets.u3.skin == "fox_orange")
	assert(plaza._pet_row.get_child_count() == 3)
	plaza._on_plaza_pet_left("u2", "p2")
	assert(plaza._other_pets.size() == 1)
	for i in 100:
		plaza._on_plaza_chat("a", "p", str(i))
	assert(plaza._online_history.get_child_count() == 50)
	assert(plaza._online_history.get_child(0).text.ends_with(": 50"))
	assert(plaza._online_history.get_child(-1).text.ends_with(": 99"))
	plaza._on_network_disconnected()
	assert(plaza._online_connect_button.text == "连接")
	plaza._clear_online_history()
	assert(plaza._online_history.get_child_count() == 0)
	var auth_panel = load("res://scripts/ui/web_auth_panel.gd").new()
	root.add_child(auth_panel)
	auth_panel._server_url_field.text = "https://"
	assert(not auth_panel._prepare_request())
	assert(not auth_panel._login_button.disabled)
	var skins = root.get_node("SkinManager")
	assert(skins._valid_custom_paths({"id": "abc", "image_path": "user://skins/custom/abc.png"}))
	assert(not skins._valid_custom_paths({"id": "../abc"}))
	assert(not skins._valid_custom_paths({"id": "abc", "image_path": "user://config.json"}))
	assert(not skins._valid_custom_paths({"id": "abc", "image_path": "user://skins/custom/other.png"}))
	pet.ui.open("skins")
	pet._update_passthrough()
	assert(pet._last_region == pet.ui.get_rect() and pet._last_region.has_area())
	pet.ui.hide_window()
	await process_frame
	pet._update_passthrough()
	assert(not pet._last_region.has_area())
	print("PASS desktop network and plaza")
	quit()


func _test_omlx(model, base_url: String) -> void:
	# 两个地址都绑定本机临时端口，避免测试失败时向外部发送请求。
	var other := TCPServer.new()
	assert(other.listen(0, "127.0.0.1") == OK)
	var temp := OS.get_environment("TEMP")
	assert(temp.is_absolute_path())
	var path := temp.path_join("zzbuddy-omlx-%d-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec(), randi()])
	assert(not FileAccess.file_exists(path))
	var file := FileAccess.open(path, FileAccess.WRITE)
	assert(file != null)
	_omlx_test_profile = path
	var saved := file.store_string(JSON.stringify({"env": {
		"ANTHROPIC_BASE_URL": base_url,
		"ANTHROPIC_AUTH_TOKEN": "fake-test-key",
	}}))
	file.close()
	assert(saved)

	var original := {
		"provider": model.provider, "omlx_profile_path": model.omlx_profile_path,
		"api_url": model.api_url, "model_name": model.model_name,
		"system_prompt": model.system_prompt, "conversation_history": model.conversation_history,
	}
	model.omlx_profile_path = path
	model.api_url = base_url
	model.model_name = "Qwen-Test"
	model.system_prompt = "Test"
	model.conversation_history = []
	model.provider = "omlx"
	var responses: Array[Dictionary] = []
	var errors: Array[String] = []
	var on_reply := func(reply: Dictionary): responses.append(reply)
	var on_error := func(message: String): errors.append(message)
	model.response_received.connect(on_reply)
	model.error_occurred.connect(on_error)

	var expected := {"text": "Hi!", "emotion": "happy", "action": "jump"}
	model.chat("hello")
	var request := ""
	if model.is_busy:
		request = await _chat_response({"choices": [{"message": {
			"role": "assistant", "content": JSON.stringify(expected),
		}}]})
	var first_ok := errors.is_empty() and responses.size() == 1 and responses[0] == expected

	model.api_url = "http://127.0.0.1:%d" % other.get_local_port()
	model.chat("must not send")
	# 在下一帧之前就要报错，不能等 HTTP 请求失败。
	var rejected: bool = not model.is_busy and errors.size() == 1 and not errors[0].is_empty()
	await process_frame
	await process_frame
	var no_request := not other.is_connection_available() and not _server.is_connection_available()
	other.stop()
	if model.is_busy:
		model.cancel()
	model.response_received.disconnect(on_reply)
	model.error_occurred.disconnect(on_error)
	for key in original:
		model.set(key, original[key])
	var removed := DirAccess.remove_absolute(path)
	if removed == OK:
		_omlx_test_profile = ""

	assert(removed == OK)
	assert(request.begins_with("POST /v1/chat/completions "))
	assert(request.get_slice("\r\n\r\n", 0).split("\r\n").has("Authorization: Bearer fake-test-key"))
	var body := request.get_slice("\r\n\r\n", 1)
	assert(not body.contains("fake-test-key"))
	var payload = JSON.parse_string(body)
	assert(payload.model == "Qwen-Test" and payload.messages.back().content == "hello")
	assert(first_ok)
	assert(rejected and no_request)
	print("PASS desktop cc-omlx")


func _on_response(_code: int, data: Dictionary) -> void:
	_result = data


func _chat_response(data: Dictionary) -> String:
	var peer := await _accept()
	var request := await _read_request(peer)
	var body := JSON.stringify(data)
	peer.put_data(("HTTP/1.1 200 OK\r\nContent-Length: %d\r\n\r\n%s" % [body.length(), body]).to_utf8_buffer())
	while root.get_node("LLMManager").is_busy:
		await process_frame
	return request


func _accept() -> StreamPeerTCP:
	while not _server.is_connection_available():
		await process_frame
	return _server.take_connection()


func _read_request(peer: StreamPeerTCP) -> String:
	var request := ""
	while true:
		peer.poll()
		if peer.get_available_bytes() > 0:
			request += peer.get_string(peer.get_available_bytes())
			if request.contains("\r\n\r\n"):
				var length := 0
				if request.to_lower().contains("content-length:"):
					length = request.to_lower().get_slice("content-length:", 1).get_slice("\r\n", 0).to_int()
				if request.get_slice("\r\n\r\n", 1).length() == length:
					break
		await process_frame
	return request


func _http_reply(data: Dictionary, wait_for_callback := true) -> String:
	_result = {}
	var peer := await _accept()
	var request := await _read_request(peer)
	var body := JSON.stringify({"success": true, "data": data})
	peer.put_data(("HTTP/1.1 200 OK\r\nContent-Length: %d\r\n\r\n%s" % [body.length(), body]).to_utf8_buffer())
	while wait_for_callback and _result.is_empty():
		await process_frame
	return request
