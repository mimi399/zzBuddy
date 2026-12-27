extends PanelContainer

## Web注册/登录面板
## 连接zzBuddy Web服务器，支持注册、登录和在线互动

signal logged_in(user_data: Dictionary)
signal logged_out()
signal closed()

var _username_field: LineEdit
var _email_field: LineEdit
var _password_field: LineEdit
var _server_url_field: LineEdit
var _status_label: Label
var _login_button: Button
var _register_button: Button
var _logout_button: Button
var _tab_container: TabContainer
var _logged_tab: VBoxContainer

var is_logged_in: bool = false

func _ready() -> void:
	_setup_ui()
	_connect_signals()
	if AuthManager.is_logged_in:
		_is_logged_in({"id": AuthManager.user_id, "username": AuthManager.username})

func _setup_ui() -> void:
	visible = false
	custom_minimum_size = Vector2(400, 350)

	var main_vbox := VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)
	add_child(main_vbox)

	# 标题
	var title := Label.new()
	title.text = "zzBuddy 在线账号"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	main_vbox.add_child(title)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.modulate = Color(0.8, 0.8, 0.8)
	main_vbox.add_child(_status_label)

	main_vbox.add_child(HSeparator.new())

	# 服务器地址
	var server_row := HBoxContainer.new()
	main_vbox.add_child(server_row)
	var server_label := Label.new()
	server_label.text = "服务器"
	server_label.custom_minimum_size = Vector2(80, 0)
	server_row.add_child(server_label)
	_server_url_field = LineEdit.new()
	_server_url_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_server_url_field.placeholder_text = "localhost:3001"
	_server_url_field.text = NetworkManager.get_server_display()
	server_row.add_child(_server_url_field)

	_tab_container = TabContainer.new()
	_tab_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(_tab_container)

	# 登录标签
	var login_tab := VBoxContainer.new()
	login_tab.name = "登录"
	login_tab.add_theme_constant_override("separation", 10)
	_tab_container.add_child(login_tab)

	var email_row1 := HBoxContainer.new()
	login_tab.add_child(email_row1)
	var email_label1 := Label.new()
	email_label1.text = "邮箱"
	email_label1.custom_minimum_size = Vector2(80, 0)
	email_row1.add_child(email_label1)
	_email_field = LineEdit.new()
	_email_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_email_field.placeholder_text = "your@email.com"
	email_row1.add_child(_email_field)

	var pass_row1 := HBoxContainer.new()
	login_tab.add_child(pass_row1)
	var pass_label1 := Label.new()
	pass_label1.text = "密码"
	pass_label1.custom_minimum_size = Vector2(80, 0)
	pass_row1.add_child(pass_label1)
	_password_field = LineEdit.new()
	_password_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_password_field.secret = true
	_password_field.placeholder_text = "密码"
	pass_row1.add_child(_password_field)

	_login_button = Button.new()
	_login_button.text = "登录"
	_login_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_login_button.pressed.connect(_on_login)
	login_tab.add_child(_login_button)

	# 注册标签
	var register_tab := VBoxContainer.new()
	register_tab.name = "注册"
	register_tab.add_theme_constant_override("separation", 10)
	_tab_container.add_child(register_tab)

	var user_row := HBoxContainer.new()
	register_tab.add_child(user_row)
	var user_label := Label.new()
	user_label.text = "用户名"
	user_label.custom_minimum_size = Vector2(80, 0)
	user_row.add_child(user_label)
	_username_field = LineEdit.new()
	_username_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_username_field.placeholder_text = "3 至 50 个字符"
	user_row.add_child(_username_field)

	var email_row2 := HBoxContainer.new()
	register_tab.add_child(email_row2)
	var email_label2 := Label.new()
	email_label2.text = "邮箱"
	email_label2.custom_minimum_size = Vector2(80, 0)
	email_row2.add_child(email_label2)
	var email_field2 := LineEdit.new()
	email_field2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	email_field2.placeholder_text = "your@email.com"
	email_row2.add_child(email_field2)

	var pass_row2 := HBoxContainer.new()
	register_tab.add_child(pass_row2)
	var pass_label2 := Label.new()
	pass_label2.text = "密码"
	pass_label2.custom_minimum_size = Vector2(80, 0)
	pass_row2.add_child(pass_label2)
	var pass_field2 := LineEdit.new()
	AuthManager.register_success.connect(func(_user: Dictionary): pass_field2.clear())
	pass_field2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pass_field2.secret = true
	pass_field2.placeholder_text = "至少6位"
	pass_row2.add_child(pass_field2)

	_register_button = Button.new()
	_register_button.text = "注册"
	_register_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_register_button.pressed.connect(func(): _on_register(
		_username_field.text, email_field2.text, pass_field2.text
	))
	register_tab.add_child(_register_button)

	# 已登录界面
	var logged_tab := VBoxContainer.new()
	logged_tab.name = "LoggedTab"
	logged_tab.visible = false
	_logged_tab = logged_tab
	main_vbox.add_child(logged_tab)

	var info_label := Label.new()
	info_label.name = "InfoLabel"
	info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	logged_tab.add_child(info_label)

	_logout_button = Button.new()
	_logout_button.text = "退出登录"
	_logout_button.pressed.connect(_on_logout)
	logged_tab.add_child(_logout_button)

	# 关闭按钮
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.pressed.connect(_on_close)
	main_vbox.add_child(close_btn)

