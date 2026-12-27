extends PanelContainer

## 设置面板
## 整合：LLM设置、皮肤选择、账号管理

signal closed()

enum Tab { LLM, SKIN, ACCOUNT, NETWORK }

var _current_tab: int = Tab.LLM
var _ui_scale: float = 1.0

@onready var tab_bar: TabBar
@onready var content: MarginContainer
@onready var close_btn: Button


func _ready() -> void:
	_ui_scale = clampf(sqrt(get_viewport().size.x / 1920.0), 1.0, 1.5)
	_setup_ui()


func _setup_ui() -> void:
	custom_minimum_size = Vector2(420 * _ui_scale, 480 * _ui_scale)


func _on_close() -> void:
	closed.emit()
	hide()
