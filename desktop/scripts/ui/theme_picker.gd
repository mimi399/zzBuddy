extends VBoxContainer

signal selected(id: String)
signal back

const Style = preload("res://scripts/ui/buddy_ui.gd")
const Themes = preload("res://scripts/ui/buddy_themes.gd")

var style: Style
var tiles := {}
var _marks := {}
var _note: Label

func setup(s: Style) -> void:
	style = s
	add_theme_constant_override("separation", s.px(9))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", s.px(10))
	grid.add_theme_constant_override("v_separation", s.px(8))
	add_child(grid)
	for id in Themes.STYLES:
		_make_tile(grid, id)
	var footer := style.row(self)
	footer.size_flags_vertical = SIZE_EXPAND_FILL
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	style.button(footer, "返回", "back", "ghost").pressed.connect(back.emit)
	footer.add_spacer(false)
	_note = style.label(footer, "", 13, Style.MUTED)
	refresh()

func _make_tile(grid: GridContainer, id: String) -> void:
	var palette: Dictionary = Themes.STYLES[id]
	var tile := style.button(grid, "")
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(style.px(165), style.px(80))
	tile.tooltip_text = "切换到" + palette.name
	tile.accessibility_name = palette.name
	tile.pressed.connect(selected.emit.bind(id))
	tiles[id] = tile

	var banner := TextureRect.new()
	tile.add_child(banner)
	banner.texture = palette.banner
	banner.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	banner.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner.mouse_filter = MOUSE_FILTER_IGNORE
	banner.set_anchors_preset(PRESET_TOP_WIDE)
	banner.offset_left = style.px(2)
	banner.offset_right = -style.px(2)
	banner.offset_top = style.px(2)
	banner.offset_bottom = style.px(43)

	var title := style.label(tile, palette.name, 14, Style.INK, true)
	title.add_theme_color_override("font_color", palette.ink)
	title.position = Vector2(style.px(12), style.px(51))
	for i in 3:
		var swatch := Panel.new()
		tile.add_child(swatch)
		swatch.mouse_filter = MOUSE_FILTER_IGNORE
		swatch.set_anchors_preset(PRESET_CENTER_RIGHT)
		swatch.size = Vector2.ONE * style.px(14)
		swatch.offset_left = style.px(-49 + 12 * i)
		swatch.offset_right = swatch.offset_left + style.px(14)
		swatch.offset_top = style.px(14)
		swatch.offset_bottom = swatch.offset_top + style.px(14)
		var tone: Color = [palette.soft, palette.positive, palette.primary][i]
		swatch.add_theme_stylebox_override("panel", style.box(tone, 7, palette.paper))

	var badge := PanelContainer.new()
	tile.add_child(badge)
	badge.mouse_filter = MOUSE_FILTER_IGNORE
	badge.position = Vector2.ONE * style.px(10)
	badge.custom_minimum_size = Vector2.ONE * style.px(22)
	badge.add_theme_stylebox_override("panel", style.box(palette.primary, 11, Color.TRANSPARENT, 3, 3))
	var check := TextureRect.new()
	check.mouse_filter = MOUSE_FILTER_IGNORE
	check.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	check.texture = style.icon("check")
	check.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	check.modulate = palette.on_primary
	badge.add_child(check)
	_marks[id] = badge

func refresh(saved := true) -> void:
	for id in tiles:
		var active: bool = id == style.current
		_marks[id].visible = active
		var palette: Dictionary = Themes.STYLES[id]
		var paper: Color = palette.paper
		var normal: Color = style.colors.primary if active else style.colors.border
		for state in ["normal", "hover", "pressed", "focus"]:
			var edge: Color = normal if state == "normal" else style.colors.primary
			var bg := style.box(Color.TRANSPARENT if state == "focus" else paper, 12, edge)
			bg.set_border_width_all(style.px(2 if active or state != "normal" else 1))
			tiles[id].add_theme_stylebox_override(state, bg)
	_note.text = "已选用  ·  " + style.colors.name if saved else "保存失败，仅本次生效"
