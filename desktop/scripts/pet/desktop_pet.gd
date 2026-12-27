extends Node2D

const Art = preload("res://scripts/pet/pet_art.gd")
const Tilling = preload("res://scripts/pet/pet_tilling.gd")
const Effects = preload("res://scripts/pet/pet_effects.gd")
const Farm = preload("res://scripts/ui/salary_farm.gd")
const Motion = preload("res://scripts/ui/buddy_motion.gd")
const Style = preload("res://scripts/ui/buddy_ui.gd")
const PetWindow = preload("res://scripts/ui/pet_window.gd")
const FARM_REACH := 122

@onready var pet_body: Node2D = $PetBody
@onready var state_timer: Timer = $StateTimer
@onready var ui: PetWindow = $ChatUI/Panel

var art := Art.new()
var tilling := Tilling.new()
var effects := Effects.new()
var _sprite := Sprite2D.new()
var _style: Style
var _native := false
var _rdp := false
var _maximized := false
var _tray: StatusIndicator
var _tray_window: Object
var _main_handle := 0
var _in_tray := false
var _area: Vector2
var _velocity := Vector2.ZERO
var _paused := false
var _farm_mode := Farm.Mode.AUTO
var _farm_clock := 0.0
var _farm_frame_time := 0.0
var _routine := "work"
var _tilling_speed := 1.0
var _tilling_active := false
var _rest_clock := 0.0
var _drag := ""
var _offset := Vector2.ZERO
var _moved := false
var _panel_placed := false
var _greeting: PanelContainer
var _jump: Tween
var _last_region := Rect2()
var _last_pet := Vector2(-100, -100)
var _last_drag := false

func _ready() -> void:
	_native = get_viewport() == get_tree().root and DisplayServer.get_name() != "headless"
	_rdp = GameManager.is_running_on_rdp or OS.get_environment("REMOTE_SESSION") != ""
	_area = get_viewport_rect().size
	if _native:
		Engine.max_fps = 60
		_configure_window()
	var factor := clampf(sqrt(_area.x / 1920.0), 1.0, 1.8)
	_style = Style.new(minf(factor, minf(_area.x / 440.0, _area.y / 540.0)))
	pet_body.add_child(art)
	pet_body.add_child(_sprite)
	pet_body.add_child(tilling)
	pet_body.add_child(effects)
	effects.bounds_changed.connect(_effects_changed)
	pet_body.scale = Vector2.ONE * _style.scale
	pet_body.position = _clamp_pet(_area - Vector2(130, 116) * _style.scale)
	SkinManager.skin_changed.connect(_apply_skin)
	_apply_skin(SkinManager.current_skin_id)
	var close_to_background := _native and DisplayServer.get_name() == "Windows"
	ui.setup(_style, pet_body, close_to_background)
	if close_to_background:
		get_tree().auto_accept_quit = false
		get_window().close_requested.connect(_minimize_to_tray)
	if _tray_window != null:
		ui._minimize_button.tooltip_text = "收起到右下角通知区域"
		ui._minimize_button.accessibility_name = ui._minimize_button.tooltip_text
		ui._close_button.tooltip_text = "关闭到通知区域，点击任务栏右侧的小布图标恢复"
		ui._close_button.accessibility_name = ui._close_button.tooltip_text
	ui.work.farm.continuous_toggled.connect(_toggle_tilling)
	ui.work.routine_changed.connect(_routine_changed)
	ui.wardrobe.preview_changed.connect(func(texture: Texture2D):
		_apply_skin(SkinManager.current_skin_id, texture))
	ui.work.mini.visibility_changed.connect(_mini_changed)
	ui.work.mini.resized.connect(_reposition)
	ui.appearance_changed.connect(_sync_desktop_theme)
	_sync_desktop_theme()
	ui.action_requested.connect(_action)
	ui.page_changed.connect(_page_changed)
	ui.resized.connect(_reposition)
	ui.chat.reaction.connect(_react)
	ui.chat.thinking_changed.connect(_think)
	state_timer.timeout.connect(_next_movement)
	get_viewport().size_changed.connect(_on_resize)
	_greet()
	ui.work.refresh()
	if _routine != "sleep":
		art.wave()
	_update_passthrough()

