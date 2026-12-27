extends VBoxContainer

## 试穿时只替换桌面显示。切换页面或取消时丢弃草稿，确认后才保存本机副本。
signal page_requested(key: String)
signal preview_changed(texture: Texture2D)

const Style = preload("res://scripts/ui/buddy_ui.gd")
const Motion = preload("res://scripts/ui/buddy_motion.gd")
const Art = preload("res://scripts/pet/pet_art.gd")
const SkinImage = preload("res://scripts/pet/skin_image.gd")
const FORMATS := "PNG、JPG、WebP · 单张不超过 10 MiB"

var style: Style
var grid := GridContainer.new()
var editor := VBoxContainer.new()
var title := "试穿皮肤"
var _scroll: ScrollContainer
var _hint: Label
var _remove: Button
var _upload: Button
var _selected: Button
var _dialog := FileDialog.new()
var _stage := PanelContainer.new()
var _picture := TextureRect.new()
var _detail: Label
var _description: Label
var _replace: Button
var _name: LineEdit
var _notice: Label
var _apply: Button
var _draft: Image
var _existing := ""
var _removing := ""

func setup(s: Style) -> void:
	style = s
	add_theme_constant_override("separation", s.px(10))
	_scroll = s.scroll(self)
	grid.columns = 3
	for key in ["h_separation", "v_separation"]:
		grid.add_theme_constant_override(key, s.px(8))
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(grid)
	var footer := s.row(self, 6)
	_hint = _clipped_label(footer, 14, s.POSITIVE)
	_remove = s.button(footer, "", "trash", "ghost")
	_remove.tooltip_text = "移除当前自定义皮肤"
	_remove.accessibility_name = _remove.tooltip_text
	_remove.pressed.connect(_ask_remove)
	_upload = s.button(footer, "上传皮肤", "upload", "primary")
	_upload.tooltip_text = FORMATS
	_upload.pressed.connect(_pick)
	_dialog.mode_overrides_title = false
	_dialog.title = "选择一张桌宠图片"
	_dialog.use_native_dialog = true
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.filters = PackedStringArray(["*.png,*.jpg,*.jpeg,*.webp ; 图片文件"])
	_dialog.file_selected.connect(prepare)
	add_child(_dialog)
	get_window().files_dropped.connect(_dropped)
	_build_editor()
	apply_theme()

func _clipped_label(parent: Control, points: int, tone: StringName) -> Label:
	var label := style.label(parent, "", points, tone)
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	return label

func _build_editor() -> void:
	editor.add_theme_constant_override("separation", style.px(10))
	editor.add_child(_stage)
	_stage.size_flags_vertical = SIZE_EXPAND_FILL
	var row := style.row(_stage, 18)
	_picture.custom_minimum_size = Vector2.ONE * style.px(125)
	_picture.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_picture)
	var info := style.column(row, 7)
	info.size_flags_horizontal = SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	_detail = style.label(info, "", 17, style.INK, true)
	_description = style.label(info, "", 13, style.MUTED)
	_replace = style.button(info, "重新选图", "photo")
	_replace.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_replace.pressed.connect(_pick)
	var name_row := style.row(editor, 12)
	style.label(name_row, "皮肤名称", 14, style.INK, true)
	_name = style.field(name_row, "为新皮肤取个名字")
	_name.max_length = 24
	_name.text_submitted.connect(func(_value: String):
		if _name.editable:
			_confirm())
	_notice = _clipped_label(editor, 13, style.MUTED)
	var footer := style.row(editor)
	style.button(footer, "取消", "back", "ghost").pressed.connect(page_requested.emit.bind("skins"))
	footer.add_spacer(false)
	_apply = style.button(footer, "保存并使用", "check", "primary")
	_apply.pressed.connect(_confirm)

func apply_theme() -> void:
	_stage.add_theme_stylebox_override("panel", style.box(style.colors.reply, 16, Color.TRANSPARENT, 17, 9))

func on_page(key: String) -> void:
	if key in ["skin_edit", "themes"]:
		return
	if _draft != null:
		preview_changed.emit(null)
	_draft = null
	_picture.texture = null
	_existing = ""
	_removing = ""

