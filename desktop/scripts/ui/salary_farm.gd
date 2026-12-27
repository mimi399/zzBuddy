extends Control

## 田地跟随自动或持续耕地的动作，金币与金额按工作时钟的节拍更新。
signal continuous_toggled()

enum Mode { AUTO, CONTINUOUS, STOPPED }

const Art = preload("res://scripts/ui/farm_art.gd")
const Field = preload("res://scripts/ui/farm_landscape.gd")
const Motion = preload("res://scripts/pet/tilling_motion.gd")
const SIZE := Vector2(192, 116)
const HIT := Vector2(96, 99)
const REST := 0.23
const SETTLE := 0.68
const CLOUD := Color("#ffedaa")
const TAP_POINT := HIT + Motion.SECOND_POINT - Motion.HIT
# 每块土的水平距离、抛起高度和大小。左右错开，给金币留出上升空间。
const DIRT := [
	Vector3(-31, 19, 0.75), Vector3(26, 26, 0.82), Vector3(-17, 13, 0.52),
	Vector3(42, 13, 0.58), Vector3(10, 36, 0.52), Vector3(-36, 30, 0.4),
	Vector3(34, 34, 0.36), Vector3(-28, 9, 0.38), Vector3(18, 15, 0.47),
]
const TAP_DIRT := [Vector3(-18, 15, 0.7), Vector3(15, 12, 0.55), Vector3(8, 22, 0.42), Vector3(-7, 8, 0.48)]
const RAKED_DIRT := [Vector3(-34, 9, 0.68), Vector3(-19, 7, 0.5), Vector3(-26, 13, 0.45), Vector3(8, 6, 0.48)]
var _parts: Dictionary
var _field: Texture2D
var _seedling: Texture2D
var _font: Font
var _scale := 1.0
var _origin := Vector2.ZERO
var _age := 0.0
var _mode := Mode.AUTO
var _loop_elapsed := -1.0
var _loop_stroke := 0
var _last_hit := false
var _last_frame := -1
var _tiny := false
var _routine_hint := ""
var _gain := ""
var _coin := false
var _palette_night := false

func setup(bold: Font, width: float, tiny := false) -> void:
	_font = bold
	_tiny = tiny
	custom_minimum_size = Vector2(width, roundf(width * SIZE.y / SIZE.x))
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mouse_filter = MOUSE_FILTER_IGNORE if tiny else MOUSE_FILTER_STOP
	if not tiny:
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		_update_hint()
	visibility_changed.connect(_visibility)
	_visibility()

func set_night(night: bool) -> void:
	_palette_night = night
	_field = null
	if is_visible_in_tree():
		queue_redraw()

func set_farm_mode(value: Mode) -> void:
	_mode = value
	_loop_elapsed = -1.0
	_update_hint()
	if is_visible_in_tree():
		queue_redraw()

func set_loop_frame(elapsed: float, stroke: int) -> void:
	if not is_visible_in_tree():
		return
	if elapsed == _loop_elapsed and stroke == _loop_stroke:
		return
	_loop_elapsed = elapsed
	_loop_stroke = stroke
	queue_redraw()

func _visibility() -> void:
	if not is_visible_in_tree():
		_loop_elapsed = -1.0
		_last_hit = false
		_gain = ""
		_coin = false
	set_process(is_visible_in_tree() and _coin)
	if is_visible_in_tree():
		queue_redraw()

func tick(working: bool, coin: bool, gain: String, routine: String) -> void:
	if not is_visible_in_tree():
		return
	if not _tiny:
		match routine:
			"sleep": _routine_hint = "夜间计薪中，小布正在睡觉" if working else "小布正在睡觉（22:00–07:00）"
			"rest": _routine_hint = "小布正在休息"
			_: _routine_hint = ""
		_update_hint()
	_last_hit = not working and coin
	_age = 0.0
	_last_frame = -1
	_coin = coin
	_gain = gain
	set_process(coin)
	queue_redraw()

func _update_hint() -> void:
	if _tiny:
		return
	var toggle := "已开启，工作时段自动耕地。点击关闭" if _mode == Mode.CONTINUOUS else "点击开启持续耕地，工作时段自动挥锄"
	tooltip_text = toggle if _routine_hint.is_empty() else _routine_hint + "\n" + toggle

func _gui_input(event: InputEvent) -> void:
	if _tiny:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		accept_event()
		continuous_toggled.emit()

func _process(delta: float) -> void:
	_age += delta
	if _age >= 0.9:
		_last_hit = false
		_coin = false
		_gain = ""
		set_process(false)
	# 以帧号限速，给浮点累积留出余量，避免在 30 / 60 Hz 下定期漏帧。
	var frame := floori(_age * 30.0 + 0.0001)
	if frame != _last_frame or not is_processing():
		_last_frame = frame
		queue_redraw()

