extends RefCounted

const Motion = preload("res://scripts/ui/buddy_motion.gd")

## 桌宠窗口共用的尺寸、调色板和线性图标。按显示比例一次栅格化。
const Themes = preload("res://scripts/ui/buddy_themes.gd")
const INK := &"BuddyText"
const MUTED := &"BuddyMuted"
const ACCENT := &"BuddyAccent"
const POSITIVE := &"BuddyPositive"
const SUBTITLE := &"BuddySubtitle"
const PATHS := {
	"palette": "M21 11a9 9 0 1 0-9 10c2 0 3-1.5 2-3-1.5-2.5-.6-4 2.2-4H18q3 0 3-3ZM7.5 13a.65.65 0 1 0 0 1.3.65.65 0 1 0 0-1.3M8 8a.65.65 0 1 0 0 1.3.65.65 0 1 0 0-1.3m4.5-2.9a.65.65 0 1 0 0 1.3.65.65 0 1 0 0-1.3M17 9a.65.65 0 1 0 0 1.3.65.65 0 1 0 0-1.3",
	"back": "M19 12H5m6-6-6 6 6 6",
	"close": "M6 6l12 12M18 6L6 18",
	"min": "M5 14h14",
	"chat": "M21 11c0 5-4 9-9 9q-2 0-4-1l-5 2 1.3-5Q3 14 3 11a9 8.5 0 0 1 18 0ZM8 10h.1m3.9 0h.1m3.9 0h.1M9.5 14q2.5 2 5 0",
	"work": "M5 7h14q2 0 2 2v9q0 2-2 2H5q-2 0-2-2V9q0-2 2-2ZM8 7V5q0-2 2-2h4q2 0 2 2v2M3 11q9 5 18 0M12 13v2",
	"clock": "M3 12a9 9 0 1 0 18 0 9 9 0 1 0-18 0M12 6v6l4 2",
	"holiday": "M8 13a4 4 0 1 0 8 0 4 4 0 1 0-8 0M3 17h18M6 21h12M12 3v2M5 6l1.5 1.5M19 6l-1.5 1.5M2 12h2m16 0h2",
	"payday": "M3 12a9 9 0 1 0 18 0 9 9 0 1 0-18 0M9 8l3 4 3-4M9 12h6m-6 3h6m-3-3v5",
	"eye": "M2 12q10-15 20 0-10 15-20 0ZM9 12a3 3 0 1 0 6 0 3 3 0 1 0-6 0",
	"hidden": "M3 3l18 18M6 7q-2 1-4 5 6 9 13 7M10 5q7-2 12 7l-2 3M9 10q-1 6 5 5",
	"pin": "M9 3h10l-1.5 2v6l3.5 4H7l3.5-4V5ZM14 15v6",
	"plaza": "M4 10v10h16V10M2 9l2.5-5h15L22 9q-2 5-5 1-2.5 4-5 0-2.5 4-5 0-3 4-5-1Zm7.5 11v-5h5v5",
	"skins": "M8 3q4 6 8 0l6 4-3 5-2-1v10H7V11l-2 1-3-5z",
	"settings": "M4 6h3m5 0h8M4 18h8m5 0h3M7 6a2.5 2.5 0 1 0 5 0 2.5 2.5 0 1 0-5 0M12 18a2.5 2.5 0 1 0 5 0 2.5 2.5 0 1 0-5 0",
	"send": "M3 10 21 3l-7 18-3-8zM11 13l10-10",
	"stop": "M6 5h12q1 0 1 1v12q0 1-1 1H6q-1 0-1-1V6q0-1 1-1Z",
	"check": "M4 12l5 5L20 6",
	"lock": "M7 10V8a5 5 0 0 1 10 0v2m-10 0h10q3 0 3 3v5q0 3-3 3H7q-3 0-3-3v-5q0-3 3-3Zm5 5v2",
	"plus": "M4 12h16M12 4v16",
	"upload": "M12 16V3m-5 5 5-5 5 5M3 14v4q0 3 3 3h12q3 0 3-3v-4",
	"photo": "M6 3h12q3 0 3 3v12q0 3-3 3H6q-3 0-3-3V6q0-3 3-3Z M3 17l6-6 5 5 3-3 4 4M14 8a1.5 1.5 0 1 0 3 0 1.5 1.5 0 1 0-3 0",
	"jump": "M6 10l6-6 6 6M12 4v11M4 19q8 3 16 0",
	"farm": "M21 3L4 12M6 11l2 4-1 6q5 0 9-4l-6-3-2-4",
	"pause": "M8 5v14M16 5v14",
	"play": "M6 4l13 8-13 8z",
	"window": "M3 5h18v14H3zM3 9h18",
	"quit": "M12 2v9M6 5a9 9 0 1 0 12 0",
	"user": "M4 21v-1a8 6 0 0 1 16 0v1M8 7a4 4 0 1 0 8 0 4 4 0 1 0-8 0",
	"logout": "M11 4H4v16h7M9 12h12m-5-5 5 5-5 5",
	"globe": "M3 12a9 9 0 1 0 18 0 9 9 0 1 0-18 0M3 12h18M12 3q-8 9 0 18 8-9 0-18",
	"heart": "M12 21C-7 9 6-1 12 7c6-8 19 2 0 14Z",
	"spark": "M9 4q1 8 8 8-7 1-8 9-1-8-7-9 6-1 7-8ZM18 2v6m-3-3h6",
	"trash": "M3 6h18M9 6V3h6v3M6 6l1 15h10l1-15m-8 4v7m4-7v7",
}
var current: String
var colors: Dictionary
var theme: Theme
var scale: float
var regular := SystemFont.new()
var bold := SystemFont.new()
var _icons := {}

