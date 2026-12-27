extends Node2D

## 短暂的情绪反馈。效果结束即停止更新，避免空闲时持续重绘。
signal bounds_changed

var _heart := PackedVector2Array([
	Vector2(0, -3.5), Vector2(2, -5.5), Vector2(5, -5.7), Vector2(7.2, -4),
	Vector2(7.8, -1.3), Vector2(6.7, 1.5), Vector2(0, 8), Vector2(-6.7, 1.5),
	Vector2(-7.8, -1.3), Vector2(-7.2, -4), Vector2(-5, -5.7), Vector2(-2, -5.5)
])
var _star := PackedVector2Array([
	Vector2(0, -9), Vector2(2.3, -2.3), Vector2(8, 0), Vector2(2.3, 2.3),
	Vector2(0, 9), Vector2(-2.3, 2.3), Vector2(-8, 0), Vector2(-2.3, -2.3)
])
var _elapsed := 0.0
var _event := ""
var _thinking := false
var _sleeping := false

func _ready() -> void:
	set_process(false)

func burst(event: String) -> void:
	_event = event
	_elapsed = 0.0
	_refresh()

func think(active: bool) -> void:
	_thinking = active
	_event = ""
	_elapsed = 0.0
	_refresh()

func sleep(active: bool) -> void:
	if _sleeping != active:
		_sleeping = active
		_refresh()

func _refresh() -> void:
	set_process(_thinking or _sleeping or _event != "")
	bounds_changed.emit()
	queue_redraw()

func _process(delta: float) -> void:
	_elapsed += delta
	if not _event.is_empty() and _elapsed > (0.42 if _event == "land" else 0.98):
		_event = ""
		_refresh()
	else:
		queue_redraw()

func _draw() -> void:
	if _event == "land":
		var t := minf(1, _elapsed / 0.42)
		for i in 6:
			var dx := (1.0 if i % 2 == 0 else -1.0) * (29 + t * (24 + 4 * i))
			var y := 58 - sin(t * PI) * (6 + i * 2)
			draw_circle(Vector2(dx, y), 4.5 * (1.0 - t), Color(1, 0.74, 0.37, 0.95 - t * 0.9), true, -1, true)
	elif _event != "":
		for i in 5:
			var t := clampf((_elapsed - 0.055 * i) / 0.74, 0.0, 1.0)
			var side := 1.0 if i % 2 == 0 else -1.0
			var x := side * (32 + (i % 3) * 9 + t * 16)
			var y := -31.0 - (i % 3) * 9 - t * (60 - 7 * (i % 3))
			var amount := smoothstep(0, 0.25, t) * (1.0 - smoothstep(0.60, 1, t))
			if amount < 0.01:
				continue
			var heart := _event == "heart" and i < 2
			var size := amount * (1.22 if heart else 0.77)
			draw_set_transform(Vector2(x, y), side * (0.21 if heart else t * 1.75), Vector2.ONE * size)
			var shape := _heart if heart else _star
			draw_colored_polygon(shape, Color("#a84236") if heart else Color("#cd7428"))
			draw_set_transform(Vector2(x, y), side * (0.21 if heart else t * 1.75), Vector2.ONE * size * 0.74)
			draw_colored_polygon(shape, Color("#ff7b83") if heart else Color("#fff097"))
			if heart:
				draw_circle(Vector2(-4, -2), 1.45, Color("#ffe9d9"))
	elif _thinking:
		var mid := Vector2(22, -87 + 2 * sin(_elapsed * 4.0))
		draw_circle(mid + Vector2(-14, 15), 3.4, Color("#fff5df"), true, -1, true)
		draw_line(mid - Vector2(12, 0), mid + Vector2(12, 0), Color("#864529"), 23, true)
		for dir in [-1, 1]:
			draw_circle(mid + Vector2(12 * dir, 0), 11.5, Color("#864529"), true, -1, true)
		draw_line(mid - Vector2(12, 0), mid + Vector2(12, 0), Color("#fff5df"), 20, true)
		for dir in [-1, 1]:
			draw_circle(mid + Vector2(12 * dir, 0), 10, Color("#fff5df"), true, -1, true)
		for i in 3:
			var rise := maxf(0, sin(_elapsed * 6.0 - i * 0.9))
			draw_circle(mid + Vector2(9 * (i - 1), 1.5 - 4 * rise), 2.3 + 0.55 * rise, Color("#ce5b21"), true, -1, true)
	elif _sleeping:
		for i in 2:
			var p := fposmod(_elapsed * 0.45 + i * 0.5, 1.0)
			var at := Vector2(29 + 17 * p, -36 - 24 * p)
			var ink := Color("#55486b")
			ink.a = sin(PI * p)
			draw_string_outline(ThemeDB.fallback_font, at, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 3, Color(Color.WHITE, ink.a))
			draw_string(ThemeDB.fallback_font, at, "z", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
