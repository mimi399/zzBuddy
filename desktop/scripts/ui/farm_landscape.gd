extends RefCounted

## 田垄与作物共用 192 × 116 坐标。幼苗单独缓存，方便绕根部摆动。
static var _textures: Dictionary[bool, Texture2D] = {}
static var _seedlings: Dictionary[bool, Texture2D] = {}
const PLANTS := [Vector3(20, 111, 0.96), Vector3(73, 111, 0.72), Vector3(165, 112, 1.0), Vector3(184, 99, 0.57)]

# 每组颜色依次用于白天、夜晚。
const COLORS := {
	"sky": ["#64c4f1", "#192456"],
	"horizon": ["#ffefd2", "#8b87ce"],
	"cloud": ["#fffdf0", "#979bde"],
	"haze": ["#ffe4ba", "#876bb1"],
	"ridge": ["#80cbbb", "#555798"],
	"hill": ["#5dac88", "#3b6682"],
	"hillside": ["#40977b", "#294c71"],
	"pasture": ["#b7df62", "#568975"],
	"rows": ["#fff08d", "#76ad88"],
	"bank": ["#79be44", "#35746b"],
	"leaf": ["#469747", "#1d5368"],
	"sunlit": ["#88cf45", "#4c9276"],
	"stem": ["#296e45", "#153c51"],
	"shoot": ["#c3ec52", "#9adf89"],
	"timber": ["#a46942", "#49314b"],
	"wood": ["#ffd48b", "#b58783"],
	"wall": ["#ffeabe", "#b69caa"],
	"gable": ["#efb774", "#856689"],
	"roof": ["#e85f40", "#ad4262"],
	"tile": ["#aa3f31", "#6a335c"],
	"soil": ["#eda25d", "#9e6a6a"],
	"earth": ["#bf6238", "#663c58"],
	"furrow": ["#954528", "#492f4e"],
	"rim": ["#ffca78", "#c18576"],
	"window": ["#64443c", "#ffe387"],
}

const DAY := """
<circle cx="165" cy="17" r="16" fill="#fff6b3" opacity=".42"/>
<circle cx="165" cy="17" r="11" fill="#ffda62"/>
<path d="M161 10q-3 1-4 5" stroke="#fffaad" stroke-width="2.5" fill="none"/>
<path d="M127 30q2-5 9-5 3-11 16-6 5-1 10 5 12-2 15 6Z" fill="#fff9eb"/>
<path d="M101 16q3 0 5 3 2-3 5-3m-19 6q2 0 3.5 2 1-2 3-2" stroke="#5298bd" stroke-width="1.5" fill="none"/>"""

const NIGHT := """
<circle cx="166" cy="17" r="15" fill="#fff0b4" opacity=".1"/>
<path d="M169 6a11 11 0 1 0 8 16q-8 3-11-5-2-6 3-11" fill="#ffeba6"/>
<path fill="#fff9ce" d="M121 9q0 4 4 4-4 0-4 4 0-4-4-4 4 0 4-4M61 30q0 3 3 3-3 0-3 3 0-3-3-3 3 0 3-3"/>
<path stroke="#ffeab9" stroke-width="2" d="M94 12h.1M109 23h.1M142 8h.1M188 26h.1M149 27h.1M51 36h.1M136 21h.1"/>
<path fill="#827eb6" d="M141 32q1-3 7-3 3-6 10-2 6-2 8 2 6 0 7 3Z"/>"""

const FIREFLIES := """
<path stroke="#ffd16f" opacity=".21" fill="none" stroke-width="7" d="M185 57v1m-12-8v.1"/>
 <g fill="#ffdd71" opacity=".2">
  <circle cx="34" cy="57" r="3.5"/><circle cx="55" cy="65" r="3"/><circle cx="178" cy="76" r="3.5"/>
 </g>
 <path stroke="#ffec94" stroke-width="2.2" d="M34 57h.1m21 8h.1M178 76h.1M29 68h.1"/>"""

const SEEDLING := """
<svg xmlns="http://www.w3.org/2000/svg" width="22" height="16" viewBox="-11 -13 22 16">
<ellipse fill="{furrow}" cy=".5" rx="7" ry="1.8" opacity=".7"/>
<path fill="{stem}" d="M-1 1Q-2-5-8-6q5-4 8 2Q3-12 10-10 9-3 1-2v3Z"/>
<path fill="{shoot}" d="M0-4Q3-12 10-10 4-9 0-4M-1-3Q-7-3-8-6q5-2 7 3Z"/>
<path fill="{sunlit}" d="M0-4 9-10q-1 6-9 6Z"/>
</svg>"""