func _configure_window() -> void:
	get_viewport().transparent_bg = not _rdp
	RenderingServer.set_default_clear_color(Color("#e0ede6") if _rdp else Color.TRANSPARENT)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_TRANSPARENT, not _rdp)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, not _rdp)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, true)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, not _rdp)
	var usable := DisplayServer.screen_get_usable_rect()
	if _rdp:
		_area = Vector2(usable.size.min(Vector2i(760, 600)))
		DisplayServer.window_set_size(Vector2i(_area))
		DisplayServer.window_set_position(usable.position + (usable.size - Vector2i(_area)) / 2)
	else:
		_area = Vector2(usable.size)
		_maximized = true
		# 真全屏会破坏透明合成，使用最大化窗口。
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	if DisplayServer.get_name() == "Windows" and DisplayServer.has_feature(DisplayServer.FEATURE_STATUS_INDICATOR):
		if OS.has_feature("x86_64") and not Engine.has_singleton("BuddyTrayWindow"):
			GDExtensionManager.load_extension("res://native/windows/buddy_tray.gdextension")
		if Engine.has_singleton("BuddyTrayWindow"):
			_tray_window = Engine.get_singleton("BuddyTrayWindow")
			_main_handle = DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE)
		_tray = StatusIndicator.new()
		_tray.icon = load("res://icon.svg")
		_tray.tooltip = "zzBuddy · 单击收起或显示桌宠"
		_tray.pressed.connect(_tray_pressed)
		add_child(_tray)

func _tray_pressed(button: int, _position: Vector2i) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	var window := get_window()
	if _tray_window_visible() and window.mode != Window.MODE_MINIMIZED:
		_minimize_to_tray()
		return
	if _tray_window != null and _tray_window.set_visible(_main_handle, true, not window.unfocusable):
		_in_tray = false
		ui.work.refresh()
		_last_pet = Vector2(-100, -100)
		_update_passthrough()
	elif window.mode == Window.MODE_MINIMIZED:
		# Godot 4.6 的 Windows 后端会用 SW_SHOWNOACTIVATE 显示无焦点的无边框窗口。
		if window.unfocusable and window.borderless:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		if window.mode == Window.MODE_MINIMIZED:
			window.mode = Window.MODE_MAXIMIZED if _maximized else Window.MODE_WINDOWED

func _tray_window_visible() -> bool:
	return _tray_window == null or _tray_window.is_visible(_main_handle)

func _minimize_to_tray() -> void:
	if _tray_window != null and _tray_window.set_visible(_main_handle, false, false):
		_in_tray = true
	else:
		get_window().mode = Window.MODE_MINIMIZED

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_IN and _native and not _rdp:
		get_viewport().transparent_bg = true
		RenderingServer.set_default_clear_color(Color.TRANSPARENT)
		_last_pet = Vector2(-100, -100)

func _on_resize() -> void:
	var next := get_viewport_rect().size
	if next.x < 1 or next.y < 1:
		return
	_area = next
	pet_body.position = _clamp_pet(pet_body.position)
	_reposition()
	_last_pet = Vector2(-100, -100)

func _apply_skin(id: String, preview: Texture2D = null) -> void:
	_put_away_hoe()
	if _jump:
		_jump.kill()
	art.position = Vector2.ZERO
	_sprite.position = Vector2.ZERO
	_sprite.texture = preview
	if preview == null and not SkinManager.is_built_in_skin(id):
		_sprite.texture = SkinManager.load_skin_texture(id)
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_last_pet = Vector2(-100, -100)
	_sprite.visible = _sprite.texture != null
	art.visible = not _sprite.visible
	art.set_process(art.visible)
	if _sprite.visible:
		var dims := _sprite.texture.get_size()
		_sprite.scale = Vector2.ONE * (128.0 / maxf(dims.x, dims.y))
	else:
		art.set_skin(id)
	art.set_routine(_routine)
	_sprite.rotation = 0.0
	effects.sleep(_routine == "sleep" and _sprite.visible)
	if _greeting:
		art.wave()
		effects.think(LLMManager.is_busy and _sprite.visible)
		effects.burst("star")

