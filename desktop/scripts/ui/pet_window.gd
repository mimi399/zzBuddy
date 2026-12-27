extends PanelContainer

signal action_requested(action: String)
signal page_changed
signal appearance_changed

const Style = preload("res://scripts/ui/buddy_ui.gd")
const Motion = preload("res://scripts/ui/buddy_motion.gd")
const Wardrobe = preload("res://scripts/ui/skin_wardrobe.gd")
const Chat = preload("res://scripts/ui/chat_view.gd")
const Plaza = preload("res://scripts/ui/plaza_view.gd")
const Themes = preload("res://scripts/ui/buddy_themes.gd")
const ThemePicker = preload("res://scripts/ui/theme_picker.gd")
const WorkPanel = preload("res://scripts/ui/work_panel.gd")
const TABS := {"chat": "聊天", "work": "工作", "plaza": "广场", "skins": "装扮", "settings": "设置"}
const PARENT_TABS := {"login": "plaza", "models": "settings", "work_edit": "work", "skin_edit": "skins"}
const TITLES := {"chat": "小布", "work": "工作时钟", "work_edit": "工作设置", "plaza": "在线广场", "login": "我的账号", "skins": "装扮", "settings": "偏好设置", "menu": "小布的菜单", "models": "选择模型", "themes": "界面主题"}

var style: Style
var chat := Chat.new()
var work := WorkPanel.new()
var wardrobe := Wardrobe.new()
var social := Plaza.new()
var picker := ThemePicker.new()
var appearance_path := Themes.PATH
var page := ""
var _return_page := "chat"
var _banner: TextureRect
var _rule: ColorRect
var _pages := {}
var _tabs := {}
var _heading: Label
var _subtitle: Label
var _url: LineEdit
var _providers := {}
var _provider := ""
var _drafts := {}
var _model: LineEdit
var _browse_models: Button
var _model_list: VBoxContainer
var _model_status: Label
var _loading_models := false
var _font: LineEdit
var _status: Label
var _farm_button: Button
var _walk_button: Button
var _window_button: Button
var _minimize_button: Button
var _close_button: Button

func setup(s: Style, pet_body: Node2D, close_to_background := false) -> void:
	style = s
	theme = s.theme
	add_theme_stylebox_override("panel", s.surface(22))
	var layout := s.column(self, 0)
	_header(layout, close_to_background)
	var margin := MarginContainer.new()
	margin.size_flags_vertical = SIZE_EXPAND_FILL
	layout.add_child(margin)
	for edge in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + edge, s.px(20 if edge in ["left", "right"] else 16))
	margin.add_child(chat)
	chat.setup(s)
	chat.settings_requested.connect(open.bind("settings"))
	chat.layout_changed.connect(_resize_page)
	_pages.chat = chat
	margin.add_child(work)
	margin.add_child(work.editor)
	work.setup(s, get_parent())
	work.page_requested.connect(open)
	work.mini_requested.connect(hide_window)
	work.subtitle_changed.connect(_set_work_subtitle)
	appearance_changed.connect(work.apply_theme)
	_pages.work = work
	_pages.work_edit = work.editor
	margin.add_child(picker)
	picker.setup(s)
	picker.selected.connect(_change_theme)
	picker.back.connect(_toggle_themes)
	_pages.themes = picker
	margin.add_child(wardrobe)
	margin.add_child(wardrobe.editor)
	wardrobe.setup(s)
	wardrobe.page_requested.connect(open)
	appearance_changed.connect(wardrobe.apply_theme)
	_pages.skins = wardrobe
	_pages.skin_edit = wardrobe.editor
	for key in ["login", "plaza", "settings", "menu", "models"]:
		_pages[key] = s.column(margin, 10)
	for body in _pages.values():
		body.hide()
	social.setup(style, _pages.login, _pages.plaza, pet_body)
	social.open_requested.connect(open)
	NetworkManager.auth_cleared.connect(_reset_identity)
	_settings(_pages.settings)
	_model_picker(_pages.models)
	_menu(_pages.menu)
	_rule = ColorRect.new()
	_rule.color = s.colors.border
	_rule.custom_minimum_size.y = 1
	layout.add_child(_rule)
	var nav := s.row(layout, 3)
	nav.custom_minimum_size.y = s.px(59)
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	for key in TABS:
		var tab := s.button(nav, TABS[key], key, "ghost")
		tab.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tab.custom_minimum_size = Vector2(s.px(73), s.px(38))
		tab.size_flags_vertical = SIZE_SHRINK_CENTER
		tab.pressed.connect(open.bind(key))
		_tabs[key] = tab

