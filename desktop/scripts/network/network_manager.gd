extends Node
## NetworkManager - Handles all network communication with zzBuddy server
##
## This autoload manages WebSocket connections, REST API calls,
## and provides signals for network events.

# Signals
signal connected()
signal disconnected()
signal connection_error(error: String)
signal message_received(msg_type: String, payload: Dictionary)
signal auth_cleared()

# Plaza signals
signal plaza_joined(pet_data: Dictionary)
signal plaza_left()
signal plaza_chat(user_id: String, pet_id: String, content: String)
signal plaza_pet_joined(pet_data: Dictionary)
signal plaza_pet_left(user_id: String, pet_id: String)
signal plaza_pet_update(pet_id: String, data: Dictionary)
signal plaza_pet_action(pet_id: String, action: String, target_id: String, data: Dictionary)

# Room signals
signal room_joined(room_id: String)
signal room_left(room_id: String)
signal room_chat(room_id: String, user_id: String, content: String)
signal room_user_joined(room_id: String, user_id: String)
signal room_user_left(room_id: String, user_id: String)

# Friend signals
signal friend_request_received(from_user: Dictionary)
signal friend_online(user_id: String, status: String)

# Private chat signals
signal private_chat(from_user_id: String, content: String)

# Error signal
signal server_error(error_message: String)

# Configuration
@export var server_url: String = "ws://localhost:3001/ws"
@export var api_base_url: String = "http://localhost:3001/api"
@export var auto_reconnect: bool = true
@export var reconnect_delay: float = 3.0

# State
var _ws: WebSocketPeer
var _is_connected: bool = false
var _is_connecting: bool = false
var _retry_timer := Timer.new()
var _reconnect_attempts: int = 0
var _max_reconnect_attempts: int = 5
var _session_id := 0
var _connect_elapsed := 0.0

# Auth state
var auth_token: String = ""
var expires_at: int = 0
var user_id: String = ""
var username: String = ""

# Current location
var current_room_id: String = ""
var is_in_plaza: bool = false


func _ready() -> void:
	set_process(false)
	_retry_timer.one_shot = true
	_retry_timer.timeout.connect(func():
		if auto_reconnect:
			connect_to_server()
	)
	add_child(_retry_timer)


## Normalize a user-entered server address (e.g. "localhost:3001") and update
## both the WebSocket URL and REST API base URL consistently.
func set_server_base(raw_url: String) -> bool:
	var raw := raw_url.strip_edges()
	var regex := RegEx.create_from_string(r"(?i)^(?:(https?|wss?)://)?(\[[0-9a-f:]+\]|[a-z0-9._-]+)(?::([0-9]{1,5}))?(/[^\s?#\\]*)?$")
	var parts := regex.search(raw)
	if parts == null:
		return false
	var port := parts.get_string(3)
	if not port.is_empty() and (port.to_int() < 1 or port.to_int() > 65535):
		return false

	var secure := parts.get_string(1).to_lower() in ["https", "wss"]
	var base := parts.get_string(2).to_lower()
	if not port.is_empty():
		base += ":" + port
	base += parts.get_string(4)
	while base.ends_with("/"):
		base = base.left(base.length() - 1)
	while base.ends_with("/ws") or base.ends_with("/api"):
		if base.ends_with("/ws"):
			base = base.left(base.length() - 3)
		else:
			base = base.left(base.length() - 4)
		while base.ends_with("/"):
			base = base.left(base.length() - 1)
	var api_url := ("https://" if secure else "http://") + base + "/api"
	if api_url != api_base_url:
		# 切换服务器时使旧请求和重连失效，旧令牌只能用于原服务器。
		clear_auth()
	server_url = ("wss://" if secure else "ws://") + base + "/ws"
	api_base_url = api_url
	return true


## 保留 HTTPS 协议，防止再次提交地址时降级为明文连接。
func get_server_display() -> String:
	return api_base_url.trim_suffix("/api").trim_prefix("http://")


func _process(delta: float) -> void:
	if _ws == null:
		return

	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_CONNECTING:
		_connect_elapsed += delta
		if _connect_elapsed >= 15.0:
			_ws.close()
			_handle_disconnect()
	elif state == WebSocketPeer.STATE_OPEN:
		if not _is_connected:
			_handle_server_connected({})
		_poll_websocket()
	elif state == WebSocketPeer.STATE_CLOSED:
		if _is_connected or _is_connecting:
			_handle_disconnect()


