extends PanelContainer

## 皮肤选择面板
## 提供皮肤预览、切换和配饰装备功能

signal skin_selected(skin_id: String)
signal closed()

var _skin_list: ItemList
var _skin_preview: TextureRect
var _skin_name_label: Label
var _skin_desc_label: Label
var _equip_button: Button
var _accessory_container: VBoxContainer

var _current_skins: Array = []
var _selected_skin_id: String = ""

func _ready() -> void:
	_setup_ui()
	_load_skins()
	SkinManager.skin_changed.connect(_on_skin_changed)

func _setup_ui() -> void:
	visible = false
	custom_minimum_size = Vector2(500, 400)
	
	var main_hbox := HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", 15)
	add_child(main_hbox)
	
	# 左侧皮肤列表
	var left_vbox := VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_hbox.add_child(left_vbox)
	
	var title := Label.new()
	title.text = "选择皮肤"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	left_vbox.add_child(title)
	
	_skin_list = ItemList.new()
	_skin_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_skin_list.item_selected.connect(_on_skin_item_selected)
	left_vbox.add_child(_skin_list)
	
	# 右侧预览和信息
	var right_vbox := VBoxContainer.new()
	right_vbox.custom_minimum_size = Vector2(220, 0)
	main_hbox.add_child(right_vbox)
	
	_skin_preview = TextureRect.new()
	_skin_preview.custom_minimum_size = Vector2(200, 200)
	_skin_preview.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	_skin_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_skin_preview.modulate = Color(0.9, 0.9, 0.9)
	right_vbox.add_child(_skin_preview)
	
	_skin_name_label = Label.new()
	_skin_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skin_name_label.add_theme_font_size_override("font_size", 18)
	right_vbox.add_child(_skin_name_label)
	
	_skin_desc_label = Label.new()
	_skin_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skin_desc_label.custom_minimum_size = Vector2(200, 60)
	right_vbox.add_child(_skin_desc_label)
	
	var unlock_status := Label.new()
	unlock_status.name = "UnlockStatus"
	unlock_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_vbox.add_child(unlock_status)
	
	_equip_button = Button.new()
	_equip_button.text = "装备"
	_equip_button.disabled = true
	_equip_button.pressed.connect(_on_equip_pressed)
	right_vbox.add_child(_equip_button)
	
	right_vbox.add_child(HSeparator.new())
	
	# 配饰区域
	var acc_title := Label.new()
	acc_title.text = "配饰"
	acc_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right_vbox.add_child(acc_title)
	
	_accessory_container = VBoxContainer.new()
	_accessory_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.add_child(_accessory_container)
	
	# 关闭按钮
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.pressed.connect(_on_close)
	right_vbox.add_child(close_btn)

func _load_skins() -> void:
	_skin_list.clear()
	_current_skins = SkinManager.get_available_skins()
	
	for skin in _current_skins:
		var display_name: String = skin.get("name", "Unknown")
		if not skin.get("unlocked", false):
			display_name += " (未解锁)"
		_skin_list.add_item(display_name)
		
		# 设置当前皮肤的选中状态
		if skin.get("id", "") == SkinManager.current_skin_id:
			_skin_list.select(_skin_list.item_count - 1)
			_update_preview(skin)

func _on_skin_item_selected(index: int) -> void:
	if index < 0 or index >= _current_skins.size():
		return
	
	var skin: Dictionary = _current_skins[index]
	_selected_skin_id = skin.get("id", "")
	_update_preview(skin)
	_update_accessories()

func _update_preview(skin: Dictionary) -> void:
	_skin_name_label.text = skin.get("name", "Unknown")
	_skin_desc_label.text = skin.get("description", "")
	
	var unlocked: bool = skin.get("unlocked", false)
	var unlock_label: Label = get_node_or_null("UnlockStatus")
	if unlock_label:
		unlock_label.text = "已解锁" if unlocked else "未解锁"
		unlock_label.modulate = Color(0.3, 1, 0.3) if unlocked else Color(1, 0.5, 0.3)
	
	_equip_button.disabled = not unlocked
	_equip_button.text = "已装备" if (skin.get("id", "") == SkinManager.current_skin_id) else "装备"
	
	# 使用皮肤颜色作为预览
	var config: Dictionary = skin.get("config", {})
	var color_str: String = config.get("color", "#FF8833")
	_skin_preview.modulate = Color(color_str)

func _update_accessories() -> void:
	# 清除旧配饰UI
	for child in _accessory_container.get_children():
		child.queue_free()
	
	# 为每个配饰槽创建选项
	for slot in SkinManager.get_accessory_slots():
		var slot_label := Label.new()
		slot_label.text = _get_slot_name(slot)
		_accessory_container.add_child(slot_label)
		
		var option := OptionButton.new()
		var accessories: Dictionary = SkinManager.get_accessories_for_slot(slot)
		
		for acc_id in accessories.keys():
			var acc_data: Dictionary = accessories[acc_id]
			option.add_item(acc_data.get("name", acc_id))
			option.set_item_metadata(option.item_count - 1, acc_id)
		
		var current: String = SkinManager.get_equipped_accessory(slot)
		for i in range(option.item_count):
			if option.get_item_metadata(i) == current:
				option.selected = i
				break
		
		option.item_selected.connect(func(idx): _on_accessory_changed(slot, option.get_item_metadata(idx)))
		_accessory_container.add_child(option)

func _get_slot_name(slot: String) -> String:
	match slot:
		"head": return "头部"
		"neck": return "颈部"
		"back": return "背部"
		_: return slot

func _on_accessory_changed(slot: String, accessory_id: String) -> void:
	SkinManager.equip_accessory(slot, accessory_id)

func _on_equip_pressed() -> void:
	if _selected_skin_id.is_empty():
		return
	
	if SkinManager.change_skin(_selected_skin_id):
		skin_selected.emit(_selected_skin_id)
		_equip_button.text = "已装备"
		_load_skins()  # 刷新列表显示

func _on_skin_changed(new_skin_id: String) -> void:
	_load_skins()

func _on_close() -> void:
	visible = false
	closed.emit()

func show_panel() -> void:
	visible = true
	_load_skins()
	_update_accessories()