func _greet() -> void:
	_greeting = PanelContainer.new()
	_greeting.theme = _style.theme
	var style := _style.surface(16)
	style.content_margin_left = _style.px(16)
	style.content_margin_right = _style.px(16)
	style.content_margin_top = _style.px(11)
	style.content_margin_bottom = _style.px(11)
	_greeting.add_theme_stylebox_override("panel", style)
	$ChatUI.add_child(_greeting)
	var lines := _style.column(_greeting, 3)
	_style.label(lines, "嗨，我是小布！", 16, _style.INK, true)
	_style.label(lines, "点我聊天，右键打开菜单", 13, _style.MUTED)
	_greeting.reset_size()
	_reposition()
	var pointer := Polygon2D.new()
	pointer.color = _style.colors.paper
	pointer.polygon = PackedVector2Array([Vector2(-10, -2), Vector2(0, 9), Vector2(10, -2)])
	pointer.scale = Vector2.ONE * _style.scale
	pointer.position = Vector2(_greeting.size.x / 2, _greeting.size.y)
	_greeting.add_child(pointer)
	Motion.enter(_greeting, 0.06, 0.91)
	get_tree().create_timer(6.0).timeout.connect(_end_greeting)

func _sync_desktop_theme() -> void:
	if _native and _rdp:
		RenderingServer.set_default_clear_color(_style.colors.desk)

func _end_greeting() -> void:
	if _greeting.visible:
		_greeting.hide()
		_idle()

func _page_changed() -> void:
	_greeting.hide()
	art.set_dragging(false)
	_drag = ""
	ui.work.mini.visible = ui.work.pinned and not ui.visible
	_sync_tilling()
	if ui.visible:
		_stop()
		if ui.page == "work":
			pet_body.position = _clamp_pet(pet_body.position)
		_reposition()
	else:
		_panel_placed = false
		_idle()
	if _native and not _rdp:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, not ui.visible)
		if ui.visible:
			get_window().grab_focus()
	_update_passthrough()

func _mini_changed() -> void:
	_sync_tilling()
	if ui.work.mini.visible:
		_stop()
		ui.work.mini.reset_size()
		_reposition()
		Motion.enter(ui.work.mini)
	elif not ui.visible:
		_idle()
	_update_passthrough()

func _reposition() -> void:
	var pos := pet_body.position
	if _greeting and _greeting.visible:
		_greeting.position = _clamp_panel(pos - Vector2(_greeting.size.x / 2, _greeting.size.y + _style.px(82)), _greeting.size)
	if ui.work.mini.visible:
		var card := ui.work.mini
		var gap := _style.px(82)
		var x := pos.x - card.size.x / 2
		var y := pos.y - gap - card.size.y
		if y < _style.px(20):
			y = pos.y + gap
			if y + card.size.y > _area.y - _style.px(20):
				x = pos.x + gap if pos.x < _area.x / 2 else pos.x - gap - card.size.x
				y = pos.y - card.size.y / 2
		card.position = _clamp_panel(Vector2(x, y), card.size)
	if not ui.visible:
		return
	if not _panel_placed:
		var gap := _style.px(86)
		var x := pos.x - ui.size.x - gap
		if x < 16 and pos.x < _area.x / 2:
			x = pos.x + gap
		ui.position = Vector2(x, pos.y + _style.px(64) - ui.size.y)
	ui.position = _clamp_panel(ui.position, ui.size)

func _clamp_panel(pos: Vector2, dimensions: Vector2) -> Vector2:
	var margin := Vector2.ONE * _style.px(20)
	return pos.clamp(margin, (_area - dimensions - margin).max(margin)).round()

func _clamp_pet(pos: Vector2) -> Vector2:
	var edge := Vector2.ONE * _style.px(78)
	# 工作面板通常占据靠内的一侧，给外侧的锄头留出摆动空间。
	if ui.page == "work" and not _panel_placed:
		edge.x = _style.px(FARM_REACH)
	elif _routine == "sleep" and art.visible:
		edge.x = _style.px(94)
	if _tilling_active:
		pos.y = maxf(pos.y, _style.px(89))
	return pos.clamp(edge, (_area - edge).max(edge))

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and ui.visible:
		ui.hide_window()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _drag != "":
		if _drag == "panel":
			_panel_placed = true
			ui.position = _clamp_panel(event.position - _offset, ui.size)
		else:
			var target: Vector2 = event.position - _offset
			if _moved or target.distance_to(pet_body.position) > _style.px(6):
				if not _moved:
					_put_away_hoe()
					art.set_dragging(true)
				_moved = true
				pet_body.position = _clamp_pet(target)
				_reposition()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton:
		_mouse_button(event)