func _header(parent: Node, close_to_background: bool) -> void:
	var header := TextureRect.new()
	_banner = header
	header.texture = style.colors.banner
	header.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	header.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	header.custom_minimum_size.y = style.px(96)
	parent.add_child(header)
	_heading = style.label(header, "", 23, style.INK, true)
	_heading.position = Vector2(style.px(23), style.px(17))
	_subtitle = style.label(header, "", 13, Style.SUBTITLE)
	_subtitle.position = Vector2(style.px(24), style.px(55))
	_subtitle.size.x = style.px(157)
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_subtitle.clip_text = true
	var controls := style.row(header, 6)
	controls.position = Vector2(style.px(281), style.px(10))
	var palette := style.button(controls, "", "palette", "glass")
	palette.custom_minimum_size = Vector2.ONE * style.px(30)
	palette.tooltip_text = "切换主题"
	palette.accessibility_name = "切换主题"
	palette.pressed.connect(_toggle_themes)
	_minimize_button = style.button(controls, "", "min", "glass")
	_minimize_button.custom_minimum_size = Vector2.ONE * style.px(30)
	_minimize_button.tooltip_text = "最小化到任务栏"
	_minimize_button.accessibility_name = _minimize_button.tooltip_text
	# 鼠标点最小化时保留编辑框的输入焦点。
	_minimize_button.focus_mode = Control.FOCUS_ACCESSIBILITY
	_minimize_button.pressed.connect(action_requested.emit.bind("minimize"))
	_close_button = style.button(controls, "", "close", "glass")
	_close_button.custom_minimum_size = _minimize_button.custom_minimum_size
	if close_to_background:
		_close_button.tooltip_text = "关闭主窗口，保留后台运行"
		_close_button.focus_mode = Control.FOCUS_ACCESSIBILITY
		_close_button.pressed.connect(action_requested.emit.bind("minimize"))
	else:
		_close_button.tooltip_text = "关闭面板（Esc）"
		_close_button.pressed.connect(hide_window)
	_close_button.accessibility_name = _close_button.tooltip_text

func _toggle_themes() -> void:
	open(_return_page if page == "themes" else "themes")

func _set_work_subtitle(value: String) -> void:
	if page == "work":
		_subtitle.text = value
		_subtitle.tooltip_text = value

func _change_theme(id: String) -> void:
	if not Themes.STYLES.has(id):
		return
	if id != style.current:
		style.apply(id)
		theme = style.theme
		add_theme_stylebox_override("panel", style.surface(22))
		_banner.texture = style.colors.banner
		_rule.color = style.colors.border
		appearance_changed.emit()
		Motion.enter(_banner, 0.0, 1.0)
	picker.refresh(Themes.save_id(id, appearance_path))
	_subtitle.text = style.colors.name
	_subtitle.tooltip_text = _subtitle.text

func open(key: String) -> void:
	if key == "plaza" and not AuthManager.is_logged_in:
		key = "login"
	var previous := page
	if key == "themes" and previous != key:
		_return_page = previous if not previous.is_empty() else "chat"
	page = key
	wardrobe.on_page(key)
	for id in _pages:
		_pages[id].visible = id == key
	var selected: String = PARENT_TABS.get(key, key)
	for id in _tabs:
		style.paint(_tabs[id], "nav_selected" if id == selected else "nav")
	_heading.text = wardrobe.title if key == "skin_edit" else TITLES[key]
	var descriptions := {
		"chat": ("Mac  ·  " if LLMManager.provider == "omlx" else "本地对话  ·  ") + LLMManager.model_name,
		"login": "广场账号" if AuthManager.is_logged_in else "登录后和伙伴们见面",
		"plaza": AuthManager.get_display_name(),
		"settings": "对话模型与文字大小",
		"models": "Mac  ·  oMLX",
		"themes": style.colors.name,
		"work": work.subtitle,
		"work_edit": "薪资与倒计时",
		"skins": "拖入一张图片即可试穿",
		"skin_edit": "自定义皮肤 · 仅存本机",
		"menu": "zzBuddy  ·  桌面伙伴"
	}
	_subtitle.text = descriptions[key]
	_subtitle.tooltip_text = descriptions[key]
	# 对较长的模型标识显示系列及参数量，悬停仍可查看完整标识。
	if key == "chat" and LLMManager.model_name.count("-") >= 2:
		var parts := LLMManager.model_name.split("-")
		var short_name := parts[0] + "-" + parts[1]
		if parts[1].to_lower().ends_with("b") and parts[1].left(-1).is_valid_float():
			_subtitle.text = _subtitle.text.replace(LLMManager.model_name, short_name)
	if key == "settings":
		_status.text = ""
	show()
	if key == "work":
		work.refresh()
	_resize_page()
	social.on_open(key)
	page_changed.emit()
	if previous.is_empty():
		# 保持主面板矩形稳定，避免鼠标穿透多边形随过渡逐帧重建。
		Motion.enter(self, 0.0, 1.0)
		Motion.enter(_pages[key], 0.0, 0.95)
	elif previous != key:
		Motion.enter(_pages[key], 0.0, 0.98)
	if key == "skins":
		wardrobe.refresh(true)
	if key == "chat" and chat.input.editable:
		chat.input.grab_focus.call_deferred()

