extends RefCounted

## 桌宠和工作时钟共用的农具、作物和粒子。
const SCALE := 3.0
const INK := "#292b49"
const DEFS := """
<defs>
<linearGradient id="cream" x2=".25" y2="1"><stop stop-color="#fffdf0"/><stop offset="1" stop-color="#ffdfa8"/></linearGradient>
<linearGradient id="steel" x1=".2" y1="0" x2=".55" y2="1"><stop stop-color="#475475"/><stop offset=".85" stop-color="#a1b7ca"/><stop offset="1" stop-color="#f5faff"/></linearGradient>
<linearGradient id="gold" x1="0" y1="0" x2=".42" y2="1"><stop stop-color="#fff699"/><stop offset=".5" stop-color="#ffcb33"/><stop offset="1" stop-color="#ff8315"/></linearGradient>
</defs>"""

const PARTS := {
	"sunflower": [38, 55, """
<ellipse cx="19" cy="51" rx="12" ry="2.7" stroke="none" fill="#6a402b" opacity=".52"/>
<g stroke="#265e42" stroke-width="2.1">
 <path fill="#88c73f" d="M17 50Q19 37 15 21L20 20Q23 34 21 50Q19 52 17 50Z"/>
 <path fill="#6db947" d="M19 45Q4 43 3 32Q16 31 19 45ZM20 42Q22 28 35 30Q34 40 20 42Z"/>
 <path stroke="#c5ed54" d="M8 35l6 5M25 37l6-4"/>
</g>
<g transform="translate(19 17)" stroke-width="1.8">
 <path fill="#ffc032" stroke="#a05021" d="M-5-10Q0-21 5-10Q16-15 11-4Q22 0 11 5Q16 15 5 10Q0 22-5 10Q-16 15-11 5Q-22 0-11-4Q-16-15-5-10Z"/>
 <path stroke="#ffef80" d="M-8-6l-1-2M-1-10l1-2M-11 1h-2M7-7l1-1"/>
 <circle r="8.2" fill="#984d2e" stroke="#763423"/>
 <path stroke="#ef9c49" d="M-5-2l2-2M1-5h1M-3 1h.2M2 0h.2M0 4h.2M5 2h.1"/>
</g>"""],
	"drop": [10, 14, """
<path d="M5 13Q-1 7 2 3Q5 0 8 3Q11 7 5 13Z" stroke="#295389" stroke-width="1.6" fill="#60dafa"/>
<path d="M4 4l-1 2" stroke="#fff" stroke-width="1.8"/>"""],
	"paw": [16, 16, """
<path fill="url(#cream)" stroke-width="2.1" d="M2 8Q3 1 9 2Q16 3 14 10Q13 15 6 14Q1 13 2 8Z"/>
<path d="M4.5 11l1-2m2 3 1-2" stroke="#c88453" stroke-width="1.45"/>"""],
	"hoe": [90, 29, """
<path d="M7 3H84Q89 6 84 9H7Z" fill="#c67d3e" stroke-width="2.2"/>
<path d="M16 5L83 5" stroke="#ffc97e" stroke-width="1.6"/>
<path d="M15 3l1 6m3-6 1 6" stroke="#7c4935" stroke-width="1.8"/>
<path d="M5 4L12 4L13 13L19 23Q10 26 2 24L6 13Z" fill="url(#steel)" stroke-width="2.4"/>
<path d="M4 22L16 21" stroke="#f1f9fc" stroke-width="2"/>
<path d="M3 4Q3 1 13 2L14 9Q7 11 3 9Z" fill="#747f97" stroke-width="2"/>
<path stroke="#ccdfed" stroke-width="1.5" d="M6 4h3"/>"""],
	"furrow": [48, 15, """
<ellipse cx="24" cy="9" rx="23" ry="4.5" stroke="none" fill="#703326" opacity=".5"/>
<path d="M2 9Q5 4 11 5Q16 -1 22 5Q30 7 34 3Q40 2 41 6Q46 5 46 9Q24 14 2 9Z" stroke="#893e27" stroke-width="1.6" fill="#b96033"/>
<path d="M10 8Q18 4 25 7Q32 5 39 7Q34 12 22 11Q13 11 10 8Z" stroke="none" fill="#683125"/>
<path d="M6 7l4 -1m4 -1q2 -2 4 -1m16 1l3 -1m4 4h2" stroke="#ffb865" stroke-width="1.7"/>
<path d="M12 11q6 -3 11 0q4 -4 9 -1l3 2q-11 4 -23 -1Z" stroke="none" fill="#ce753b"/>
<path d="M15 11h3m8 0l3 -1" stroke="#ffb865" stroke-width="1.5"/>"""],
	"clod": [12, 11, """
<path d="M1 6L3 2Q6 0 9 2L11 6L8 10L3 9Z" fill="#af572e" stroke="#6e3525" stroke-width="1.6"/>
<path d="M3 5L4 3L7 2.7L9 4L5 4.8L4 6Z" fill="#ffb365" stroke="none"/>"""],
	"dust": [26, 15, """
<path d="M2 12Q0 6 6 7C6 0 16 -1 18 6Q26 5 25 12Q15 16 2 12Z" fill="#ffda94" stroke="none"/>
<path d="M8 7Q9 3 13 4M19 8l2 1" stroke="#fff2c0" stroke-width="1.8"/>"""],
	"raked_soil": [39, 11, """
<path stroke="none" fill="#713b2b" d="M1 6Q4 4 9 5L18 3Q25 2 38 4Q29 5 23 5L10 8Q5 8 1 6Z"/>
<path stroke="none" fill="#ac6035" d="M1 6L10 7L22 5Q29 4 37 5Q32 8 22 8L10 10Q4 10 1 6Z"/>
<path stroke="#f6b968" stroke-width="1.3" d="M4 8l5 .2m3-.4 5-1.1m9-1.2 7-.5"/>
<path stroke="#47969a" stroke-width="1.1" opacity=".73" d="M14 5.6l4-.8m5-.7 3-.3"/>"""],
	"loose_leaf": [16, 11, """
<path fill="#9dce44" stroke="#416335" stroke-width="1.35" d="M1 8Q4 0 14 1Q14 8 5 9L2 9Z"/>
<path stroke="none" fill="#63963a" d="M3 8Q9 7 13 2Q12 9 3 8Z"/>
<path stroke="#e4ee7d" stroke-width="1.1" d="M3 7.7Q7 4 11 3"/>
<path stroke="#58603b" stroke-width="1.1" d="M1 10l2-2"/>"""],
	"field_stone": [16, 12, """
<path d="M1 7L4 3L10 1L15 6L12 10L6 11L2 9Z" fill="#a1aaa6" stroke="#4c5656" stroke-width="1.4"/>
<path d="M2 7L5 3.5L10 2L8 6Z" fill="#dde0cf" stroke="none"/>
<path d="M8 6L14 6L11 9L5 10Z" fill="#697a79" stroke="none"/>"""],
	"soil_wave": [18, 12, """
<path fill="#ca843d" stroke="none" d="M2 1Q14 2 17 6Q18 9 3 11Q13 8 13 6Q11 3 2 1Z"/>
<path stroke="#ffe4a2" stroke-width="1.5" d="M5 2q9 1.8 11 4.7M12.5 8.4l-4 1.2"/>"""],
	"grain": [10, 14, """
<path fill="#efad42" stroke="#87522c" stroke-width="1.3" d="M3 12C0 9 2 3 8 1C10 6 8 12 4 13Z"/>
<path d="M3.1 9Q4 5 7 3" stroke="#fff0a5" stroke-width="1.4"/>
<path d="M5.4 10.5l1.8-3" stroke="#bf7035" stroke-width="1.1"/>"""],
	"coin": [26, 26, """
<circle cx="13" cy="13" r="11.7" fill="url(#gold)" stroke="#97461e" stroke-width="2.1"/>
<circle cx="13" cy="13" r="8.8" stroke="#fff6a2" stroke-width="1.5"/>
<path stroke="#a45110" stroke-width="2.3" d="M9 8l4 5 4-5M9 13h8m-8 3h8m-4-3v6"/>
<path stroke="#fff" d="M5 10Q6 6 10 5" stroke-width="2.5"/>"""],
}