func _init(factor: float) -> void:
	scale = factor
	regular.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "Noto Sans CJK SC", "Segoe UI"])
	bold.font_names = regular.font_names
	bold.font_weight = 700
	apply(Themes.load_id())

func px(value: float) -> int:
	return roundi(value * scale)

func icon(key: String) -> Texture2D:
	if not _icons.has(key):
		var image := Image.new()
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><path d="%s" fill="none" stroke="white" stroke-width="2" stroke-linejoin="round" stroke-linecap="round"/></svg>'
		image.load_svg_from_string(svg % PATHS[key], 1.5)
		image.fix_alpha_edges()
		image.generate_mipmaps()
		_icons[key] = ImageTexture.create_from_image(image)
	return _icons[key]

func box(fill: Color, radius: int, border := Color.TRANSPARENT, pad_x := 0, pad_y := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(px(radius))
	style.set_border_width_all(px(1) if border.a > 0.0 else 0)
	style.border_color = border
	style.set_content_margin_all(px(pad_x))
	style.content_margin_top = px(pad_y)
	style.content_margin_bottom = px(pad_y)
	return style

func surface(radius: int) -> StyleBoxFlat:
	var style := box(colors.paper, radius, colors.border)
	style.shadow_color = Color("#05091566") if _dark() else Color("#3f1b1332")
	style.shadow_size = px(14)
	style.shadow_offset = Vector2(0, px(5))
	return style

func row(parent: Node, gap := 8) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", px(gap))
	parent.add_child(node)
	return node

func column(parent: Node, gap := 8) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", px(gap))
	parent.add_child(node)
	return node

func label(parent: Node, caption: String, font_size := 15, tone := INK, heavy := false) -> Label:
	var node := Label.new()
	node.text = caption
	node.add_theme_font_override("font", bold if heavy else regular)
	node.add_theme_font_size_override("font_size", px(font_size))
	node.theme_type_variation = tone
	parent.add_child(node)
	return node

func field(parent: Node, placeholder: String, value := "") -> LineEdit:
	var node := LineEdit.new()
	node.placeholder_text = placeholder
	node.text = value
	node.custom_minimum_size.y = px(40)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	node.add_theme_font_override("font", regular)
	node.add_theme_font_size_override("font_size", px(15))
	node.theme_type_variation = &"BuddyField"
	parent.add_child(node)
	return node

func button(parent: Node, caption: String, icon_name := "", variant := "plain") -> Button:
	var node := Button.new()
	node.text = caption
	node.custom_minimum_size.y = px(36)
	node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	node.add_theme_font_override("font", regular)
	node.add_theme_font_size_override("font_size", px(14))
	node.add_theme_constant_override("h_separation", px(6))
	if icon_name != "":
		node.icon = icon(icon_name)
		node.add_theme_constant_override("icon_max_width", px(18))
		node.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if caption.is_empty():
			node.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			node.custom_minimum_size.x = px(36)
	paint(node, variant)
	parent.add_child(node)
	node.button_down.connect(Motion.press.bind(node, true))
	node.button_up.connect(Motion.press.bind(node, false))
	return node

func paint(node: Button, variant: String) -> void:
	node.theme_type_variation = "Buddy_" + variant + ("_icon" if node.text.is_empty() else "")

func scroll(parent: Node) -> ScrollContainer:
	var node := ScrollContainer.new()
	node.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.follow_focus = true
	node.get_v_scroll_bar().theme_type_variation = &"BuddyScroll"
	parent.add_child(node)
	return node

func _dark() -> bool:
	return colors.paper.get_luminance() < 0.3

## 统一使用 Godot 的 Theme 继承。替换资源即可更新现有聊天气泡、输入框和按钮。
func apply(id: String) -> void:
	current = id if Themes.STYLES.has(id) else Themes.DEFAULT
	colors = Themes.STYLES[current]
	theme = Theme.new()
	var tones := {INK: colors.ink, MUTED: colors.muted, ACCENT: colors.accent, POSITIVE: colors.positive, SUBTITLE: colors.subtitle}
	for role in tones:
		theme.set_type_variation(role, &"Label")
		theme.set_color("font_color", role, tones[role])
	theme.set_type_variation(&"BuddyScroll", &"VScrollBar")
	theme.set_stylebox("scroll", &"BuddyScroll", box(Color.TRANSPARENT, 3, Color.TRANSPARENT, 3))
	for key in ["grabber", "grabber_highlight", "grabber_pressed"]:
		theme.set_stylebox(key, &"BuddyScroll", box(colors.border.lerp(colors.muted, 0.45), 3, Color.TRANSPARENT, 3, 8))
	var reply := box(colors.reply, 15, Color.TRANSPARENT, 14, 11)
	reply.corner_radius_top_left = px(4)
	var mine := box(colors.mine, 15, Color.TRANSPARENT, 14, 11)
	mine.corner_radius_top_right = px(4)
	for role in [&"PetReply", &"UserMessage"]:
		theme.set_type_variation(role, &"PanelContainer")
		theme.set_stylebox("panel", role, reply if role == &"PetReply" else mine)
	_field_styles()
	for variant in ["primary", "plain", "soft", "active", "ghost", "glass", "nav", "nav_selected"]:
		_button_styles(variant, false)
		_button_styles(variant, true)

func _field_styles() -> void:
	const ROLE := &"BuddyField"
	theme.set_type_variation(ROLE, &"LineEdit")
	for key in ["font_color", "caret_color", "font_selected_color", "font_uneditable_color"]:
		theme.set_color(key, ROLE, colors.ink)
	theme.set_color("font_placeholder_color", ROLE, colors.muted)
	theme.set_color("selection_color", ROLE, colors.field.lerp(colors.accent, 0.27))
	theme.set_stylebox("normal", ROLE, box(colors.field, 12, colors.border.lerp(colors.muted, 0.17), 12))
	theme.set_stylebox("focus", ROLE, box(Color.TRANSPARENT, 12, colors.primary))
	theme.set_stylebox("read_only", ROLE, box(colors.paper.lerp(colors.border, 0.48), 12, colors.border, 12))

func _button_styles(variant: String, icon_only: bool) -> void:
	var role := "Buddy_" + variant + ("_icon" if icon_only else "")
	theme.set_type_variation(role, &"Button")
	var fill: Color = colors.field
	var edge: Color = colors.border
	var color: Color = colors.ink
	var hover: Color = colors.soft
	match variant:
		"primary":
			fill = colors.primary
			edge = Color.TRANSPARENT
			hover = fill.lightened(0.09) if _dark() else fill.darkened(0.09)
			color = colors.on_primary
		"soft", "active", "nav_selected":
			fill = colors.soft
			edge = colors.primary if variant == "active" else Color.TRANSPARENT
			color = colors.accent
			hover = fill.lerp(colors.accent, 0.09)
		"ghost", "nav":
			fill = Color.TRANSPARENT
			edge = fill
			color = colors.muted
		"glass":
			fill = Color(colors.paper, 0.82)
			edge = Color.TRANSPARENT
			hover = colors.field
	var pad := 4 if icon_only or variant == "ghost" else 10
	var states := {
		"normal": fill, "hover": hover, "pressed": hover.darkened(0.07),
		"disabled": colors.paper.lerp(colors.border, 0.5),
	}
	for state in states:
		var bg := box(states[state], 11, colors.border if state == "disabled" else edge, pad)
		if variant.begins_with("nav"):
			bg.content_margin_left = px(10)
		theme.set_stylebox(state, role, bg)
	theme.set_stylebox("focus", role, box(Color.TRANSPARENT, 11, Color(colors.primary, 0.55)))
	theme.set_color("icon_normal_color", role, color)
	for state in ["", "_hover", "_focus", "_pressed", "_hover_pressed", "_disabled"]:
		var tint: Color = colors.muted if state == "_disabled" else color
		theme.set_color("font" + state + "_color", role, tint)
		theme.set_color("icon" + state + "_color", role, tint)
