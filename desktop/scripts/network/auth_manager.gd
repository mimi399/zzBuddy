extends Node

## 认证管理器
## 处理用户注册、登录、状态管理

signal login_success(user_data: Dictionary)
signal login_failed(error: String)
signal register_success(user_data: Dictionary)
signal register_failed(error: String)
signal logout_completed()
signal auth_state_changed(is_logged_in: bool)

## 配置
const AUTH_CONFIG_PATH: String = "user://auth_config.json"

## 网络层统一维护会话，防止切换服务器、登录失效后显示旧身份。
var is_logged_in: bool:
	get: return not NetworkManager.auth_token.is_empty()
var user_id: String:
	get: return NetworkManager.user_id
var username: String:
	get: return NetworkManager.username
var auth_token: String:
	get: return NetworkManager.auth_token
var email: String = ""
var pet_data: Dictionary = {}
var remember_me: bool = false


func _ready() -> void:
	NetworkManager.auth_cleared.connect(_clear_auth_data)
	load_auth_config()


func load_auth_config() -> void:
	if not FileAccess.file_exists(AUTH_CONFIG_PATH):
		return
	var file := FileAccess.open(AUTH_CONFIG_PATH, FileAccess.READ)
	if not file:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		return
	var cfg: Dictionary = json.data
	if not cfg.get("remember_me", false) or not cfg.get("auth_token") is String:
		return
	# 旧配置未记录服务器，不能假定令牌属于当前默认地址。
	var expiration = cfg.get("expires_at", 0)
	if not (expiration is float or expiration is int) or expiration <= Time.get_unix_time_from_system():
		return
	if cfg.auth_token.is_empty() or not NetworkManager.set_server_base(cfg.get("server_url", "")):
		return
	remember_me = true
	email = cfg.get("email", "")
	pet_data = cfg.get("pet_data", {})
	NetworkManager.set_auth_token(cfg.auth_token, cfg.get("user_id", ""), cfg.get("username", ""), int(expiration))
	auth_state_changed.emit(true)


func save_auth_config() -> void:
	var config := {"remember_me": false}
	if remember_me and is_logged_in:
		config = {
			"remember_me": true,
			"server_url": NetworkManager.get_server_display(),
			"auth_token": auth_token,
			"expires_at": NetworkManager.expires_at,
			"user_id": user_id,
			"username": username,
			"email": email,
			"pet_data": pet_data,
		}
	elif not FileAccess.file_exists(AUTH_CONFIG_PATH):
		return
	var file := FileAccess.open(AUTH_CONFIG_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(config, "\t"))


## 注册新用户
func register(username_str: String, email_str: String, password: String, remember: bool = false) -> void:
	NetworkManager.register(username_str, email_str, password, func(code: int, data: Dictionary):
		if code in [200, 201] and data.get("success", false) and data.get("data") is Dictionary and data.data.has("id"):
			register_success.emit(data.data)
			login(email_str, password, remember)
		else:
			register_failed.emit(data.get("error", "注册失败"))
	)


## 登录
func login(email_str: String, password: String, remember: bool = false) -> void:
	NetworkManager.login(email_str, password, func(code: int, data: Dictionary):
		if code != 200 or not data.get("success", false):
			login_failed.emit(data.get("error", "登录失败"))
			return
		remember_me = remember
		email = data.data.user.email
		pet_data = {}
		save_auth_config()
		login_success.emit(data.data.user)
		auth_state_changed.emit(true)
		_fetch_pet_data()
	)


## 本地立即登出，不等待网络请求完成。
func logout() -> void:
	NetworkManager.logout()
	logout_completed.emit()


func _clear_auth_data() -> void:
	email = ""
	pet_data = {}
	remember_me = false
	save_auth_config()
	auth_state_changed.emit(false)


func _fetch_pet_data() -> void:
	NetworkManager.get_pet(func(code: int, data: Dictionary):
		if code == 200 and data.get("success", false) and data.get("data") is Dictionary:
			pet_data = data.data
			if remember_me:
				save_auth_config()
	)


## 更新宠物数据到服务器
func sync_pet_data(local_pet_data: Dictionary) -> void:
	if not is_logged_in:
		return

	pet_data = local_pet_data
	NetworkManager.sync_pet(pet_data, func(_code: int, data: Dictionary):
		if data.get("success", false):
			print("[AuthManager] Pet data synced to server")
	)


## 获取显示名称
func get_display_name() -> String:
	if not username.is_empty():
		return username
	if not email.is_empty():
		return email.split("@")[0]
	return "访客"


## 检查登录状态
func check_login_status() -> bool:
	return is_logged_in and not auth_token.is_empty()