func _mouse_button(event: InputEventMouseButton) -> void:
	var pos := event.position
	if not event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT and _drag != "":
			var clicked := _drag == "pet" and not _moved
			if _drag == "pet" and _moved:
				art.set_dragging(false)
				effects.burst("land")
			_drag = ""
			if clicked:
				if _farm_mode != Farm.Mode.CONTINUOUS:
					art.wave()
					_react("happy", "bounce")
				if ui.page == "chat":
					ui.hide_window()
				else:
					ui.open("chat")
			elif not ui.visible:
				_idle()
			_update_passthrough()
			get_viewport().set_input_as_handled()
		return
	if ui.visible and ui.get_rect().has_point(pos):
		var local := pos - ui.position
		if event.button_index == MOUSE_BUTTON_LEFT and local.y < _style.px(96) and (local.x < _style.px(275) or local.y > _style.px(44)):
			_drag = "panel"
			_offset = local
			get_viewport().set_input_as_handled()
		return
	if ui.work.mini.visible and ui.work.mini.get_rect().has_point(pos):
		return
	var on_tool := tilling.visible and Rect2(18, -54, 95, 121).has_point(tilling.to_local(pos))
	if on_tool or pos.distance_to(pet_body.position) <= _style.px(80) or (_sprite.visible and _sprite.get_rect().has_point(_sprite.to_local(pos))):
		_end_greeting()
		if event.button_index == MOUSE_BUTTON_LEFT:
			_drag = "pet"
			_offset = pos - pet_body.position
			_moved = false
			_stop()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			ui.show_menu(_paused, _maximized, _farm_mode == Farm.Mode.CONTINUOUS)
		get_viewport().set_input_as_handled()
	elif _greeting.visible and _greeting.get_rect().has_point(pos):
		ui.open("chat")
	elif ui.visible and event.button_index == MOUSE_BUTTON_LEFT:
		ui.hide_window()

func _process(delta: float) -> void:
	if _in_tray or (_native and get_window().mode == Window.MODE_MINIMIZED):
		return
	if _tilling_active:
		_farm_clock += delta * _tilling_speed
		_farm_frame_time += delta
		if _farm_frame_time >= 1.0 / 30.0:
			_farm_frame_time = fmod(_farm_frame_time, 1.0 / 30.0)
			_farm_frame()
	elif _sprite.visible and _routine != "work" and _drag != "pet" and not (_jump and _jump.is_running()):
		_rest_clock = fmod(_rest_clock + delta, TAU * 10)
		var asleep := _routine == "sleep"
		var breath := sin(_rest_clock * (1.1 if asleep else 1.7))
		_sprite.rotation = (-0.18 if asleep else -0.035) + 0.013 * breath
		_sprite.position = Vector2(0, (8.0 if asleep else 4.0) + 1.2 * breath)
	if not _velocity.is_zero_approx():
		var next := pet_body.position + _velocity * delta
		pet_body.position = _clamp_pet(next)
		if next.x != pet_body.position.x:
			_velocity.x *= -1
		if next.y != pet_body.position.y:
			_velocity.y *= -1
		art.scale.x = -1.0 if _velocity.x < 0 else 1.0
	_update_passthrough()

func _routine_changed(state: String, speed: float) -> void:
	_tilling_speed = speed
	if _routine != state:
		_routine = state
		_rest_clock = 0.0
		_sprite.rotation = 0.0
		if not (_jump and _jump.is_running()):
			_sprite.position = Vector2.ZERO
		_idle()
		art.set_routine(state)
		effects.sleep(state == "sleep" and _sprite.visible)
		_last_pet = Vector2(-100, -100)
		if state == "sleep":
			pet_body.position = _clamp_pet(pet_body.position)
			_reposition()
	_sync_tilling()