func _poll_websocket() -> void:
	while _is_connected and _ws.get_available_packet_count() > 0:
		var packet = _ws.get_packet()
		var text = packet.get_string_from_utf8()
		_handle_message(text)


## Connect to the server
func connect_to_server(url: String = "") -> void:
	if url != "" and not set_server_base(url):
		connection_error.emit("服务器地址无效")
		return
	if auth_token.is_empty():
		connection_error.emit("请先登录")
		return
	if expires_at > 0 and expires_at <= Time.get_unix_time_from_system():
		clear_auth()
		connection_error.emit("登录已过期，请重新登录")
		return

	if _is_connected or _is_connecting:
		return

	_retry_timer.stop()
	_is_connecting = true
	_connect_elapsed = 0.0
	_ws = WebSocketPeer.new()
	_ws.handshake_headers = PackedStringArray(["Authorization: Bearer " + auth_token])
	if _ws.connect_to_url(server_url) == OK:
		set_process(true)
	else:
		_handle_disconnect()


## Disconnect from the server
func disconnect_from_server() -> void:
	_retry_timer.stop()
	_reconnect_attempts = 0
	set_process(false)
	var was_active := _is_connected or _is_connecting
	_is_connected = false
	_is_connecting = false
	is_in_plaza = false
	current_room_id = ""
	if _ws != null and (_ws.get_ready_state() == WebSocketPeer.STATE_OPEN or _ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING):
		_ws.close(1000, "Client disconnect")
	_ws = null
	if was_active:
		disconnected.emit()


## Check if connected to server
func is_connected_to_server() -> bool:
	return _is_connected


## Set authentication token
func set_auth_token(token: String, uid: String, name: String, expiration: int = 0) -> void:
	if auth_token != token or user_id != uid:
		disconnect_from_server()
		_session_id += 1
	auth_token = token
	expires_at = expiration
	user_id = uid
	username = name


## Clear authentication
func clear_auth() -> void:
	var had_session := not auth_token.is_empty()
	_session_id += 1
	disconnect_from_server()
	auth_token = ""
	expires_at = 0
	user_id = ""
	username = ""
	if had_session:
		auth_cleared.emit()


# =============================================================================
# WebSocket Message Handling
# =============================================================================

func _handle_message(text: String) -> void:
	var json = JSON.new()
	var err = json.parse(text)

	if err != OK or not (json.get_data() is Dictionary):
		push_error("Failed to parse message: " + text)
		return

	var data: Dictionary = json.get_data()
	var msg_type = data.get("type", "")
	var payload = data.get("payload", {})
	if not (payload is Dictionary):
		payload = {}

	message_received.emit(msg_type, payload)

	match msg_type:
		# Plaza messages
		"plaza:join":
			_handle_plaza_join(payload)
		"plaza:leave":
			_handle_plaza_leave(payload)
		"plaza:chat":
			_handle_plaza_chat(payload)
		"plaza:interact":
			_handle_plaza_interact(payload)
		"pet:update":
			_handle_pet_update(payload)
		"pet:action":
			_handle_pet_action(payload)

		# Room messages
		"room:join":
			_handle_room_join(payload)
		"room:leave":
			_handle_room_leave(payload)
		"room:chat":
			_handle_room_chat(payload)

		# Private chat
		"private:chat":
			_handle_private_chat(payload)

		# Friend messages
		"friend:request":
			_handle_friend_request(payload)
		"friend:online":
			_handle_friend_online(payload)

		# Error
		"error":
			_handle_error(payload)

		# Connection established
		"connected":
			_handle_server_connected(payload)

		_:
			push_warning("Unknown message type: " + msg_type)


func _handle_server_connected(_payload: Dictionary) -> void:
	if _is_connected:
		return
	_is_connected = true
	_is_connecting = false
	_reconnect_attempts = 0
	connected.emit()


