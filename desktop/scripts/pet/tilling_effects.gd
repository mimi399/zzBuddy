extends RefCounted

const Motion = preload("res://scripts/pet/tilling_motion.gd")
const Art = preload("res://scripts/ui/farm_art.gd")
# 每条轨迹的水平落点与抛物线最高点均以桌宠局部像素计。
const STONES := [Vector2(-32, 25), Vector2(24, 18), Vector2(-13, 34)]
const GRAINS := [Vector2(-20, 14), Vector2(25, 21), Vector2(8, 31)]

static func _piece(canvas: Node2D, key: String, anchor: Vector2, at: Vector2, angle: float, scale: Vector2, alpha: float) -> void:
	var texture: Texture2D = Art.parts()[key]
	canvas.draw_set_transform(at, angle, scale)
	canvas.draw_texture_rect(texture, Rect2(-anchor, texture.get_size() / Art.SCALE), false, Color(1, 1, 1, alpha))

## 横耙的湿土从起点向刃口延伸。收锄时土垄留在原地，松叶继续翻落。
static func draw_ground(canvas: Node2D, action: int, phase: float, at: Vector2, blade: Vector2) -> void:
	if action != Motion.Action.RAKE:
		return
	var length := clampf(at.x - blade.x, 0.0, 35.0) if phase <= 0.47 else 35.0
	var alpha := smoothstep(0.0, 5.0, length) * (1.0 - smoothstep(0.70, 1.0, phase))
	if alpha > 0.01:
		_piece(canvas, "raked_soil", Vector2(38, 5), at + Vector2(1, 3), -0.04, Vector2(length / 38.0, 0.93), alpha)
	var p := (phase - 0.24) / 0.58
	if p > 0 and p < 1:
		var origin := at + Vector2(-11, -2)
		var drift := Vector2(-19 * p + 3.5 * sin(TAU * p), -24 * sin(PI * p) + 3 * p)
		var turn := 0.28 + 0.72 * absf(cos(PI * p * 1.7))
		var fade := smoothstep(0.0, 0.10, p) * (1.0 - smoothstep(0.86, 1.0, p))
		_piece(canvas, "loose_leaf", Vector2(8, 5), origin + drift, -0.85 + 3.2 * p, Vector2(0.82, 0.82 * turn), fade)
	canvas.draw_set_transform(Vector2.ZERO)

## 每次触地独立计时，第二次轻点落在后移的刃口。粒子从锄头开始起身时仍能落稳。
static func draw_hit(canvas: Node2D, action: int, age: float, at: Vector2, stroke: int, secondary: bool) -> void:
	if age < 0 or age >= 0.65:
		return
	match action:
		Motion.Action.HEAVY:
			_heavy_impact(canvas, age, at, stroke)
		Motion.Action.DOUBLE:
			_scatter_grain(canvas, age, at, secondary)
	canvas.draw_set_transform(Vector2.ZERO)

static func _heavy_impact(canvas: Node2D, age: float, at: Vector2, stroke: int) -> void:
	var spread := 1.0 - pow(1.0 - minf(age / 0.39, 1.0), 2.0)
	var opacity := 1.0 - smoothstep(0.19, 0.40, age)
	if opacity > 0:
		for side in [-1, 1]:
			var wave_at := at + Vector2(side * (5 + 21 * spread), 3)
			_piece(canvas, "soil_wave", Vector2(15, 6), wave_at, 0, Vector2(side * (0.5 + 0.66 * spread), 0.55 + 0.41 * spread), opacity)
	for i in STONES.size():
		var p := (age - 0.024 * i) / (0.39 + i * 0.047)
		if p < 0 or p >= 1:
			continue
		var arc: Vector2 = STONES[i]
		var height := arc.y + 2.0 * sin(float(stroke + i))
		var travel := Vector2(arc.x * p, -4.0 * height * p * (1 - p))
		var scale := 0.71 - 0.13 * i
		_piece(canvas, "field_stone", Vector2(8, 6), at + travel, 0.45 * i + signf(arc.x) * p * 4, Vector2.ONE * scale, 1.0 - smoothstep(0.76, 1, p))

static func _scatter_grain(canvas: Node2D, age: float, at: Vector2, secondary: bool) -> void:
	var strength := 0.72 if secondary else 1.0
	var count := 2 if secondary else GRAINS.size()
	for i in count:
		var p := (age - 0.02 * i) / (strength * (0.36 + 0.044 * i))
		if p <= 0 or p >= 1:
			continue
		var arc: Vector2 = GRAINS[i]
		var travel := Vector2(arc.x * p, -4.0 * arc.y * p * (1.0 - p)) * strength
		var scale := strength * (0.6 + i * 0.035)
		_piece(canvas, "grain", Vector2(5, 7), at + travel, -0.65 + arc.x * p * 0.10, Vector2.ONE * scale, 1.0 - smoothstep(0.78, 1.0, p))
