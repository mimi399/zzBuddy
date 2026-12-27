extends RefCounted

## 账号和广场页共用一个会话。远端信息只在面板内以纯文本显示。
signal open_requested(page: String)

const MAX_CHAT_HISTORY = 50
const MAX_OTHER_PETS = 100
const Art = preload("res://scripts/pet/pet_art.gd")
const ERROR_MESSAGES = {
	"Invalid email or password": "邮箱或密码不正确",
	"user already exists": "用户名或邮箱已被使用",
	"Too many requests": "请求过于频繁，请稍后再试",
	"Failed to connect to server": "无法连接服务器，请检查网络或服务器地址",
	"Max reconnect attempts reached": "自动重连已停止，请手动连接",
}

var _style
var _pet_body: Node2D
var _page = ""

var _login_form: ScrollContainer
var _auth_note: Label
var _mode_button: Button
var _username: LineEdit
var _email: LineEdit
var _password: LineEdit
var _server: LineEdit
var _submit: Button
var _registering = false
var _account: VBoxContainer
var _account_name: Label
var _account_server: Label

var _guest: VBoxContainer
var _chat: VBoxContainer
var _online_status: Label
var _online_connect_button: Button
var _online_input: LineEdit
var _send_button: Button
var _scroll: ScrollContainer
var _online_history: VBoxContainer
var _other_pets = {}
var _pet_row: HBoxContainer
var _following = true
var _snapshot_version = 0


func setup(style, login: VBoxContainer, plaza: VBoxContainer, pet_body: Node2D) -> void:
	_style = style
	_pet_body = pet_body
	_build_login(login)
	_build_plaza(plaza)
	_sync_account()
	AuthManager.login_success.connect(_on_logged_in)
	AuthManager.register_success.connect(_on_registered)
	AuthManager.login_failed.connect(_on_auth_error)
	AuthManager.register_failed.connect(_on_auth_error)
	NetworkManager.connected.connect(_on_network_connected)
	NetworkManager.disconnected.connect(_on_network_disconnected)
	NetworkManager.connection_error.connect(_on_network_error)
	NetworkManager.server_error.connect(_on_server_error)
	NetworkManager.auth_cleared.connect(_on_auth_cleared)
	NetworkManager.plaza_chat.connect(_on_plaza_chat)
	NetworkManager.plaza_pet_joined.connect(_on_plaza_pet_joined)
	NetworkManager.plaza_pet_left.connect(_on_plaza_pet_left)


func _build_login(login: VBoxContainer) -> void:
	_login_form = _style.scroll(login)
	_login_form.follow_focus = true
	_login_form.visibility_changed.connect(_clear_hidden_password)
	var form = _style.column(_login_form, 10)
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top = _style.row(form)
	_auth_note = _style.label(top, "", 16, _style.INK, true)
	_auth_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auth_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_button = _style.button(top, "注册账号", "user", "soft")
	_mode_button.pressed.connect(_toggle_mode)
	_username = _form_field(form, "用户名", "3 至 50 个字符")
	_username.max_length = 50
	_email = _form_field(form, "邮箱", "your@email.com")
	_password = _form_field(form, "密码", "输入密码")
	_password.secret = true
	_server = _form_field(form, "服务器", "localhost:3001")
	_server.text = NetworkManager.get_server_display()
	_submit = _style.button(form, "登录并进入广场", "globe", "primary")
	_submit.custom_minimum_size.y = _style.px(42)
	_submit.pressed.connect(_on_auth_submit)
	_password.text_submitted.connect(_on_auth_submit)
	_server.text_submitted.connect(_on_auth_submit)
	_set_mode(false)

	_account = _style.column(login, 12)
	_account.alignment = BoxContainer.ALIGNMENT_CENTER
	_account.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_account_name = _style.label(_account, "", 18, _style.INK, true)
	_account_server = _style.label(_account, "", 14, _style.MUTED)
	for line in [_account_name, _account_server]:
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.clip_text = true
	var enter = _style.button(_account, "进入广场", "globe", "primary")
	enter.pressed.connect(_request_plaza)
	_style.button(_account, "退出账号", "logout", "ghost").pressed.connect(AuthManager.logout)


func _form_field(parent, caption: String, placeholder: String) -> LineEdit:
	var row = _style.row(parent)
	var title = _style.label(row, caption, 14, _style.MUTED)
	title.custom_minimum_size.x = _style.px(50)
	title.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var field = _style.field(row, placeholder)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return field