func _sync_tilling() -> void:
	var card_open := ui.work.farm.is_visible_in_tree() or ui.work.mini_farm.is_visible_in_tree()
	var enabled := _farm_mode == Farm.Mode.CONTINUOUS or (_farm_mode == Farm.Mode.AUTO and card_open)
	var active := enabled and _routine == "work"
	if _tilling_active == active:
		return
	_tilling_active = active
	if active:
		_stop()
		pet_body.position = _clamp_pet(pet_body.position)
		_farm_clock = Farm.REST
		_farm_frame_time = 0.0
		_farm_frame()
	else:
		_put_away_hoe()
		ui.work.farm.set_loop_frame(-1.0, 0)
		ui.work.mini_farm.set_loop_frame(-1.0, 0)
		_idle()

func _toggle_tilling() -> void:
	if _farm_mode == Farm.Mode.CONTINUOUS:
		_farm_mode = Farm.Mode.STOPPED
	else:
		_farm_mode = Farm.Mode.CONTINUOUS
	ui.work.farm.set_farm_mode(_farm_mode)
	ui.work.mini_farm.set_farm_mode(_farm_mode)
	_sync_tilling()

func _farm_frame() -> void:
	var stroke := floori(_farm_clock)
	var phase := _farm_clock - stroke
	var elapsed := phase if stroke > 0 else phase - 1.0
	if (_drag == "pet" and _moved) or (_jump and _jump.is_running()):
		elapsed = -1.0
		stroke = 0
	else:
		_till(phase, elapsed, stroke)
	if ui.work.farm.is_visible_in_tree():
		ui.work.farm.set_loop_frame(elapsed, stroke)
	elif ui.work.mini_farm.is_visible_in_tree():
		ui.work.mini_farm.set_loop_frame(elapsed, stroke)

func _till(phase: float, elapsed: float, stroke: int) -> void:
	var pos := pet_body.position
	var reach := _style.px(FARM_REACH)
	var card: Control = ui if ui.visible else ui.work.mini
	var cover := card.get_rect() if card.visible else Rect2()
	# 卡片可能压住桌宠中心。比较锄头在两侧实际能露出的面积。
	var right_arc := Rect2(pos - Vector2(0, _style.px(88)), Vector2(reach, _style.px(161)))
	var left_arc := Rect2(right_arc.position - Vector2(reach, 0), right_arc.size)
	var direction := -1.0 if _visible_swing_area(left_arc, cover) - _visible_swing_area(right_arc, cover) > 1.0 else 1.0
	if not tilling.visible or tilling.scale.x != direction:
		_last_pet = Vector2(-100, -100)
		tilling.scale.x = direction
		art.scale.x = direction
	tilling.swing(phase, elapsed, stroke)
	if art.visible:
		art.till(tilling)
	else:
		# 上传的图片没有分层关节，保持原图比例，随挥锄重心移动。
		_sprite.rotation = direction * (0.12 - 0.24 * tilling.lift + 0.05 * tilling.press)
		var shift := 5 - 9 * tilling.lift
		if tilling.action == Tilling.Motion.Action.RAKE:
			shift -= 12 * tilling.crouch
		_sprite.position = Vector2(direction * shift, 3 * tilling.press + 3 * tilling.crouch - tilling.hop)

func _visible_swing_area(arc: Rect2, cover: Rect2) -> float:
	var on_screen := arc.intersection(Rect2(Vector2.ZERO, _area))
	return on_screen.get_area() - on_screen.intersection(cover).get_area()

func _put_away_hoe() -> void:
	if not tilling.visible:
		return
	tilling.hide()
	art.end_tilling()
	_sprite.position = Vector2.ZERO
	_sprite.rotation = 0
	_last_pet = Vector2(-100, -100)