func refresh(animate := false) -> void:
	for item in grid.get_children():
		grid.remove_child(item)
		item.queue_free()
	_selected = null
	_sync_footer()
	var skins := SkinManager.get_custom_skins()
	skins.reverse()
	var has_custom := not skins.is_empty()
	skins.append_array(SkinManager.get_built_in_skins())
	for skin in skins:
		var id: String = skin.id
		var tile := _tile()
		tile.accessibility_name = str(skin.name)
		tile.tooltip_text = str(skin.name)
		tile.set_meta("skin_id", id)
		var portrait := Control.new()
		tile.add_child(portrait)
		portrait.mouse_filter = MOUSE_FILTER_IGNORE
		portrait.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		portrait.position.y = style.px(47)
		if SkinManager.is_built_in_skin(id):
			var art := Art.new()
			art.set_static_preview(true)
			art.set_skin(id)
			art.scale = Vector2.ONE * style.scale * 0.54
			portrait.add_child(art)
		else:
			var image := TextureRect.new()
			image.texture = SkinManager.load_skin_texture(id)
			image.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			image.size = Vector2.ONE * style.px(70)
			image.position = -image.size / 2
			image.mouse_filter = MOUSE_FILTER_IGNORE
			portrait.add_child(image)
		_tile_caption(tile, str(skin.name))
		var mark := TextureRect.new()
		mark.name = "Status"
		mark.texture = style.icon("check" if skin.unlocked else "lock")
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.mouse_filter = MOUSE_FILTER_IGNORE
		tile.add_child(mark)
		mark.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		mark.offset_left = -style.px(20)
		mark.offset_right = -style.px(5)
		mark.offset_top = style.px(5)
		mark.offset_bottom = style.px(20)
		var selected := SkinManager.current_skin_id == id
		_set_tile_state(tile, selected, not skin.unlocked)
		tile.pressed.connect(_choose_skin.bind(skin, tile))
		if selected:
			_selected = tile
	if not has_custom:
		_add_upload_tile()
	if animate:
		for i in mini(grid.get_child_count(), 6):
			Motion.enter(grid.get_child(i), i * 0.035, 0.88)
	# 布局结束再滚动。实例释放时，Godot 会自动断开这次回调。
	if not grid.sort_children.is_connected(_reveal_selected):
		grid.sort_children.connect(_reveal_selected, CONNECT_ONE_SHOT | CONNECT_DEFERRED)

func _reveal_selected() -> void:
	if is_instance_valid(_selected) and is_visible_in_tree():
		_scroll.ensure_control_visible(_selected)

func _tile(variant := "plain") -> Button:
	var tile := style.button(grid, "", "", variant)
	tile.custom_minimum_size = Vector2(style.px(107), style.px(119))
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	return tile

func _tile_caption(tile: Button, text: String, top := 87) -> Label:
	var caption := style.label(tile, text, 14)
	caption.name = "Caption"
	caption.clip_text = true
	caption.mouse_filter = MOUSE_FILTER_IGNORE
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	caption.offset_top = style.px(top)
	caption.offset_bottom = style.px(top + 22)
	return caption

func _add_upload_tile() -> void:
	var tile := _tile("soft")
	tile.tooltip_text = FORMATS
	tile.accessibility_name = "选择本地图片"
	var icon := TextureRect.new()
	icon.texture = style.icon("photo")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.modulate = style.colors.accent
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	tile.add_child(icon)
	icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	icon.offset_left = -style.px(16)
	icon.offset_right = style.px(16)
	icon.offset_top = style.px(31)
	icon.offset_bottom = style.px(63)
	_tile_caption(tile, "选择图片", 79).theme_type_variation = style.ACCENT
	tile.pressed.connect(_pick)

func _set_tile_state(tile: Button, selected: bool, locked := false) -> void:
	style.paint(tile, "active" if selected else "plain")
	var caption: Label = tile.get_node("Caption")
	caption.theme_type_variation = style.ACCENT if selected else (style.MUTED if locked else style.INK)
	caption.add_theme_font_override("font", style.bold if selected else style.regular)
	var mark: TextureRect = tile.get_node("Status")
	mark.visible = selected or locked
	mark.modulate = style.colors.accent if selected else style.colors.muted

