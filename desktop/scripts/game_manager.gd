extends Node

## 全局游戏管理器
## 管理游戏模式切换、宠物状态、全局事件

signal mode_changed(new_mode: String)
signal pet_stats_updated(stats: Dictionary)

enum GameMode { DESKTOP, WORLD }

var current_mode: GameMode = GameMode.DESKTOP
var pet_stats: Dictionary = {
	"hunger": 100.0,
	"happiness": 100.0,
	"energy": 100.0,
	"loyalty": 50.0
}

## RDP 检测：RDP 环境不支持透明窗口
var is_running_on_rdp: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_check_rdp_environment()


func _check_rdp_environment() -> void:
	# Windows RDP 检测：SESSIONNAME 环境变量
	# 本地会话为 "Console"，RDP 会话为 "RDP-Task*"
	var session_name: String = OS.get_environment("SESSIONNAME")
	if session_name != "" and session_name != "Console":
		is_running_on_rdp = true
		print_rich("[color=yellow][RDP detected: %s] 透明窗口已禁用[/color]" % session_name)
	else:
		is_running_on_rdp = false


func modify_pet_stat(stat_name: String, delta: float) -> void:
	if pet_stats.has(stat_name):
		pet_stats[stat_name] = clamp(pet_stats[stat_name] + delta, 0, 100)
		pet_stats_updated.emit(pet_stats)