func _handle_disconnect() -> void:
	set_process(false)
	_ws = null
	var was_connected := _is_connected
	_is_connected = false
	_is_connecting = false
	is_in_plaza = false
	current_room_id = ""
	_try_reconnect()
	if was_connected:
		disconnected.emit()
	else:
		connection_error.emit("Failed to connect to server")


func _try_reconnect() -> void:
	if not auto_reconnect or auth_token.is_empty() or not _retry_timer.is_stopped():
		return
	if _reconnect_attempts >= _max_reconnect_attempts:
		connection_error.emit("Max reconnect attempts reached")
		return

	_reconnect_attempts += 1
	_retry_timer.start(reconnect_delay)


# =============================================================================
# WebSocket Sending
# =============================================================================

func send_message(type: String, payload: Dictionary = {}) -> void:
	if not _is_connected:
		push_warning("Cannot send message: not connected")
		return

	var msg = {
		"type": type,
		"payload": payload
	}
	var text = JSON.stringify(msg)
	_ws.send_text(text)


# =============================================================================
# Plaza Functions
# =============================================================================

## Join the plaza with your pet
func join_plaza(pet_data: Dictionary) -> void:
	if not _is_connected:
		return
	is_in_plaza = true
	send_message("plaza:join", pet_data)


## Leave the plaza
func leave_plaza() -> void:
	send_message("plaza:leave", {})
	is_in_plaza = false


## Send a chat message in the plaza
func send_plaza_chat(content: String) -> void:
	send_message("plaza:chat", {"content": content})


## Send a pet interaction in the plaza
func send_plaza_interact(action: String, target_pet_id: String = "", data: Dictionary = {}) -> void:
	var payload = {
		"action": action,
		"target_id": target_pet_id,
		"data": data
	}
	send_message("plaza:interact", payload)


## Update pet position/status in plaza
func update_pet_in_plaza(position_x: float, position_y: float, status: String = "idle") -> void:
	send_message("pet:update", {
		"position_x": position_x,
		"position_y": position_y,
		"status": status
	})


## Send a pet action
func send_pet_action(action: String, target_id: String = "", data: Dictionary = {}) -> void:
	var payload = {
		"action": action,
		"target_id": target_id,
		"data": data
	}
	send_message("pet:action", payload)


# =============================================================================
# Room Functions
# =============================================================================

## 由 REST 校验密码和成员资格，WebSocket 只负责订阅。
func join_room(room_id: String, password: String = "") -> void:
	if not _is_connected or room_id.is_empty():
		server_error.emit("请连接服务器并选择房间")
		return
	var socket := _ws
	api_join_room(room_id, password, func(code: int, data: Dictionary):
		if socket != _ws or not _is_connected:
			return
		if code == 200 and data.get("success", false):
			send_message("room:join", {"room_id": room_id})
		else:
			server_error.emit(data.get("error", "加入房间失败"))
	)


## 取消当前订阅。退出成员关系另用 api_leave_room。
func leave_room() -> void:
	if current_room_id != "":
		var room_id := current_room_id
		send_message("room:leave", {"room_id": room_id})
		current_room_id = ""
		room_left.emit(room_id)


## Send a chat message in the room
func send_room_chat(content: String) -> void:
	if current_room_id == "":
		push_warning("Not in a room")
		return
	send_message("room:chat", {"content": content})


# =============================================================================
# Private Chat Functions
# =============================================================================

## Send a private message
func send_private_chat(target_user_id: String, content: String) -> void:
	send_message("private:chat", {
		"target_user_id": target_user_id,
		"content": content
	})


# =============================================================================
# REST API Functions
# =============================================================================

func api_get(endpoint: String, callback: Callable = Callable(), timeout: float = 30.0) -> void:
	_api_request(HTTPClient.METHOD_GET, endpoint, "", callback, timeout)


func api_post(endpoint: String, body: Dictionary = {}, callback: Callable = Callable(), timeout: float = 30.0) -> void:
	_api_request(HTTPClient.METHOD_POST, endpoint, JSON.stringify(body), callback, timeout)


func api_put(endpoint: String, body: Dictionary = {}, callback: Callable = Callable(), timeout: float = 30.0) -> void:
	_api_request(HTTPClient.METHOD_PUT, endpoint, JSON.stringify(body), callback, timeout)