func _sync_footer() -> void:
	var current := SkinManager.current_skin_id
	_remove.visible = not SkinManager.is_built_in_skin(current)
	_message("使用中  ·  " + str(SkinManager.get_current_skin().get("name", "")), style.POSITIVE)

func _choose_skin(skin: Dictionary, tile: Button) -> void:
	if not skin.unlocked:
		var rule: Dictionary = skin.get("unlock_condition", {})
		var kind := "社交" if rule.get("type") == "social" else "互动"
		_message("%s · %s达到 %s 解锁" % [skin.name, kind, rule.get("value", "")])
		return
	if SkinManager.current_skin_id != skin.id and not SkinManager.change_skin(skin.id):
		_message("无法使用此皮肤，请重新导入")
		return
	if tile != _selected:
		if is_instance_valid(_selected):
			_set_tile_state(_selected, false)
		_selected = tile
		_set_tile_state(tile, true)
		_reveal_selected()
	_sync_footer()

func _message(value: String, tone := Style.ACCENT) -> void:
	var label := _notice if editor.is_visible_in_tree() else _hint
	label.text = value
	label.tooltip_text = value
	label.theme_type_variation = tone

func _pick() -> void:
	_dialog.popup_centered(Vector2i(700, 500))

func _dropped(files: PackedStringArray) -> void:
	if not is_visible_in_tree() and (not editor.is_visible_in_tree() or not _removing.is_empty()):
		return
	if files.size() != 1:
		_message("请一次拖入一张图片")
		return
	prepare(files[0])

func prepare(path: String) -> void:
	if not is_visible_in_tree() and not editor.is_visible_in_tree():
		return
	var result := SkinManager.prepare_image_skin(path)
	if not result.error.is_empty():
		_message(result.error)
		return
	_draft = result.image
	_removing = ""
	_existing = SkinManager.find_image_skin(_draft)
	title = "试穿皮肤"
	_name.editable = _existing.is_empty()
	_name.text = result.name
	_picture.texture = SkinImage.texture(_draft)
	_detail.text = "%d × %d" % [result.width, result.height]
	_description.text = "透明背景" if _draft.detect_alpha() != Image.ALPHA_NONE else "保留原图背景"
	_replace.show()
	_apply.icon = style.icon("check")
	_apply.text = "保存并使用" if _existing.is_empty() else "使用已有皮肤"
	if not _existing.is_empty():
		for skin in SkinManager.get_custom_skins():
			if skin.id == _existing:
				_name.text = skin.name
				break
	page_requested.emit("skin_edit")
	_message("自动裁去透明留白，原图保持不变。" if _existing.is_empty() else "这张图片已在装扮中，将使用已有皮肤。", style.MUTED)
	preview_changed.emit(_picture.texture)
	Motion.enter(_picture, 0.04, 0.88)

func _ask_remove() -> void:
	var id := SkinManager.current_skin_id
	if SkinManager.is_built_in_skin(id):
		return
	_removing = id
	title = "移除皮肤"
	_picture.texture = SkinManager.load_skin_texture(id)
	_detail.text = "移除这套皮肤？"
	_description.text = "移除后将换回橙色小狐狸"
	_replace.hide()
	_name.editable = false
	_name.text = str(SkinManager.get_current_skin().name)
	_apply.icon = style.icon("trash")
	_apply.text = "确认移除"
	page_requested.emit("skin_edit")
	_message("仅删除桌宠保存的副本，原图会保留。", style.MUTED)

func _confirm() -> void:
	if not _removing.is_empty():
		if not SkinManager.remove_custom_skin(_removing):
			_message("移除失败，请检查本机文件权限")
			return
	elif _draft != null:
		var display_name := _name.text.strip_edges()
		if display_name.is_empty():
			_message("请先为皮肤取个名字")
			_name.grab_focus()
			return
		var id := SkinManager.save_image_skin(_draft, display_name)
		if id.is_empty() or not SkinManager.change_skin(id):
			_message("无法保存皮肤，请检查本机文件权限")
			return
		_draft = null
	else:
		return
	page_requested.emit("skins")