const FIELD := """
<svg xmlns="http://www.w3.org/2000/svg" width="192" height="116" viewBox="0 0 192 116">
<defs>
 <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
  <stop stop-color="{sky}"/><stop offset=".61" stop-color="{horizon}"/>
 </linearGradient>
 <linearGradient id="field" x1="0" y1="0" x2="0" y2="1">
  <stop stop-color="{soil}"/><stop offset="1" stop-color="{earth}"/>
 </linearGradient>
</defs>
<rect width="192" height="116" rx="15" ry="15" fill="url(#sky)"/>
<g stroke-linecap="round" stroke-linejoin="round">
 {weather}
 <path fill="{cloud}" d="M0 30q9-6 15 1 7-3 11 3 10-1 12 6H0ZM70 40q2-5 8-4 4-11 15-6 3 1 5 5 6-1 8 5Z"/>
 <path fill="{haze}" opacity=".8" d="M28 48q3-5 12-4 5-6 13-2 9-1 12 6ZM111 46q9-11 25-5 5 1 7 5Z"/>

 <!-- 远山和坡田 -->
 <path fill="{ridge}" d="M0 53Q18 37 45 54q25-15 55-1 29-18 57-5 16-12 35-9v39H0Z"/>
 <path fill="{hill}" d="M0 56q37-14 76 6 38 0 69-8 31-7 47-1v29H0Z"/>
 <path fill="{hillside}" d="M0 52q30 2 49 16 31 9 64-1 55-13 79-8v22H0Z"/>
 <path fill="{pasture}" d="M0 67Q38 55 86 68q41 7 75-4 19-6 31-4v30H0Z"/>
 <path fill="{rows}" d="M17 70q28-8 57-2-25-3-48 5Zm23 5q20-8 41-5-20 0-32 7Zm21 2q10-6 25-6-12 2-17 7ZM137 78q20-12 55-13v3q-34-1-48 10Z"/>

 <!-- 农舍和树篱 -->
 <path fill="{leaf}" d="M151 56q-4-7 2-11 1-12 8-11 6 0 6 10 6 3 2 13-10 5-18-1M185 53q-3-7 1-10 0-8 6-10v24Z"/>
 <path fill="{sunlit}" d="M151 55q-4-7 2-10 1-12 8-11 3 0 4 4-6 0-6 7-7 3-8 10M185 50q-2-5 1-7 0-8 6-10v5q-3 0-3 6Z"/>
 <path stroke="{timber}" stroke-width="2" fill="none" d="M160 63V46m0 7-4-4m4 2 3-3m26 12v-9"/>
 <path d="M183 36q-3-3 0-6t0-5" stroke="{cloud}" fill="none" opacity=".7" stroke-width="2.8"/>
 <path fill="{wall}" d="M165 51l8-8 8 8v13h-16Z"/>
 <path fill="{gable}" d="M180 52h10v12h-10Z"/>
 <path fill="{tile}" d="M182 46v-6h3v9Z"/>
 <path fill="{roof}" d="M173 43h11l8 10h-11Z"/>
 <path stroke="{tile}" stroke-width="2.4" fill="none" d="M163 53l10-10 9 10h9"/>
 <path fill="{timber}" d="M170 64v-7a3 3 0 0 1 6 0v7Z"/>
 <path fill="{window}" d="M183 55h4v5h-4z"/>
 <circle fill="{window}" cx="173" cy="50" r="1.6"/>
 <path fill="{leaf}" d="M141 67q0-6 6-5 7-7 15-1 4-2 7 2 12 1 14 5Z M180 67q0-7 5-6 1-4 7-3v10Z"/>

 <!-- 草埂和短木栅 -->
 <path fill="{bank}" d="M0 68q31-5 56 6 25 3 47 1t51 1q15-8 38-7v21H0Z"/>
 <path fill="{leaf}" d="M0 66q7-5 13-5 8-9 15-2 6-1 8 5 7-2 11 5 6-1 11 5H0Z"/>
 <path stroke="{timber}" stroke-width="3" fill="none" d="M23 71q18 0 44 6M25 67v10m18-10v13m17-10v11"/>
 <path stroke="{wood}" stroke-width="2" fill="none" d="M23 70q18 0 44 6M25 66v10m18-10v13m17-10v11"/>
 <path fill="{pasture}" d="M0 79q12 6 39 1 30-6 62 1 28 2 55-1 20-3 36-2v15H0Z"/>
 <path fill="{leaf}" d="M0 89v-8q15-5 23 0 8-7 14-1 8-2 10 3 19-6 36 3 41 3 77-1 9-6 15-4 4-8 10-3 3-5 7-3v15Z"/>
 <path stroke="{rows}" stroke-width="2.5" d="M31 77h.2M52 82h.2M69 79h.2m3 1h.2M177 73h.2m5-1h.2"/>

 {fireflies}

 <!-- 玉米叶和果穗 -->
 <path fill="{stem}" d="M0 46q11 6 12 24 5-17 16-18-9 6-13 25 4-9 14-8-10 5-12 19H0Z"/>
 <path fill="none" stroke="{sunlit}" stroke-width="3" d="M10 86Q15 60 9 39"/>
 <path fill="{sunlit}" d="M11 74Q0 62 0 59v10q8 3 11 12Zm1-16Q1 46 0 45v8q8 3 12 10M12 56q2-19 14-19-8 6-14 19Z"/>
 <path fill="{shoot}" d="M11 64q7-19 17-12-10 0-17 18M12 76q9-14 18-7-10 0-18 12Z"/>
 <path fill="none" stroke="{rows}" stroke-width="1.7" d="M10 41 7 32m3 9 2-10m-3 8-5-4"/>
 <path fill="#ffa72d" d="M14 69q-4-13 3-19 6 3 3 12Z"/>
 <path fill="#ffdf59" d="M14 67q-4-10 3-17 2 12-3 17Z"/>
 <path stroke="#f28d24" fill="none" stroke-width=".9" d="M14 55l6 1m-7 2 7 1m-7 2 6 1m-2-9-1 10"/>
 <path fill="{leaf}" d="M11 73q-6-6-4-15 6 5 8 10 2-9 10-10-5 5-7 11Z"/>
 <path fill="{sunlit}" d="M0 69q7 4 10 10 8-3 16-2-6 4-12 11H0Z"/>

 <!-- 松土和田垄 -->
 <path fill="url(#field)" d="M0 88q20-5 48-3 38 1 86 0t58 0v16a15 15 0 0 1-15 15H15a15 15 0 0 1-15-15Z"/>
 <path fill="{earth}" d="M0 96q24-7 42-8-30 7-42 13ZM35 116q7-6 23-12l4-4 16-10q-9 8-9 11l-14 9-6 6ZM91 116l7-24 4 24ZM147 116l-14-13-7-12 10 10 27 15ZM192 99q-23-8-35-11 23 2 35 6Z"/>
 <path fill="{furrow}" opacity=".7" d="M0 98q19-7 32-8-18 5-32 11ZM37 116q10-8 27-14l-16 14ZM92 116q0-7 5-15l3 15ZM149 116l-11-11 21 11ZM192 99l-26-9q13 2 26 7Z"/>
 <path fill="none" stroke="{rim}" stroke-width="1.7" d="M20 90l9-2m4 0 2-.4M54 90l5-1m9 7 6-4m12 18 2-5m13-15 1 3m7 11 2 6m18-6 8 7m27-18 5 2m4 2 1 .4"/>
 <path fill="none" stroke="{furrow}" stroke-width="2" d="M7 105h1m15-9h2m9 6h1m9-11h.6m15 4h2m8 8h1m12-10h1m28 5h1m41-7h2m3 10h2m17-11h2m2 16h1"/>
</g>
</svg>"""


static func texture(night: bool) -> Texture2D:
	if not _textures.has(night):
		_textures[night] = _rasterize(FIELD.format({
			"weather": NIGHT if night else DAY,
			"fireflies": FIREFLIES if night else "",
		}), night)
	return _textures[night]

static func seedling(night: bool) -> Texture2D:
	if not _seedlings.has(night):
		_seedlings[night] = _rasterize(SEEDLING, night)
	return _seedlings[night]

static func _rasterize(svg: String, night: bool) -> Texture2D:
	var palette := {}
	for key in COLORS:
		palette[key] = COLORS[key][int(night)]
	var image := Image.new()
	if image.load_svg_from_string(svg.format(palette), 3.0) != OK:
		push_error("无法生成农田背景")
		return null
	image.fix_alpha_edges()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)