func _resize_page() -> void:
	var compact := page == "chat" and chat.suggestions.visible and LLMManager.font_size <= style.px(18)
	custom_minimum_size = Vector2(style.px(396), style.px(388 if compact else 494))
	reset_size()

func _reset_identity() -> void:
	if page in ["plaza", "login"]:
		open("login")

func hide_window() -> void:
	hide()
	page = ""
	wardrobe.on_page("")
	social.on_open("")
	page_changed.emit()

func _settings(parent: VBoxContainer) -> void:
	parent.add_theme_constant_override("separation", style.px(4))
	var providers := style.row(parent, 6)
	for id in ["ollama", "omlx"]:
		var btn := style.button(providers, "Mac · oMLX" if id == "omlx" else "Ollama")
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		btn.pressed.connect(_select_provider.bind(id))
		_providers[id] = btn
	var form := style.column(parent, 3)
	style.label(form, "服务地址", 14, style.INK, true)
	_url = style.field(form, LLMManager.DEFAULT_OLLAMA_URL, LLMManager.api_url)
	style.label(form, "模型名称", 14, style.INK, true)
	var models := style.row(form)
	_model = style.field(models, LLMManager.DEFAULT_MODEL, LLMManager.model_name)
	_browse_models = style.button(models, "选择", "", "soft")
	_browse_models.pressed.connect(_show_models)
	style.label(form, "聊天字号", 14, style.INK, true)
	_font = style.field(form, "自动适配屏幕，或输入 12–32")
	if LLMManager.font_size > 0:
		_font.text = str(LLMManager.font_size)
	_status = style.label(parent, "", 13, style.ACCENT)
	_status.clip_text = true
	_status.size_flags_vertical = SIZE_EXPAND_FILL
	_drafts[LLMManager.provider] = {"url": LLMManager.api_url, "model": LLMManager.model_name}
	_select_provider(LLMManager.provider)
	var actions := style.row(parent)
	var clear := style.button(actions, "清空对话", "trash", "ghost")
	clear.tooltip_text = "清空当前对话和模型上下文。桌宠退出后不保留聊天记录。"
	clear.pressed.connect(func():
		chat.reset()
		_status.theme_type_variation = style.POSITIVE
		_status.text = "已清空对话记录")
	actions.add_spacer(false)
	style.button(actions, "保存设置", "check", "primary").pressed.connect(_save_settings)

func _select_provider(id: String) -> void:
	if not _provider.is_empty():
		_drafts[_provider] = {"url": _url.text, "model": _model.text}
	_provider = id
	for key in _providers:
		style.paint(_providers[key], "soft" if id == key else "ghost")
	var is_mac := id == "omlx"
	_browse_models.visible = is_mac
	_model.add_theme_font_size_override("font_size", style.px(13 if is_mac else 15))
	_url.editable = not is_mac
	_url.placeholder_text = "从 cc-omlx 读取" if is_mac else LLMManager.DEFAULT_OLLAMA_URL
	var defaults := LLMManager.omlx_defaults() if is_mac else {"url": LLMManager.DEFAULT_OLLAMA_URL, "model": LLMManager.DEFAULT_MODEL}
	var draft: Dictionary = _drafts.get(id, defaults)
	_url.text = defaults.get("url", "") if is_mac else draft.url
	_model.text = draft.get("model", "")
	_model.tooltip_text = _model.text
	_status.theme_type_variation = style.MUTED
	_status.text = "地址和凭据来自本机 cc-omlx" if is_mac else ""
	if is_mac and defaults.is_empty():
		_status.text = "未找到有效的 cc-omlx 配置"