func _transform(at := Vector2.ZERO, angle := 0.0, stretch := Vector2.ONE) -> void:
	draw_set_transform(_origin + at * _scale, angle, stretch * _scale)

func _part(id: String, pivot: Vector2, tint := Color.WHITE) -> void:
	var tex: Texture2D = _parts[id]
	draw_texture_rect(tex, Rect2(-pivot, tex.get_size() / Art.SCALE), false, tint)

func _draw() -> void:
	if size.x < 1 or size.y < 1 or _font == null:
		return
	if not _field:
		_field = Field.texture(_palette_night)
		_seedling = Field.seedling(_palette_night)
	if _parts.is_empty():
		_parts = Art.parts()
	_scale = minf(size.x / SIZE.x, size.y / SIZE.y)
	_origin = (size - SIZE * _scale) / 2.0
	_transform()
	draw_texture_rect(_field, Rect2(Vector2.ZERO, SIZE), false)
	_draw_field_motion()
	if _coin:
		_payout(_age)
	if not _tiny:
		_transform(Vector2(19, 19))
		draw_circle(Vector2.ZERO, 12.0, Color("#253656bb"), true, -1, true)
		if _mode == Mode.CONTINUOUS:
			draw_rect(Rect2(-5, -5, 3.5, 10), Color.WHITE)
			draw_rect(Rect2(1.5, -5, 3.5, 10), Color.WHITE)
		else:
			draw_colored_polygon(PackedVector2Array([Vector2(-3,-6), Vector2(6,0), Vector2(-3,6)]), Color.WHITE)

func _draw_field_motion() -> void:
	var elapsed := _loop_elapsed
	var stroke := _loop_stroke
	if elapsed <= -1.0 or _mode == Mode.STOPPED:
		_ground(SETTLE, 1.0, SETTLE, 0.0)
		return
	# 本拍起点承接上一锄的落地，轻点的第二击和横耙则属于正在挥动的一锄。
	var landed := Motion.action_for(stroke - 1)
	var action := Motion.action_for(stroke)
	var power := 1.0
	var dirt := DIRT
	match landed:
		Motion.Action.HEAVY: power = 1.27
		Motion.Action.DOUBLE:
			power = 0.76
			dirt = TAP_DIRT
		Motion.Action.RAKE:
			power = 0.84
			dirt = RAKED_DIRT
	var main_age := elapsed if elapsed >= 0.0 else SETTLE
	var tap_age := SETTLE
	var raking := 0.0
	if elapsed < 1.0:
		var phase := 1.0 + elapsed if elapsed < 0.0 else minf(elapsed, 1.0)
		if action == Motion.Action.DOUBLE and phase >= Motion.SECOND_HIT:
			tap_age = phase - Motion.SECOND_HIT
		elif action == Motion.Action.RAKE:
			raking = _rake_marks(phase)
	_ground(main_age, power, tap_age, raking)
	if main_age < SETTLE:
		_spray(main_age, stroke, HIT, power, dirt)
	if tap_age < SETTLE:
		_spray(tap_age, stroke, TAP_POINT, 0.66, TAP_DIRT)

func _rake_marks(phase: float) -> float:
	var pull := smoothstep(0.08, 0.47, phase)
	var fade := 1.0 - smoothstep(0.53, 0.87, phase)
	if pull <= 0.0 or fade <= 0.0:
		return 0.0
	var dark := Color(Field.COLORS.furrow[int(_palette_night)])
	var rim := Color(Field.COLORS.rim[int(_palette_night)])
	dark.a = fade * 0.85
	rim.a = fade * 0.78
	_transform()
	for i in 3:
		var start := HIT + Vector2(17 - i * 4, 3 + 3 * i)
		var end := start + Vector2(-33 - i * 2, 4) * pull
		draw_line(start, end, dark, 2.0, true)
		draw_line(start + Vector2(0, 1.3), end + Vector2(0, 1.3), rim, 1.0, true)
	return sin(PI * pull) * fade

func _wave(age: float, delay: float, duration: float) -> float:
	var p := clampf((age - delay) / duration, 0, 1)
	return sin(TAU * p * 1.5) * (1.0 - p)

func _spark(p: Vector2, radius: float, color: Color) -> void:
	_transform(p, 0.0, Vector2.ONE * maxf(0.01, radius))
	draw_colored_polygon(PackedVector2Array([Vector2(0,-1),Vector2(.24,-.23),Vector2(.89,0),Vector2(.24,.23),Vector2(0,1),Vector2(-.24,.23),Vector2(-.89,0),Vector2(-.24,-.23)]), color)