static var _cache := {}

static func parts() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	for key in PARTS:
		var spec: Array = PARTS[key]
		var doc := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % [spec[0], spec[1], spec[0], spec[1]]
		doc += DEFS + '<g fill="none" stroke="' + INK + '" stroke-linecap="round" stroke-linejoin="round" stroke-width="2.8">' + spec[2] + '</g></svg>'
		var img := Image.new()
		if img.load_svg_from_string(doc, SCALE) != OK:
			push_error("无法生成耕地部件 " + key)
			continue
		img.fix_alpha_edges()
		img.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache

## 两处翻土共用一次抛起和一次小回弹，画布分别提供落点和尺度。
static func draw_clods(canvas: CanvasItem, at: Vector2, zoom: float, dirt: Array,
		stroke: int, t: float, tint := Color.WHITE) -> void:
	var clod: Texture2D = parts()["clod"]
	var bounds := Rect2(Vector2(-6, -6), clod.get_size() / SCALE)
	for i in dirt.size():
		var lump: Vector3 = dirt[i]
		var speed := 1.0 + 0.10 * sin(i * 3.7 + stroke * 2.2)
		var flight := 0.065 * sqrt(lump.y) * speed
		var age := t - 0.016 * (i % 4)
		if age < 0 or age >= flight + 0.17:
			continue
		var p := minf(age / flight, 1.0)
		var bounce := maxf(0.0, (age - flight) / 0.17)
		var x := lump.x * (p * speed + 0.10 * bounce)
		var y := (i % 3 - 1) * 3 * p - 4 * lump.y * speed * speed * p * (1 - p) - 16 * bounce * (1 - bounce)
		var radius := lump.z * (1 - smoothstep(0.05, 0.17, age - flight))
		canvas.draw_set_transform(at + Vector2(x, y) * zoom, i + signf(x) * age * 12, Vector2.ONE * radius * zoom)
		canvas.draw_texture_rect(clod, bounds, false, tint)