func _build_plaza(plaza: VBoxContainer) -> void:
	_guest = _style.column(plaza, 12)
	_guest.alignment = BoxContainer.ALIGNMENT_CENTER
	_guest.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var greeting = _style.label(_guest, "和其他桌宠打个招呼", 18, _style.INK, true)
	greeting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var hint = _style.label(_guest, "登录后就可以加入广场聊天", 14, _style.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var login_button = _style.button(_guest, "登录或注册", "user", "primary")
	login_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	login_button.custom_minimum_size = Vector2(_style.px(162), _style.px(42))
	login_button.pressed.connect(_request_login)

	_chat = _style.column(plaza, 10)
	_chat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var top = _style.row(_chat, 6)
	_online_status = _style.label(top, "未连接", 14, _style.MUTED, true)
	_online_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_online_status.clip_text = true
	_online_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_online_connect_button = _style.button(top, "连接", "", "soft")
	_online_connect_button.pressed.connect(_on_online_connect)
	var logout = _style.button(top, "退出账号", "logout", "ghost")
	logout.pressed.connect(AuthManager.logout)
	_pet_row = _style.row(_chat, 6)
	_pet_row.hide()

	_scroll = _style.scroll(_chat)
	_online_history = _style.column(_scroll, 7)
	_online_history.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.get_v_scroll_bar().changed.connect(_scroll_to_latest)
	var composer = _style.row(_chat)
	_online_input = _style.field(composer, "给广场发消息")
	_online_input.max_length = 1000
	_online_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_online_input.text_submitted.connect(_on_online_chat_submit)
	_send_button = _style.button(composer, "发送", "send", "primary")
	_send_button.pressed.connect(_on_online_chat_submit)
	_set_connected(NetworkManager.is_connected_to_server())


func on_open(page: String) -> void:
	_page = page
	if page != "login":
		_password.clear()
	if page not in ["login", "plaza"]:
		return
	_sync_account()
	if page == "plaza" and AuthManager.is_logged_in:
		if NetworkManager.is_connected_to_server():
			_join_online_plaza()
		else:
			_on_online_connect()


func _request_login() -> void:
	open_requested.emit("login")


func _request_plaza() -> void:
	open_requested.emit("plaza")


func _sync_account() -> void:
	var signed_in = AuthManager.is_logged_in
	_guest.visible = not signed_in
	_chat.visible = signed_in
	_login_form.visible = not signed_in
	_account.visible = signed_in
	_account_name.text = _safe_text(AuthManager.get_display_name(), 50, "访客") if signed_in else ""
	_account_server.text = NetworkManager.get_server_display() if signed_in else ""


func _clear_hidden_password() -> void:
	if not _login_form.is_visible_in_tree() and _password:
		_password.clear()


func _set_mode(registering: bool) -> void:
	_registering = registering
	_username.get_parent().visible = registering
	_mode_button.text = "已有账号" if registering else "注册账号"
	_submit.text = "注册并进入广场" if registering else "登录并进入广场"
	_password.placeholder_text = "至少 6 个字符" if registering else "输入密码"
	_auth_note.text = "创建新账号" if registering else "欢迎回来"
	_auth_note.theme_type_variation = _style.INK


func _toggle_mode() -> void:
	_password.clear()
	_set_mode(not _registering)


func _set_busy(busy: bool) -> void:
	_submit.disabled = busy
	_mode_button.disabled = busy
	for field in [_username, _email, _password, _server]:
		field.editable = not busy


func _on_auth_submit(_text: String = "") -> void:
	if _submit.disabled or AuthManager.is_logged_in:
		return
	var username = _username.text.strip_edges()
	var email = _email.text.strip_edges()
	var password = _password.text
	if _registering and (username.length() < 3 or username.length() > 50):
		_on_auth_error("用户名应为 3 至 50 个字符")
		return
	if email.find("@") < 1 or email.ends_with("@") or password.is_empty():
		_on_auth_error("请填写有效邮箱和密码")
		return
	if _registering and (password.length() < 6 or password.to_utf8_buffer().size() > 72):
		_on_auth_error("密码至少 6 个字符，最多 72 字节")
		return
	if not NetworkManager.set_server_base(_server.text):
		_on_auth_error("请检查服务器地址")
		return
	_server.text = NetworkManager.get_server_display()
	_set_busy(true)
	_auth_note.theme_type_variation = _style.MUTED
	_auth_note.text = "正在注册…" if _registering else "正在登录…"
	if _registering:
		AuthManager.register(username, email, password)
	else:
		AuthManager.login(email, password)


func _on_auth_error(error) -> void:
	_set_busy(false)
	var message = _safe_text(error, 80, "请求失败，请重试")
	_auth_note.text = ERROR_MESSAGES.get(message, message)
	_auth_note.theme_type_variation = _style.ACCENT
	_login_form.scroll_vertical = 0


func _on_registered(_user: Dictionary) -> void:
	# AuthManager 注册成功后会自动登录。
	_set_mode(false)
	_auth_note.text = "注册成功，正在登录…"


func _on_logged_in(_user: Dictionary) -> void:
	_set_busy(false)
	_password.clear()
	_set_mode(false)
	_sync_account()
	if _page == "login" and _account.is_visible_in_tree():
		_request_plaza()


func _on_auth_cleared() -> void:
	_clear_online_history()
	_set_connected(false)
	_set_busy(false)
	_username.clear()
	_email.clear()
	_password.clear()
	_set_mode(false)
	_sync_account()


func _set_connected(online: bool) -> void:
	_online_connect_button.disabled = false
	_online_connect_button.text = "断开" if online else "连接"
	_online_status.text = "在线  ·  " + _safe_text(AuthManager.get_display_name(), 50, "访客") if online else "未连接"
	_online_status.theme_type_variation = _style.POSITIVE if online else _style.MUTED
	_online_input.editable = online
	_send_button.disabled = not online


func _on_online_connect() -> void:
	if NetworkManager.is_connected_to_server():
		NetworkManager.disconnect_from_server()
	elif not AuthManager.is_logged_in:
		_request_login()
	else:
		_online_connect_button.disabled = true
		_online_status.text = "连接中…"
		NetworkManager.connect_to_server()


func _join_online_plaza() -> void:
	if not NetworkManager.is_connected_to_server() or NetworkManager.is_in_plaza:
		return
	NetworkManager.join_plaza({
		"pet_id": "pet_" + NetworkManager.user_id,
		"name": AuthManager.get_display_name(),
		# 自定义皮肤只在本机使用，广场展示默认造型。
		"skin_id": SkinManager.current_skin_id if SkinManager.is_built_in_skin(SkinManager.current_skin_id) else SkinManager.DEFAULT_SKIN_ID,
		"position_x": _pet_body.position.x,
		"position_y": _pet_body.position.y,
	})


func _on_network_connected() -> void:
	_set_connected(true)
	if _page == "plaza":
		_join_online_plaza()


func _on_network_disconnected() -> void:
	_set_connected(false)
	_other_pets.clear()
	_refresh_pets()
	_snapshot_version += 1
	_add_chat_message("广场", "已断开连接", _style.MUTED)


func _on_network_error(error) -> void:
	_set_connected(false)
	if not AuthManager.is_logged_in:
		_on_auth_error(error)
		return
	var message = _safe_text(error, 100, "无法连接服务器")
	_add_chat_message("广场", ERROR_MESSAGES.get(message, message), _style.ACCENT)


func _on_server_error(error) -> void:
	_add_chat_message("广场", _safe_text(error, 100, "发送失败"), _style.ACCENT)


func _on_online_chat_submit(_text: String = "") -> void:
	var content = _online_input.text.strip_edges()
	if content.is_empty() or not NetworkManager.is_connected_to_server():
		return
	_join_online_plaza()
	# 服务端会向发送者回显，避免在这里重复添加消息。
	NetworkManager.send_plaza_chat(content)
	_online_input.clear()


func _safe_text(value, limit: int, fallback: String = "") -> String:
	if not value is String:
		return fallback
	var text = value.left(limit).strip_escapes().strip_edges()
	return fallback if text.is_empty() else text


func _on_plaza_chat(user_id, _pet_id, content) -> void:
	var uid = _safe_text(user_id, 128)
	var message = _safe_text(content, 1000)
	if uid.is_empty() or message.is_empty():
		return
	var mine = uid == NetworkManager.user_id
	var sender = "我" if mine else uid.left(8)
	if not mine and _other_pets.has(uid):
		sender = _other_pets[uid].name + " · " + uid.left(6)
	_add_chat_message(sender, message, _style.ACCENT if mine else _style.INK)


func _on_plaza_pet_joined(data) -> void:
	if not data is Dictionary:
		return
	var uid = _safe_text(data.get("user_id"), 128)
	if uid.is_empty() or _safe_text(data.get("pet_id"), 128).is_empty():
		return
	if uid == NetworkManager.user_id:
		_add_chat_message("广场", "已加入广场，和大家打个招呼吧", _style.POSITIVE)
		_snapshot_version += 1
		NetworkManager.api_get("/plaza/pets", _show_online_pets.bind(_snapshot_version))
		return
	if _other_pets.has(uid) or _other_pets.size() >= MAX_OTHER_PETS:
		return
	var pet_name = _safe_text(data.get("name", data.get("pet_name")), 24, "匿名宠物")
	_track_pet(uid, pet_name, data)
	_refresh_pets()
	_add_chat_message("广场", pet_name + " 加入了广场", _style.MUTED)


func _track_pet(uid: String, pet_name: String, data: Dictionary) -> void:
	# 远端一律只渲染内置原画。用预览条代替散落在用户桌面的方块。
	var skin := _safe_text(data.get("skin_id"), 48)
	if not SkinManager.is_built_in_skin(skin):
		skin = SkinManager.DEFAULT_SKIN_ID
	_other_pets[uid] = {"name": pet_name, "skin": skin}


func _refresh_pets() -> void:
	for item in _pet_row.get_children():
		_pet_row.remove_child(item)
		item.queue_free()
	_pet_row.visible = not _other_pets.is_empty()
	if not _pet_row.visible:
		return
	for pet in _other_pets.values().slice(0, 5):
		var slot := Control.new()
		slot.custom_minimum_size = Vector2.ONE * _style.px(36)
		slot.tooltip_text = pet.name
		var art := Art.new()
		art.set_skin(pet.skin)
		art.set_static_preview(true)
		art.position = slot.custom_minimum_size / 2
		art.scale = Vector2.ONE * _style.scale * 0.25
		slot.add_child(art)
		_pet_row.add_child(slot)
	_style.label(_pet_row, "%d 位伙伴" % _other_pets.size(), 13, _style.MUTED)


func _show_online_pets(code: int, response: Dictionary, version: int) -> void:
	# 只在收到本次加入确认时读取一次快照，不加载远端图片或文件路径。
	if version != _snapshot_version or code != 200 or not response.get("data") is Array:
		return
	var names = PackedStringArray()
	for pet in response.data:
		if _other_pets.size() >= MAX_OTHER_PETS:
			break
		if not pet is Dictionary:
			continue
		var uid = _safe_text(pet.get("owner_id"), 128)
		if uid.is_empty() or uid == NetworkManager.user_id or _other_pets.has(uid):
			continue
		var pet_name = _safe_text(pet.get("name"), 24, "匿名宠物")
		_track_pet(uid, pet_name, pet)
		if names.size() < 4:
			names.append(pet_name)
	if not names.is_empty():
		_refresh_pets()
		_add_chat_message("广场", "正在这里玩耍的有 " + "、".join(names), _style.MUTED)


func _on_plaza_pet_left(user_id, _pet_id) -> void:
	var uid = _safe_text(user_id, 128)
	if uid.is_empty():
		return
	_snapshot_version += 1
	if _other_pets.has(uid):
		_add_chat_message("广场", _other_pets[uid].name + " 离开了广场", _style.MUTED)
		_other_pets.erase(uid)
		_refresh_pets()


func _clear_online_history() -> void:
	_online_input.clear()
	_other_pets.clear()
	_refresh_pets()
	_snapshot_version += 1
	for child in _online_history.get_children():
		_online_history.remove_child(child)
		child.queue_free()


func _add_chat_message(sender: String, content: String, tone: StringName) -> void:
	var bar = _scroll.get_v_scroll_bar()
	_following = bar.value + bar.page >= bar.max_value - _style.px(3)
	var line: Label
	if _online_history.get_child_count() >= MAX_CHAT_HISTORY:
		line = _online_history.get_child(0)
		_online_history.move_child(line, -1)
	else:
		line = _style.label(_online_history, "", 14, tone)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	line.theme_type_variation = tone
	line.text = "%s   %s: %s" % [Time.get_time_string_from_system().left(5), sender, content]


func _scroll_to_latest() -> void:
	if _following:
		_scroll.scroll_vertical = int(_scroll.get_v_scroll_bar().max_value)