func _update_passthrough() -> void:
	# Windows 同时裁剪多边形以外的绘制区域。只有拖动时需要全窗接收鼠标。
	var rect := Rect2()
	if ui.visible:
		rect = ui.get_rect()
	elif ui.work.mini.visible:
		rect = ui.work.mini.get_rect()
	elif _greeting.visible:
		rect = _greeting.get_rect()
	var pos := pet_body.position
	var dragging := _drag != ""
	if dragging == _last_drag and (dragging or (rect == _last_region and pos.distance_squared_to(_last_pet) < 16)):
		return
	_last_pet = pos
	_last_region = rect
	_last_drag = dragging
	if not _native or _rdp:
		return
	var poly := PackedVector2Array()
	if not dragging:
		var radius := _style.px(98 if _sprite.visible or _routine == "sleep" else 86)
		if effects.is_processing():
			radius = _style.px(118)
		for i in 16:
			poly.append(pos + Vector2.from_angle(i * TAU / 16) * radius)
		if tilling.visible:
			# 增加锄头的弧线、耳尖和飞土范围，收锄后恢复原来的鼠标穿透区。
			for point in [Vector2(-79,-70), Vector2(-55,-88), Vector2(59,-88), Vector2(105,-31),
					Vector2(121,23), Vector2(121,73), Vector2(39,73), Vector2(-75,56)]:
				poly.append(tilling.to_global(point))
			poly = Geometry2D.convex_hull(poly)
			poly.resize(poly.size() - 1)
		if rect.has_area():
			rect = rect.grow(_style.px(20))
			poly = _include_panel(poly, pos, rect)
	get_window().mouse_passthrough_polygon = poly

func _include_panel(pet: PackedVector2Array, pos: Vector2, rect: Rect2) -> PackedVector2Array:
	var panel := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
		rect.end, Vector2(rect.position.x, rect.end.y)])
	var regions := Geometry2D.merge_polygons(pet, panel)
	if regions.size() == 1:
		return regions[0]
	# Windows 只接受一个多边形。面板拖远时仅用一条细线连接两个区域。
	var delta := rect.get_center() - pos
	var side := delta.normalized().orthogonal()
	var end := rect.get_center()
	var bridge := PackedVector2Array([pos + side, end + side, end - side, pos - side])
	var linked := Geometry2D.merge_polygons(pet, bridge)
	if linked.size() == 1:
		regions = Geometry2D.merge_polygons(linked[0], panel)
		if regions.size() == 1:
			return regions[0]
	return Geometry2D.convex_hull(pet + panel)

func _stop() -> void:
	state_timer.stop()
	_velocity = Vector2.ZERO
	art.set_walking(false)

func _idle() -> void:
	_stop()
	if _routine == "work" and not _paused and not _tilling_active and not ui.visible and not ui.work.mini.visible and _drag.is_empty() and not LLMManager.is_busy:
		state_timer.start(randf_range(2.5, 5.0))

func _next_movement() -> void:
	if not _velocity.is_zero_approx():
		_idle()
	elif _routine == "work" and not _paused and not _tilling_active and not ui.visible and not ui.work.mini.visible:
		_velocity = Vector2.RIGHT.rotated(randf() * TAU) * _style.px(105)
		art.set_walking(true)
		state_timer.start(randf_range(1.6, 3.0))

func _effects_changed() -> void:
	_last_pet = Vector2(-100, -100)

func _think(active: bool) -> void:
	art.set_thinking(active)
	effects.think(active and _sprite.visible)
	if active:
		_stop()
	elif not ui.visible:
		_idle()

func _react(emotion: String, action: String) -> void:
	art.react(emotion)
	if emotion in ["happy", "excited"]:
		effects.burst("heart" if emotion == "happy" else "star")
	if action in ["jump", "bounce"]:
		_put_away_hoe()
		if _jump:
			_jump.kill()
		var target: Node2D = art if art.visible else _sprite
		_jump = create_tween()
		_jump.tween_property(target, "position:y", -17.0 if action == "jump" else -8.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_jump.tween_property(target, "position:y", 0.0, 0.19).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

func _action(key: String) -> void:
	# 最小化时保留当前页、编辑内容和迷你模式。
	if key == "minimize":
		if _native:
			_minimize_to_tray()
		return
	if key == "pause":
		_paused = not _paused
	if key == "farm":
		_toggle_tilling()
	ui.hide_window()
	match key:
		"jump": _react("excited", "jump")
		"quit": get_tree().quit()
		"window":
			# 无边框时 Windows 会把最大化状态报告为 WINDOWED。
			_maximized = not _maximized
			if not _maximized:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
				var usable := DisplayServer.screen_get_usable_rect()
				var dims := Vector2i(_style.px(760), _style.px(610)).min(usable.size)
				DisplayServer.window_set_size(dims)
				DisplayServer.window_set_position(usable.position + (usable.size - dims) / 2)
			else:
				DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