func api_delete(endpoint: String, callback: Callable = Callable(), timeout: float = 30.0) -> void:
	_api_request(HTTPClient.METHOD_DELETE, endpoint, "", callback, timeout)


func _api_request(method: HTTPClient.Method, endpoint: String, body: String, callback: Callable, timeout: float) -> void:
	var session := _session_id
	var http := HTTPRequest.new()
	http.timeout = timeout
	http.max_redirects = 0
	http.body_size_limit = 4 * 1024 * 1024
	add_child(http)
	var headers := PackedStringArray(["Content-Type: application/json"])
	var authenticated := not auth_token.is_empty() and endpoint not in ["/auth/login", "/auth/register"]
	if authenticated:
		headers.append("Authorization: Bearer " + auth_token)

	var err := http.request(api_base_url + endpoint, headers, method, body)
	var code := 0
	var data := {"success": false, "error": "无法连接服务器"}
	if err == OK:
		var response: Array = await http.request_completed
		if response[0] == HTTPRequest.RESULT_SUCCESS:
			code = response[1]
			var json := JSON.new()
			if json.parse(response[3].get_string_from_utf8()) == OK and json.data is Dictionary:
				data = json.data
			else:
				data.error = "服务器响应格式错误 (HTTP %d)" % code
	http.queue_free()

	# 不能让旧会话的延迟响应覆盖新用户的令牌或宠物数据。
	if endpoint != "/auth/logout":
		if session != _session_id:
			code = 0
			data = {"success": false, "error": "请求已取消"}
		elif authenticated and code == 401:
			clear_auth()
	if callback.is_valid():
		callback.call(code, data)


# =============================================================================
# Auth API Functions
# =============================================================================

## Register a new user
func register(username: String, email: String, password: String, callback: Callable = Callable()) -> void:
	api_post("/auth/register", {
		"username": username,
		"email": email,
		"password": password
	}, callback)


## Login and get auth token
func login(email: String, password: String, callback: Callable = Callable()) -> void:
	_session_id += 1
	api_post("/auth/login", {
		"email": email,
		"password": password
	}, func(code: int, data: Dictionary):
		if code == 200 and data.get("success", false):
			var token_data = data.get("data", {})
			var token = token_data.get("token") if token_data is Dictionary else null
			var user = token_data.get("user") if token_data is Dictionary else null
			if token is String and not token.is_empty() and not token.contains("\n") and not token.contains("\r") \
					and user is Dictionary and user.get("id") is String and not user.id.is_empty() \
					and user.get("username") is String and user.get("email") is String:
				var expiration = token_data.get("expires_at", 0)
				set_auth_token(token, user.id, user.username, int(expiration) if expiration is float or expiration is int else 0)
			else:
				data = {"success": false, "error": "服务器未返回有效的登录信息"}
		if callback.is_valid():
			callback.call(code, data)
	)


## Logout
func logout(callback: Callable = Callable()) -> void:
	api_post("/auth/logout", {}, callback)
	clear_auth()


# =============================================================================
# Pet API Functions
# =============================================================================

## Get current user's pet
func get_pet(callback: Callable = Callable()) -> void:
	api_get("/pet", callback)


## Update pet data
func update_pet(pet_data: Dictionary, callback: Callable = Callable()) -> void:
	api_put("/pet", pet_data, callback)


## Sync pet data to server
func sync_pet(pet_data: Dictionary, callback: Callable = Callable()) -> void:
	api_post("/pet/sync", {"pet": pet_data}, callback)


# =============================================================================
# Friend API Functions
# =============================================================================

## Get friends list
func get_friends(callback: Callable = Callable()) -> void:
	api_get("/friends", callback)


## Send friend request
func send_friend_request(target_username: String, callback: Callable = Callable()) -> void:
	api_post("/friends/request", {"target_username": target_username}, callback)


## Accept friend request
func accept_friend_request(request_id: String, callback: Callable = Callable()) -> void:
	api_post("/friends/accept/" + request_id, {}, callback)


## Remove friend
func remove_friend(friend_id: String, callback: Callable = Callable()) -> void:
	api_delete("/friends/" + friend_id, callback)


## Get pending friend requests
func get_friend_requests(callback: Callable = Callable()) -> void:
	api_get("/friends/requests", callback)