func _connect_signals() -> void:
	NetworkManager.connected.connect(_on_network_connected)
	NetworkManager.disconnected.connect(_on_network_disconnected)
	NetworkManager.connection_error.connect(_on_network_error)
	NetworkManager.auth_cleared.connect(_on_auth_cleared)
	AuthManager.login_success.connect(func(user: Dictionary):
		_is_logged_in(user)
		NetworkManager.connect_to_server()
	)
	AuthManager.login_failed.connect(_on_auth_failed)
	AuthManager.register_failed.connect(_on_auth_failed)

func _on_auth_failed(error: String) -> void:
	_login_button.disabled = false
	_register_button.disabled = false
	_status_label.text = error
	_status_label.modulate = Color(1, 0.3, 0.3)

func _prepare_request() -> bool:
	if not NetworkManager.set_server_base(_server_url_field.text):
		_on_auth_failed("服务器地址无效")
		return false
	_login_button.disabled = true
	_register_button.disabled = true
	return true

func _on_login() -> void:
	var email: String = _email_field.text.strip_edges()
	var password: String = _password_field.text

	if email.is_empty() or password.is_empty():
		_status_label.text = "请填写邮箱和密码"
		_status_label.modulate = Color(1, 0.5, 0.3)
		return

	_status_label.text = "正在连接服务器..."
	_status_label.modulate = Color(0.8, 0.8, 0.3)

	if _prepare_request():
		AuthManager.login(email, password)

func _on_register(username: String, email: String, password: String) -> void:
	if username.is_empty() or email.is_empty() or password.is_empty():
		_status_label.text = "请填写所有字段"
		_status_label.modulate = Color(1, 0.5, 0.3)
		return

	if password.length() < 6:
		_status_label.text = "密码至少6位"
		_status_label.modulate = Color(1, 0.5, 0.3)
		return

	_status_label.text = "正在注册..."
	_status_label.modulate = Color(0.8, 0.8, 0.3)

	if _prepare_request():
		AuthManager.register(username.strip_edges(), email.strip_edges(), password)

func _is_logged_in(user: Dictionary) -> void:
	is_logged_in = true
	_password_field.clear()
	_server_url_field.editable = false
	var username: String = user.get("username", "")
	var user_id: String = user.get("id", "")

	_status_label.text = "已登录: " + username
	_status_label.modulate = Color(0.3, 1, 0.3)

	_tab_container.visible = false
	if _logged_tab:
		_logged_tab.visible = true
		var info := _logged_tab.get_node_or_null("InfoLabel")
		if info:
			info.text = "用户名: " + username + "\nID: " + user_id

	logged_in.emit(user)

func _on_logout() -> void:
	AuthManager.logout()

func _on_auth_cleared() -> void:
	is_logged_in = false
	_status_label.text = "已退出登录"
	_status_label.modulate = Color(0.8, 0.8, 0.8)
	_login_button.disabled = false
	_register_button.disabled = false
	_server_url_field.editable = true
	_tab_container.visible = true
	_logged_tab.visible = false
	logged_out.emit()

func _on_network_connected() -> void:
	_status_label.text = "已连接到服务器"
	_status_label.modulate = Color(0.3, 1, 0.3)

func _on_network_disconnected() -> void:
	if is_logged_in:
		_status_label.text = "连接已断开"
		_status_label.modulate = Color(1, 0.5, 0.3)

func _on_network_error(error: String) -> void:
	_status_label.text = "连接错误: " + error
	_status_label.modulate = Color(1, 0.3, 0.3)

func _on_close() -> void:
	visible = false
	closed.emit()

func show_panel() -> void:
	visible = true
	if is_logged_in:
		_tab_container.visible = false
		if _logged_tab:
			_logged_tab.visible = true
