extends Node2D

## 与小布共用身体坐标，朝右绘制。握点同时约束手臂和锄柄，触地帧为 0。
const Art = preload("res://scripts/ui/farm_art.gd")
const Field = preload("res://scripts/ui/farm_landscape.gd")
const Motion = preload("res://scripts/pet/tilling_motion.gd")
const Fx = preload("res://scripts/pet/tilling_effects.gd")
const LENGTH := Motion.LENGTH
const BLADE := Motion.BLADE
const HIT := Motion.HIT
const DIRT := [
	Vector3(-31, 22, 0.82), Vector3(28, 16, 0.72), Vector3(-16, 34, 0.55),
	Vector3(14, 28, 0.48), Vector3(-23, 12, 0.46), Vector3(31, 8, 0.42),
	Vector3(-39, 16, 0.36), Vector3(5, 20, 0.32)
]

var hoe: Transform2D
var phase := 0.0
var action := Motion.Action.DIG
var lift := 0.0
var hop := 0.0
var press := 0.0
var crouch := 0.0
var _elapsed := 0.0
var _stroke := 0
var _parts: Dictionary

func _ready() -> void:
	texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	z_index = 2
	hide()

func hand(index: int) -> Vector2:
	return hoe * Vector2(28 * index, 0)

func swing(t: float, elapsed: float, stroke: int) -> void:
	phase = t
	_elapsed = elapsed
	_stroke = stroke
	action = Motion.action_for(stroke)
	hoe = Motion.hoe_pose(t, action)
	press = sin(PI * minf(t / 0.18, 1.0))
	crouch = smoothstep(0.19, 0.31, t) - smoothstep(0.31, 0.44, t)
	lift = smoothstep(0.11, 0.54, t) - smoothstep(0.68, 1.0, t)
	var airborne := smoothstep(0.39, 0.60, t) - smoothstep(0.64, 0.92, t)
	hop = airborne * 8
	match action:
		Motion.Action.RAKE:
			lift = 0.38 * (smoothstep(0.47, 0.71, t) - smoothstep(0.81, 1.0, t))
			crouch = smoothstep(0.0, 0.18, t) - smoothstep(0.48, 0.73, t)
			hop = 0.0
		Motion.Action.DOUBLE:
			lift = (HIT.y - (hoe * BLADE).y) / 96.0
			hop = 4.8 * lift
			press += sin(PI * clampf((t - Motion.SECOND_HIT) / 0.14, 0, 1))
			crouch = 0.0
		Motion.Action.HEAVY:
			lift = smoothstep(0.27, 0.64, t) - smoothstep(0.74, 1.0, t)
			hop = 15 * (smoothstep(0.43, 0.65, t) - smoothstep(0.71, 0.96, t))
	if Motion.action_for(stroke - 1) == Motion.Action.HEAVY and t < 0.18:
		press *= 1.55
	show()
	queue_redraw()

func _part(key: String, pivot: Vector2, at: Vector2, angle := 0.0, stretch := Vector2.ONE, alpha := 1.0) -> void:
	var texture: Texture2D = _parts[key]
	draw_set_transform(at, angle, stretch)
	draw_texture_rect(texture, Rect2(-pivot, texture.get_size() / Art.SCALE), false, Color(1, 1, 1, alpha))

func _draw() -> void:
	if _parts.is_empty():
		_parts = Art.parts()
	var heave := sin(PI * clampf(_elapsed / 0.34, 0.0, 1.0))
	var secondary := action == Motion.Action.DOUBLE and phase >= Motion.SECOND_HIT
	var second_age := phase - Motion.SECOND_HIT
	if secondary:
		heave += 0.60 * sin(PI * clampf(second_age / 0.22, 0.0, 1.0))
	_part("furrow", Vector2(24, 8), HIT - Vector2(4 * heave, 0), 0, Vector2(1.34, 1.2 + 0.55 * heave))
	Fx.draw_ground(self, action, phase, HIT, hoe * BLADE)
	var hit_kind := Motion.action_for(_stroke - 1)
	var ripple := clampf(((second_age if secondary else _elapsed) - 0.03) / 0.58, 0.0, 1.0)
	var lean := sin(TAU * ripple * 1.5) * (1.0 - ripple)
	lean *= 0.65 if secondary else (1.55 if hit_kind == Motion.Action.HEAVY else 1.0)
	draw_set_transform(HIT + Vector2(21, 0), 0.12 + 0.47 * lean, Vector2(1.35, 1.38 + 0.3 * lean))
	draw_texture_rect(Field.seedling(false), Rect2(-11, -13, 22, 16), false)
	if _elapsed > 0 and _elapsed < 0.38:
		var p := _elapsed / 0.38
		for side in [-1, 1]:
			var at := HIT + Vector2(side * (8 + 21 * p), -10 * p)
			_part("dust", Vector2(13, 11), at, 0.14 * side, Vector2.ONE * (0.4 + 0.62 * p), 1 - p)
	_trail()
	_part("hoe", Vector2(73, 6), hoe.origin, hoe.get_rotation(), Vector2(-LENGTH, LENGTH))
	for i in 2:
		_part("paw", Vector2(8, 8), hand(i), hoe.get_rotation() * 0.5, Vector2.ONE * 1.27)
	if _elapsed >= 0.0 and _elapsed < 0.68:
		_spray(_elapsed)
		Fx.draw_hit(self, hit_kind, _elapsed, HIT, _stroke, false)
	if secondary:
		Fx.draw_hit(self, action, second_age, Motion.SECOND_POINT, _stroke, true)

func _trail() -> void:
	if phase >= 0.76:
		_blade_trail(action, phase, 1.0)
	elif phase <= 0.1 and _elapsed >= 0:
		_blade_trail(Motion.action_for(_stroke - 1), phase + 1.0, 1.0)
	elif action == Motion.Action.DOUBLE and phase > 0.28 and phase < 0.54:
		_blade_trail(action, phase, Motion.SECOND_HIT)

func _blade_trail(kind: Motion.Action, end: float, contact: float) -> void:
	var start := maxf(contact - 0.24, end - 0.16)
	var fade := smoothstep(contact - 0.24, contact - 0.09, end) * (1.0 - smoothstep(contact, contact + 0.10, end))
	draw_set_transform(Vector2.ZERO)
	for offset in [-6.0, 2.0]:
		var blade := BLADE + Vector2(offset, -3)
		var points := PackedVector2Array()
		var colors := PackedColorArray()
		for i in 10:
			var p := i / 9.0
			points.append(Motion.hoe_pose(lerpf(start, minf(end, contact), p), kind) * blade)
			colors.append(Color(1, 1, 0.84, p * fade))
		draw_polyline_colors(points, colors, 3.6 if offset < 0 else 1.6, true)

func _spray(t: float) -> void:
	Art.draw_clods(self, HIT, 1.0, DIRT, _stroke, t)
	if t < 0.16:
		var p := t / 0.16
		draw_set_transform(HIT - Vector2(0, 3))
		for side in [-1, 1]:
			var dir := Vector2(side, -0.66)
			draw_line(dir * (5 + 17 * p), dir * (16 + 6 * p), Color("#fff3a5"), 3.2 * (1 - p), true)
	if _stroke % 2 == 0:
		for i in 2:
			var p := (t - 0.05 * i) / 0.28
			if p > 0 and p < 1:
				var at := Vector2(-45 - (18 + 8 * i) * p, -20 + i * 8 - 38 * p * (1 - p))
				_part("drop", Vector2(5, 7), at, -0.6 - i * 0.5, Vector2.ONE * sin(p * PI) * (1.05 - i * 0.24))