func _model_picker(parent: VBoxContainer) -> void:
	var bar := style.row(parent)
	_model_status = style.label(bar, "", 14, style.MUTED)
	_model_status.size_flags_horizontal = SIZE_EXPAND_FILL
	_model_status.clip_text = true
	style.button(bar, "返回设置", "", "soft").pressed.connect(open.bind("settings"))
	_model_list = style.column(style.scroll(parent), 6)
	_model_list.size_flags_horizontal = SIZE_EXPAND_FILL

func _show_models() -> void:
	open("models")
	if _loading_models:
		return
	_loading_models = true
	for old in _model_list.get_children():
		_model_list.remove_child(old)
		old.queue_free()
	_model_status.text = "正在读取 Mac 上的模型…"
	var ids := await LLMManager.omlx_models(_url.text)
	_loading_models = false
	_model_status.text = "有 %d 个可选模型" % ids.size() if not ids.is_empty() else "无法读取，请检查 cc-omlx 配置"
	for id in ids:
		var selected := id == _model.text
		var item := style.button(_model_list, id, "check" if selected else "", "soft" if selected else "plain")
		item.clip_text = true
		item.tooltip_text = id
		item.alignment = HORIZONTAL_ALIGNMENT_LEFT
		item.pressed.connect(_pick_model.bind(id))

func _pick_model(id: String) -> void:
	_model.text = id
	_model.tooltip_text = id
	open("settings")
	_status.text = "点击保存设置后生效"

func _save_settings() -> void:
	var endpoint := _url.text.strip_edges().trim_suffix("/")
	var model := _model.text.strip_edges()
	var font := _font.text.strip_edges()
	_status.theme_type_variation = style.ACCENT
	if LLMManager.is_busy:
		_status.text = "请先等待回复完成或停止回复"
		return
	if _provider == "omlx" and (endpoint.is_empty() or LLMManager.omlx_defaults().get("url") != endpoint):
		_status.text = "请重新读取本机 cc-omlx 配置"
		return
	if not (endpoint.begins_with("http://") or endpoint.begins_with("https://")) or endpoint.get_slice("/", 2).is_empty() or " " in endpoint:
		_status.text = "请输入完整的 http 或 https 服务地址"
		return
	if model.is_empty():
		_status.text = "请填写模型名称"
		return
	if font != "" and (not font.is_valid_int() or font.to_int() < 12 or font.to_int() > 32):
		_status.text = "字号请输入 12–32，留空即可自动适配"
		return
	if LLMManager.api_url != endpoint or LLMManager.provider != _provider or LLMManager.model_name != model:
		LLMManager.clear_history()
	LLMManager.provider = _provider
	LLMManager.api_url = endpoint
	LLMManager.model_name = model
	LLMManager.font_size = font.to_int()
	chat.apply_font()
	if not LLMManager.save_config():
		_status.text = "保存失败，设置仅在本次运行生效"
		return
	_status.theme_type_variation = style.POSITIVE
	_status.text = "设置已保存"

func _menu(parent: VBoxContainer) -> void:
	parent.add_theme_constant_override("separation", style.px(2))
	for item in [["薪资与倒计时", "work"], ["开始耕地", "farm"], ["跳一跳", "jump"],
			["暂停走动", "pause"], ["切换窗口模式", "window"],
			["界面主题", "palette"], ["我的账号", "user"], ["退出 zzBuddy", "quit"]]:
		var btn := style.button(parent, item[0], item[1], "ghost")
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_constant_override("h_separation", style.px(14))
		btn.size_flags_vertical = SIZE_EXPAND_FILL
		match item[1]:
			"farm": _farm_button = btn
			"pause": _walk_button = btn
			"window": _window_button = btn
		if item[1] == "user":
			btn.pressed.connect(open.bind("login"))
		elif item[1] == "work":
			btn.pressed.connect(open.bind("work"))
		elif item[1] == "palette":
			btn.pressed.connect(_toggle_themes)
		else:
			btn.pressed.connect(action_requested.emit.bind(item[1]))

func show_menu(paused: bool, maximized: bool, farming := false) -> void:
	_farm_button.text = "停止耕地" if farming else "开始耕地"
	_walk_button.text = "恢复走动" if paused else "暂停走动"
	_walk_button.icon = style.icon("play" if paused else "pause")
	_window_button.text = "切换到小窗口" if maximized else "铺满桌面"
	open("menu")