# =============================================================================
# Room API Functions
# =============================================================================

## Get public rooms
func get_rooms(callback: Callable = Callable()) -> void:
	api_get("/rooms", callback)


## Create a new room
func create_room(name: String, description: String = "", password: String = "", max_members: int = 20, is_public: bool = true, callback: Callable = Callable()) -> void:
	var body = {
		"name": name,
		"description": description,
		"max_members": max_members,
		"is_public": is_public
	}
	if password != "":
		body["password"] = password
	api_post("/rooms", body, callback)


## Get room info
func get_room(room_id: String, callback: Callable = Callable()) -> void:
	api_get("/rooms/" + room_id, callback)


## Join a room via API (also need to join via WebSocket)
func api_join_room(room_id: String, password: String = "", callback: Callable = Callable()) -> void:
	api_post("/rooms/" + room_id + "/join", {"password": password}, callback)


## Leave a room via API
func api_leave_room(room_id: String, callback: Callable = Callable()) -> void:
	api_post("/rooms/" + room_id + "/leave", {}, callback)


## Delete a room (owner only)
func delete_room(room_id: String, callback: Callable = Callable()) -> void:
	api_delete("/rooms/" + room_id, callback)


# =============================================================================
# LLM API Functions
# =============================================================================

## Chat with LLM via server
func llm_chat(messages: Array, provider: String = "", model: String = "", callback: Callable = Callable()) -> void:
	var body = {
		"messages": messages
	}
	if provider != "":
		body["provider"] = provider
	if model != "":
		body["model"] = model
	api_post("/llm/chat", body, callback, 90.0)


## Get available LLM providers
func get_llm_providers(callback: Callable = Callable()) -> void:
	api_get("/llm/providers", callback)


# =============================================================================
# Signal Handlers
# =============================================================================

func _handle_plaza_join(payload: Dictionary) -> void:
	plaza_pet_joined.emit(payload)


func _handle_plaza_leave(payload: Dictionary) -> void:
	plaza_pet_left.emit(payload.get("user_id", ""), payload.get("pet_id", ""))


func _handle_plaza_chat(payload: Dictionary) -> void:
	plaza_chat.emit(
		payload.get("user_id", ""),
		payload.get("pet_id", ""),
		payload.get("content", "")
	)


func _handle_plaza_interact(payload: Dictionary) -> void:
	plaza_pet_action.emit(
		payload.get("pet_id", ""),
		payload.get("action", ""),
		payload.get("target_id", ""),
		payload.get("data", {})
	)


func _handle_pet_update(payload: Dictionary) -> void:
	plaza_pet_update.emit(payload.get("pet_id", ""), payload)


func _handle_pet_action(payload: Dictionary) -> void:
	plaza_pet_action.emit(
		payload.get("pet_id", ""),
		payload.get("action", ""),
		payload.get("target_id", ""),
		payload.get("data", {})
	)


func _handle_room_join(payload: Dictionary) -> void:
	var room_id = payload.get("room_id", "")
	if payload.get("user_id", "") == user_id:
		current_room_id = room_id
		room_joined.emit(room_id)
	elif room_id == current_room_id:
		room_user_joined.emit(room_id, payload.get("user_id", ""))


func _handle_room_leave(payload: Dictionary) -> void:
	var room_id = payload.get("room_id", "")
	if room_id != current_room_id:
		return
	if payload.get("user_id", "") == user_id:
		current_room_id = ""
		room_left.emit(room_id)
	else:
		room_user_left.emit(room_id, payload.get("user_id", ""))


func _handle_room_chat(payload: Dictionary) -> void:
	room_chat.emit(
		payload.get("room_id", ""),
		payload.get("user_id", ""),
		payload.get("content", "")
	)


func _handle_private_chat(payload: Dictionary) -> void:
	private_chat.emit(payload.get("from_user_id", ""), payload.get("content", ""))


func _handle_friend_request(payload: Dictionary) -> void:
	friend_request_received.emit(payload)


func _handle_friend_online(payload: Dictionary) -> void:
	friend_online.emit(payload.get("user_id", ""), payload.get("status", ""))


func _handle_error(payload: Dictionary) -> void:
	server_error.emit(payload.get("error", "Unknown error"))
