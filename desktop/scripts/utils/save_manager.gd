extends Node

## 存档管理器
## 处理游戏数据的保存和加载

const SAVE_PATH: String = "user://save_data.json"
const CONFIG_PATH: String = "user://config.json"

var _save_queued: bool = false
var _save_timer: Timer


func _ready() -> void:
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 2.0  # 2秒延迟保存
	_save_timer.timeout.connect(_execute_save)
	add_child(_save_timer)


func save_game(data: Dictionary) -> bool:
	"""立即保存游戏数据"""
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_error("Failed to open save file: " + str(FileAccess.get_open_error()))
		return false

	var json_string: String = JSON.stringify(data, "  ")
	file.store_string(json_string)
	file.close()
	return true


func load_game() -> Dictionary:
	"""加载游戏数据"""
	if not FileAccess.file_exists(SAVE_PATH):
		return {}

	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_error("Failed to open save file")
		return {}

	var json_string: String = file.get_as_text()
	file.close()

	var json: JSON = JSON.new()
	if json.parse(json_string) != OK:
		push_error("Failed to parse save data")
		return {}

	return json.data


func queue_save() -> void:
	"""排队保存（防抖动）"""
	_save_queued = true
	_save_timer.start()


func _execute_save() -> void:
	"""执行排队的保存"""
	if not _save_queued:
		return

	var data: Dictionary = {
		"pet_stats": GameManager.pet_stats,
		"current_mode": GameManager.current_mode,
		"timestamp": Time.get_unix_time_from_system()
	}
	save_game(data)
	_save_queued = false


func save_config(config: Dictionary) -> bool:
	"""保存配置"""
	var file: FileAccess = FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if file == null:
		return false

	file.store_string(JSON.stringify(config, "  "))
	file.close()
	return true


func load_config() -> Dictionary:
	"""加载配置"""
	if not FileAccess.file_exists(CONFIG_PATH):
		return {}

	var file: FileAccess = FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		return {}

	var json: JSON = JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return {}

	file.close()
	return json.data


func clear_save() -> bool:
	"""清除存档"""
	if FileAccess.file_exists(SAVE_PATH):
		var dir: DirAccess = DirAccess.open("user://")
		return dir.remove(SAVE_PATH) == OK
	return true
