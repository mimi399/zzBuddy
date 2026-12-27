extends PanelContainer

## 皮肤选择器UI
## 显示所有可用皮肤，支持切换和预览

signal skin_selected(skin_id: String)
signal closed()

@export var grid_columns: int = 3

var _skin_buttons: Dictionary = {}
var _selected_skin: String = ""
var _ui_scale: float = 1.0

@onready var title_label: Label = $VBox/TitleLabel
@onready var skin_grid: GridContainer = $VBox/Scroll/SkinGrid
@onready var close_button: Button = $VBox/CloseButton
@onready var preview_panel: PanelContainer = $VBox/PreviewPanel
@onready var preview_color: ColorRect = $VBox/PreviewPanel/PreviewColor
@onready var preview_name: Label = $VBox/PreviewPanel/VBox/NameLabel
@onready var preview_desc: Label = $VBox/PreviewPanel/VBox/DescLabel
@onready var select_button: Button = $VBox/PreviewPanel/VBox/SelectButton


func _ready() -> void:
	_ui_scale = clampf(sqrt(get_viewport().size.x / 1920.0), 1.0, 1.5)
	_setup_ui()
	_load_skins()

	close_button.pressed.connect(_on_close)
	select_button.pressed.connect(_on_select_skin)

	SkinManager.skin_list_updated.connect(_load_skins)
	SkinManager.skin_changed.connect(_on_skin_changed)


func _setup_ui() -> void:
	custom_minimum_size = Vector2(400 * _ui_scale, 500 * _ui_scale)

	skin_grid.columns = grid_columns
	skin_grid.add_theme_constant_override("h_separation", int(10 * _ui_scale))
	skin_grid.add_theme_constant_override("v_separation", int(10 * _ui_scale))

	var font_size: int = int(14 * _ui_scale)
	title_label.add_theme_font_size_override("font_size", int(18 * _ui_scale))
	close_button.add_theme_font_size_override("font_size", font_size)
	preview_name.add_theme_font_size_override("font_size", int(16 * _ui_scale))
	preview_desc.add_theme_font_size_override("font_size", font_size)
	select_button.add_theme_font_size_override("font_size", font_size)

	_selected_skin = SkinManager.current_skin_id
	_update_preview(SkinManager.get_current_skin())


func _load_skins() -> void:
	# 清除旧按钮
	for child in skin_grid.get_children():
		child.queue_free()
	_skin_buttons.clear()

	var skins: Array = SkinManager.get_all_skins()

	for skin_data in skins:
		var btn := _create_skin_button(skin_data)
		skin_grid.add_child(btn)
		_skin_buttons[skin_data["id"]] = btn


func _create_skin_button(skin_data: Dictionary) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(100 * _ui_scale, 100 * _ui_scale)
	btn.toggle_mode = true

	var skin_id: String = skin_data["id"]
	var is_unlocked: bool = skin_data.get("unlocked", false)
	var is_selected: bool = skin_id == _selected_skin

	btn.disabled = not is_unlocked
	btn.button_pressed = is_selected

	# 创建按钮内容
	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn.add_child(vbox)

	# 颜色预览
	var color_rect := ColorRect.new()
	color_rect.custom_minimum_size = Vector2(50 * _ui_scale, 50 * _ui_scale)
	color_rect.color = skin_data.get("color", Color.GRAY)

	if not is_unlocked:
		color_rect.color = Color(0.3, 0.3, 0.3, 0.5)
		var lock_label := Label.new()
		lock_label.text = ""
		lock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		vbox.add_child(lock_label)

	vbox.add_child(color_rect)

	# 名称
	var name_label := Label.new()
	name_label.text = skin_data.get("name", "未知")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", int(12 * _ui_scale))
	vbox.add_child(name_label)

	btn.pressed.connect(func() -> void:
		_selected_skin = skin_id
		_update_preview(skin_data)
		_update_button_states()
	)

	return btn


func _update_button_states() -> void:
	for skin_id in _skin_buttons:
		var btn: Button = _skin_buttons[skin_id]
		btn.button_pressed = skin_id == _selected_skin


func _update_preview(skin_data: Dictionary) -> void:
	preview_color.color = skin_data.get("color", Color.GRAY)
	preview_name.text = skin_data.get("name", "未知")
	preview_desc.text = skin_data.get("description", "")

	var is_unlocked: bool = skin_data.get("unlocked", false)
	select_button.disabled = not is_unlocked
	select_button.text = "选择" if is_unlocked else "未解锁"


func _on_skin_changed(skin_id: String) -> void:
	_selected_skin = skin_id
	_update_button_states()
	_update_preview(SkinManager.get_current_skin())


func _on_select_skin() -> void:
	if _selected_skin.is_empty():
		return

	if SkinManager.change_skin(_selected_skin):
		skin_selected.emit(_selected_skin)


func _on_close() -> void:
	closed.emit()
	hide()