func _ground(t: float, power: float, tap_age: float, raking: float) -> void:
	var shade := Color("#be9ac4") if _palette_night else Color.WHITE
	# 远近两株向日葵在冲击传来时依次弹动，给中央的金币留出空间。
	for flower: Vector3 in [Vector3(44, 98, 0.79), Vector3(147, 102, 1.0)]:
		var side := signf(flower.x - HIT.x)
		var wave := power * _wave(t, 0.08 * flower.z, 0.56) + 0.58 * _wave(tap_age, absf(flower.x - TAP_POINT.x) * 0.0012, 0.43)
		_transform(Vector2(flower.x, flower.y), side * (-0.055 + wave * 0.18), flower.z * Vector2(1, 1 + wave * 0.10))
		_part("sunflower", Vector2(19, 51), shade)
	var heave := power * sin(PI * minf(t / 0.36, 1.0)) + 0.58 * sin(PI * minf(tap_age / 0.26, 1.0))
	_transform(HIT, 0, Vector2(1.0 + 0.15 * heave, 1.0 + 0.42 * heave))
	_part("furrow", Vector2(24, 8), shade)
	_transform(HIT, -0.11 * heave - 0.27 * raking, Vector2(1.8 - 0.2 * heave, 1.8 + 0.65 * heave))
	draw_texture_rect(_seedling, Rect2(-11, -13, 22, 16), false)
	for plant: Vector3 in Field.PLANTS:
		var distance := plant.x - HIT.x
		var wave := power * _wave(t, absf(distance) * 0.0014, 0.47) * signf(distance)
		var tap_distance := plant.x - TAP_POINT.x
		wave += 0.58 * _wave(tap_age, absf(tap_distance) * 0.0014, 0.38) * signf(tap_distance)
		var lean := wave * (0.54 if absf(distance) < 40 else 0.19)
		_transform(Vector2(plant.x, plant.y), lean, plant.z * Vector2(1, 1 + absf(lean) * 0.6))
		draw_texture_rect(_seedling, Rect2(-11, -13, 22, 16), false)

func _spray(t: float, stroke: int, point: Vector2, power: float, dirt: Array) -> void:
	# 高低不同的土块错时落地，翻滚后再弹起一小段。每锄微调初速。
	var tint := Color("#d1abd0") if _palette_night else Color.WHITE
	if t < 0.42:
		var p := t / 0.42
		var dust := Color("#dfa39c") if _palette_night else Color.WHITE
		for side in [-1, 1]:
			var at := point + Vector2(side * (8 + 26 * p), -8 * p) * power
			_transform(at, 0.14 * side, Vector2.ONE * (0.25 + 0.85 * p) * power)
			_part("dust", Vector2(13, 11), Color(dust, 0.9 * (1.0 - smoothstep(0.12, 0.42, t))))
	Art.draw_clods(self, _origin + point * _scale, _scale * power, dirt, stroke, t, tint)
	if t < 0.18:
		var p := t / 0.18
		_spark(point - Vector2(0, 5), 10.0 * power * (1 - p), CLOUD)
		_transform(point, 0.0, Vector2.ONE * power)
		for side in [-1, 1]:
			var dir := Vector2(side, -0.6)
			draw_line(dir * (7 + 15 * p), dir * (15 + 7 * p), CLOUD, 2.6 * (1 - p), true)

func _payout(age: float) -> void:
	if age <= 0.04 or age >= 0.78:
		return
	var appear := smoothstep(0.04, 0.14, age)
	var fade := 1.0 - smoothstep(0.59, 0.78, age)
	var p := clampf((age - 0.04) / 0.70, 0, 1)
	var at := HIT + Vector2(-7 * sin(TAU * p), -13 - 38 * p - 87 * p * (1.0 - p))
	var spin := 0.26 + 0.74 * absf(cos(TAU * p))
	_transform(at, -0.14 + p * 0.35, Vector2(spin, 1) * maxf(0.01, appear * fade))
	_part("coin", Vector2(13, 13))
	_spark(at + Vector2(10, -9), 5 * appear * fade, Color("#fffde0"))
	_spark(at + Vector2(-12, 6), 3.2 * appear * fade, CLOUD)
	if _gain.is_empty() or age < 0.09:
		return
	var grow := smoothstep(0.09, 0.21, age) + 0.09 * sin(PI * clampf((age - 0.15) / 0.15, 0, 1))
	var width := _font.get_string_size(_gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 36).x
	var s := minf(0.5, 79.0 / width) * grow * fade
	if s < 0.01:
		return
	_transform(Vector2(HIT.x, 21 - 6 * p), 0, Vector2.ONE * s)
	var base := Vector2(-width / 2, 12)
	draw_string_outline(_font, base, _gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, 9, Color("#fff7d9"))
	draw_string(_font, base, _gain, HORIZONTAL_ALIGNMENT_LEFT, -1, 36, Color("#99400d"))
