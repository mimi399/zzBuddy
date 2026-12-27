extends PanelContainer

## 广场面板
## 显示在线宠物、聊天、互动

signal closed()

var _ui_scale: float = 1.0
var _pets_in_plaza: Dictionary = {}
var _chat_history: Array = []

@onready var title_label: Label
@onready var pet_list: ItemList
@onready var chat_display: RichTextLabel
@onready var chat_input: LineEdit
@onready var send_btn: Button
@onready var join_btn: Button
@onready var close_btn: Button
@onready var status_label: Label

var _is_in_plaza: bool = false


func _ready() -> void:
	_ui_scale = clampf(sqrt(get_viewport().size.x / 1920.0), 1.0, 1.5)
	_setup_ui()
	_connect_signals()


func _setup_ui() -> void:
	custom_minimum_size = Vector2(500 * _ui_scale, 600 * _ui_scale)


func _connect_signals() -> void:
	NetworkManager.plaza_pet_joined.connect(_on_pet_joined)
	NetworkManager.plaza_pet_left.connect(_on_pet_left)
	NetworkManager.plaza_chat.connect(_on_plaza_chat)
	NetworkManager.plaza_pet_update.connect(_on_pet_update)
	NetworkManager.connected.connect(_on_connected)
	NetworkManager.disconnected.connect(_on_disconnected)


func _on_connected() -> void:
	if status_label:
		status_label.text = "已连接服务器"


func _on_disconnected() -> void:
	if status_label:
		status_label.text = "未连接服务器"
	_is_in_plaza = false


func _on_join_plaza() -> void:
	if not AuthManager.is_logged_in:
		_add_system_message("请先登录账号")
		return

	if _is_in_plaza:
		NetworkManager.leave_plaza()
		_is_in_plaza = false
		_add_system_message("已离开广场")
	else:
		var pet_data := {
			"pet_id": AuthManager.user_id + "_pet",
			"name": AuthManager.get_display_name() + "的宠物",
			"skin_id": SkinManager.current_skin_id,
			"position_x": randf() * 800,
			"position_y": randf() * 600
		}
		NetworkManager.join_plaza(pet_data)
		_is_in_plaza = true
		_add_system_message("已进入广场，可以和其他宠物互动了！")


func _on_pet_joined(pet_data: Dictionary) -> void:
	var pet_id: String = pet_data.get("pet_id", "")
	if pet_id.is_empty():
		return

	_pets_in_plaza[pet_id] = pet_data
	_update_pet_list()

	var pet_name: String = pet_data.get("name", "未知宠物")
	_add_system_message(pet_name + " 进入了广场")


func _on_pet_left(user_id: String, pet_id: String) -> void:
	if _pets_in_plaza.has(pet_id):
		var pet_data: Dictionary = _pets_in_plaza[pet_id]
		var pet_name: String = pet_data.get("name", "未知宠物")
		_pets_in_plaza.erase(pet_id)
		_update_pet_list()
		_add_system_message(pet_name + " 离开了广场")


func _on_pet_update(pet_id: String, data: Dictionary) -> void:
	if _pets_in_plaza.has(pet_id):
		_pets_in_plaza[pet_id].merge(data)


func _on_plaza_chat(user_id: String, pet_id: String, content: String) -> void:
	var sender_name: String = "未知"
	if _pets_in_plaza.has(pet_id):
		sender_name = _pets_in_plaza[pet_id].get("name", "未知")
	elif pet_id == AuthManager.user_id + "_pet":
		sender_name = AuthManager.get_display_name()

	_add_chat_message(sender_name, content)


func _update_pet_list() -> void:
	if not pet_list:
		return
	pet_list.clear()
	for pet_id in _pets_in_plaza:
		var pet_data: Dictionary = _pets_in_plaza[pet_id]
		var pet_name: String = pet_data.get("name", "未知")
		pet_list.add_item(pet_name)


func _on_send_chat() -> void:
	if not chat_input:
		return
	var text: String = chat_input.text.strip_edges()
	if text.is_empty():
		return

	if not _is_in_plaza:
		_add_system_message("请先进入广场")
		return

	NetworkManager.send_plaza_chat(text)
	chat_input.text = ""


func _add_chat_message(sender: String, content: String) -> void:
	if not chat_display:
		return
	var timestamp: String = Time.get_time_string_from_system()
	chat_display.append_text("[%s] [b]%s:[/b] %s\n" % [timestamp, sender, content])
	chat_display.scroll_to_line(chat_display.get_line_count())


func _add_system_message(content: String) -> void:
	if not chat_display:
		return
	var timestamp: String = Time.get_time_string_from_system()
	chat_display.append_text("[%s] [color=gray][系统] %s[/color]\n" % [timestamp, content])
	chat_display.scroll_to_line(chat_display.get_line_count())


func _on_close() -> void:
	if _is_in_plaza:
		NetworkManager.leave_plaza()
	closed.emit()
	hide()
