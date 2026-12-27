extends Node2D

const Tilling = preload("res://scripts/pet/pet_tilling.gd")
const FarmMotion = preload("res://scripts/pet/tilling_motion.gd")

## 小布的分层矢量原画。所有部件使用同一张 144 × 136 画布的坐标。
## 首次载入时只栅格化每个部件的包围矩形；所有实例共享带 mipmap 的贴图。
const CENTER := Vector2(72, 68)
const RESOLUTION := 2.0
const PALETTES := {
	# 线稿、高光、主色、暗部、耳尖、内耳、面颊、绒毛阴影、围巾、围巾暗部
	"fox_orange": ["502E2A", "FFBE53", "FF8936", "DB5126", "8D3E2A", "F68771", "FFFAE8", "F9D9AF", "38CFBD", "097C7C"],
	"fox_white": ["4B3C52", "FFFFFF", "F8F6FB", "B6B9D3", "908CAE", "F4ABAF", "FFFFFA", "E4DEE9", "68D8D0", "267E9A"],
	"fox_black": ["352737", "746478", "50445B", "302939", "282436", "DB8789", "FFF2CF", "E9BA94", "49CFAF", "187975"],
	"panda": ["46282A", "F39746", "BC4930", "8C3022", "523037", "F2A37F", "FFF8DE", "EFC298", "57C7AA", "16756F"],
	"cat": ["523134", "FFE1A0", "F7AC56", "D5793E", "AE5730", "F0877E", "FFFBEF", "F8DDBA", "5DCEC3", "137D8C"],
}
const COLORS := ["ink", "light", "coat", "shade", "tips", "rose", "milk", "cream", "mint", "teal"]
const DEFS := """
<defs>
 <linearGradient id="fur" x1="40%" y1="0%" x2="51%" y2="100%">
  <stop stop-color="@light"/><stop offset=".51" stop-color="@coat"/><stop offset="1" stop-color="@shade"/>
 </linearGradient>
 <linearGradient id="white" x1="0%" y1="0%" x2="0%" y2="100%">
  <stop stop-color="#fffffc"/><stop offset=".66" stop-color="@milk"/><stop offset="1" stop-color="@cream"/>
 </linearGradient>
 <linearGradient id="silk" x1="34%" y1="0%" x2="46%" y2="100%">
  <stop stop-color="@mint"/><stop offset="1" stop-color="@teal"/>
 </linearGradient>
 <linearGradient id="gold" x1="24%" y1="6%" x2="70%" y2="100%">
  <stop stop-color="#fff6a1"/><stop offset=".48" stop-color="#ffd353"/><stop offset="1" stop-color="#e17c1f"/>
 </linearGradient>
 <linearGradient id="iris" x1="0%" y1="0%" x2="0%" y2="100%">
  <stop stop-color="#241b27"/><stop offset=".63" stop-color="#4a282c"/><stop offset="1" stop-color="#b66030"/>
 </linearGradient>
</defs>"""

const SHADOW := """
<ellipse cx="70" cy="128" rx="49" ry="5.5" fill="#402630" opacity=".11"/>
<ellipse cx="73" cy="128" rx="35" ry="3.6" fill="#362133" opacity=".14"/>"""

const TAIL := """
<path d="M59 117C48 128 16 124 8 105Q4 96 6 86L8 89Q6 75 11 63Q16 76 29 77C50 80 60 94 59 117Z" fill="url(#fur)" stroke="@ink" stroke-width="3"/>
<path d="M10 100Q19 119 52 111L51 119C32 125 15 115 10 100" fill="@shade"/>
<path d="M7 86L9 90Q7 74 11 66Q15 76 28 78L24 90L19 87L22 98L15 95L13 104Q7 99 7 86Z" fill="url(#white)"/>
<path d="M31 84Q36 84 40 89M27 87L29 88" stroke="@light" fill="none" stroke-width="2.8"/>"""
const RING_TAIL := """
<path d="M48 115C38 129 11 120 6 100C2 82 12 66 22 75C29 81 19 93 34 96L51 98Z" fill="url(#fur)" stroke="@ink" stroke-width="3"/>
<path d="M9 84Q17 81 23 85Q23 71 14 75Q10 77 9 84M7 96Q14 91 24 91L29 96Q18 97 11 105ZM19 113Q22 105 35 99L41 103Q30 109 28 117Z" fill="@tips"/>"""
const CAT_TAIL := """
<path d="M51 113C30 123 9 116 10 96C11 86 22 85 21 77" fill="none" stroke="@ink" stroke-width="16"/>
<path d="M51 113C30 123 9 116 10 96C11 86 22 85 21 77" fill="none" stroke="@coat" stroke-width="10.5"/>
<path d="M19 82L21 77" stroke="@milk" stroke-width="10.5"/>
<path d="M7 94L14 97M10 105L18 102M22 113L25 107" stroke="@shade" stroke-width="3.4"/>"""

const FOOT := """
<path d="M47 109Q39 119 42 126C45 132 61 132 64 125L66 109Z" fill="@shade" stroke="@ink" stroke-width="3"/>
<path d="M43 123C45 116 57 116 62 122Q63 129 53 129Q43 129 43 123Z" fill="url(#white)"/>
<path d="M49 128L49 125M55 129L55 126" stroke="@ink" opacity=".45" stroke-width="1.5"/>"""
const BODY := """
<path d="M52 76C39 85 38 102 42 112C48 128 96 128 102 112C106 102 105 85 92 76Z" fill="url(#fur)" stroke="@ink" stroke-width="3"/>
<path d="M54 116Q51 110 57 103L55 104Q58 88 72 88Q86 88 89 104L87 103Q93 110 90 116Q73 126 54 116" fill="url(#white)"/>
<path d="M66 114Q71 117 78 114" fill="none" stroke="#fff" stroke-width="2.5" opacity=".78"/>"""
const ARM := """
<path d="M48 84C42 86 34 98 38 106C42 114 52 112 55 102L56 93" fill="url(#fur)" stroke="@ink" stroke-width="2.7"/>
<path d="M39 101Q46 102 48 99Q48 103 53 102C51 110 40 113 39 101" fill="@tips"/>
<path d="M41 97L43 93" stroke="@light" stroke-width="2.5"/>"""
const SCARF := """
<path d="M52 85C43 80 30 82 26 90Q33 96 44 91Q34 98 36 106Q53 107 56 87Z" fill="url(#silk)" stroke="@ink" stroke-width="2.5"/>
<path d="M32 89L42 87M41 101L46 95" fill="none" stroke="@mint" stroke-width="2.3"/>
<path d="M46 81Q70 91 98 81L99 90Q90 97 78 98L73 102L65 98Q52 97 45 90Z" fill="url(#silk)" stroke="@ink" stroke-width="2.5"/>
<path d="M53 92Q72 99 91 92" fill="none" stroke="@mint" stroke-width="2.1"/>"""
const BELL := """
<path d="M69 98Q71 89 76 98" fill="none" stroke="@ink" stroke-width="2.3"/>
<circle cx="72" cy="101" r="7.1" fill="url(#gold)" stroke="@ink" stroke-width="2.1"/>
<path d="M72 96.6L73.4 99.3L76.4 99.8L74.2 102L74.7 105L72 103.6L69.3 105L69.8 102L67.6 99.8L70.6 99.3Z" fill="#fffbc2" stroke="#cf7b28" stroke-width=".7"/>
<circle cx="68.8" cy="97.2" r="1.3" fill="white"/>"""

const EAR := """
<path d="M26 51C17 43 14 15 20 7Q22 4 27 6C39 10 51 20 56 32Z" fill="url(#fur)" stroke="@ink" stroke-width="3.2"/>
<path d="M18.6 22Q18 7 23.5 7Q32 8 41 17L33 14L34 17L25 13L22 23L20 19Z" fill="@tips"/>
<path d="M27 43Q21 29 25 17Q38 21 45 33Z" fill="@rose" stroke="@shade" stroke-width="2.5"/>
<path d="M27 43L25 33L29 36L30 28L37 33L41 31L40 40Z" fill="@milk"/>"""
const PANDA_EAR := """
<path d="M24 51C7 26 21 10 36 14Q54 18 53 39Z" fill="url(#white)" stroke="@ink" stroke-width="3.1"/>
<path d="M27 44C18 24 30 12 45 33Z" fill="@tips"/>
<path d="M27 42L24 31L29 33L30 26L37 37Z" fill="@rose"/>"""
const CAT_EAR := """
<path d="M27 54Q16 28 24 13Q29 8 54 32Z" fill="url(#fur)" stroke="@ink" stroke-width="3.2"/>
<path d="M30 42L28 20Q36 24 43 33Z" fill="@rose" stroke="@shade" stroke-width="2"/>"""

const HEAD_PATH := "M24 48C28 31 41 23 59 21Q57 18 51 17Q59 13 69 18Q67 14 63 12Q76 12 83 20C102 21 116 31 120 49Q122 54 128 57L124 61L131 65Q128 72 119 76L122 78C113 85 91 90 72 90C53 90 31 85 22 78L25 76Q16 72 13 65L20 61L16 57Q22 54 24 48Z"
const CAT_HEAD_PATH := "M22 52C25 32 43 22 72 22C101 22 119 32 122 52C130 83 101 90 72 90C43 90 14 83 22 52Z"
const FACE := """
<path d="M18 61C28 65 35 49 48 49C60 49 65 62 72 65C79 62 84 49 96 49C109 49 116 65 126 61L131 65Q128 72 119 76L122 78C113 85 91 90 72 90C53 90 31 85 22 78L25 76Q16 72 13 65Z" fill="url(#white)"/>
<path d="M29 71Q41 81 58 82M115 71Q103 81 86 82" fill="none" stroke="@cream" stroke-width="2.2"/>
<path d="M34 39Q40 30 52 27M58 26L61 25" fill="none" stroke="white" opacity=".32" stroke-width="3.3"/>"""
const BROWS := """
<path d="M41 44Q45 37 52 40Q54 44 48 44Q41 47 41 44M103 44Q99 37 92 40Q90 44 96 44Q103 47 103 44" fill="@milk" opacity=".93"/>"""
const PANDA_MASK := """
<path d="M32 67Q25 53 39 38Q55 24 60 42Q65 51 71 53Q64 57 57 51Q40 44 32 67M112 67Q119 53 105 38Q89 24 84 42Q79 51 73 53Q80 57 87 51Q104 44 112 67" fill="@milk"/>
<path d="M36 65C38 49 41 44 52 46Q63 50 58 60L45 72Z" fill="@shade"/>
<path d="M108 65C106 49 103 44 92 46Q81 50 86 60L99 72Z" fill="@shade"/>"""
const CAT_FACE := """
<path d="M22 59Q34 64 45 60Q62 56 72 65Q82 56 99 60Q110 64 122 59Q123 89 72 89Q21 89 22 59Z" fill="url(#white)"/>
<path d="M66 22Q72 53 78 22M49 25Q60 47 59 23M95 25Q84 47 85 23" fill="@shade"/>
<path d="M34 66L12 62M34 71L14 75M110 66L132 62M110 71L130 75" stroke="@ink" stroke-width="2"/>"""
const BLUSH := """
<ellipse cx="34" cy="68.5" rx="8" ry="4.5" fill="#ff8d80" opacity=".77"/>
<ellipse cx="110" cy="68.5" rx="8" ry="4.5" fill="#ff8d80" opacity=".77"/>
<path d="M31 69L33 67M35 70L37 68M107 69L109 67M111 70L113 68" stroke="#ffe4cd" stroke-width="1.5"/>"""
const EYES := """
<g fill="url(#iris)" stroke="#331e25" stroke-width="2.1">
 <ellipse cx="49" cy="57" rx="8" ry="9.6"/><ellipse cx="95" cy="57" rx="8" ry="9.6"/>
</g>
<g fill="#241a23">
 <ellipse cx="49.5" cy="55" rx="6" ry="7.2"/><ellipse cx="94.5" cy="55" rx="6" ry="7.2"/>
</g>
<path d="M45 63Q48 66 52 64M91 63Q94 66 98 64" fill="none" stroke="#f2ab51" stroke-width="1.8"/>
<g fill="white">
 <circle cx="46.6" cy="52.8" r="3.1"/><circle cx="92.6" cy="52.8" r="3.1"/>
 <circle cx="52.5" cy="59.9" r="1.5"/><circle cx="98.5" cy="59.9" r="1.5"/>
</g>"""
const BLINK := """<path d="M42 57Q48 62 56 57M88 57Q96 62 102 57" fill="none" stroke="@ink" stroke-width="3.6"/>"""
const SMILE := """<path d="M41 60Q48 48 57 59M87 59Q96 48 103 60" fill="none" stroke="@ink" stroke-width="4.2"/>"""
const NOSE := """
<path d="M66.7 65.6C66.7 62.4 77.3 62.4 77.3 65.6C77.3 68 73.6 70.6 72 70.6C70.4 70.6 66.7 68 66.7 65.6" fill="#432629"/>
<ellipse cx="70" cy="65.3" rx="1.8" ry=".9" fill="#ac7870"/>"""
const MOUTH := """
<path d="M66 73Q72 87 78 73L72 71Z" stroke="@ink" stroke-width="1.9" fill="#f68074"/>
<path d="M63 71Q66 76 72 71Q78 76 81 71M72 68V71" stroke="@ink" stroke-width="2" fill="none"/>"""
const WORRIED := """
<path d="M67 77Q72 72 77 77" stroke="@ink" stroke-width="2" fill="none"/>
<path d="M40 45Q49 45 55 39M104 45Q95 45 89 39" stroke="@ink" fill="none" stroke-width="2.5"/>
<path d="M43 62Q37 70 43 71Q49 70 43 62" fill="#7cd8f8" stroke="#456990" stroke-width="1.3"/>"""
const SPARKS := """
<path d="M10 35Q11 28 14 29Q15 35 20 36Q15 38 14 44Q12 38 6 37Z M132 26Q134 18 135 22Q136 27 141 28Q136 29 135 35Q133 30 128 29Z" fill="#ffdf5a" stroke="#a75a24" stroke-width="1.3"/>"""
const PALM := """
<path d="M93 103Q88 98 91 94Q93 91 96 92Q99 86 104 91Q110 89 110 96Q114 99 109 105Q100 111 93 103Z" fill="url(#white)" stroke="@ink" stroke-width="2.4"/>
<g fill="#ec8175">
 <ellipse cx="94.8" cy="96" rx="1.8" ry="2.1"/><ellipse cx="100.5" cy="93.9" rx="2" ry="2.2"/>
 <ellipse cx="106.3" cy="95.7" rx="1.8" ry="2.1"/>
 <path d="M97 100Q100 95 104 100Q107 105 101 104Q94 106 97 100"/>
</g>"""
const PUCKER := """<ellipse cx="72" cy="75" rx="2.7" ry="3" fill="#542932"/><path d="M71 76H73" stroke="#f89287" stroke-width="1.3"/>"""
const DOZE := """
<path d="M127 47L133 46L128 52L135 51M131 36L139 34L133 43L141 41" stroke="#fffaf0" stroke-width="4.5" fill="none"/>
<path d="M127 47L133 46L128 52L135 51M131 36L139 34L133 43L141 41" stroke="@teal" stroke-width="2.3" fill="none"/>"""
const THOUGHT := """<circle cx="129" cy="46" r="3.6" fill="url(#silk)" stroke="#fffbea" stroke-width="1.4"/>"""

const WAVE_TIME := 1.54
const NAP_TIME := 3.85
const LOOK_TIME := 2.1


class Piece extends Node2D:
	var pivot: Vector2
	var bounds: Rect2
	var texture: Texture2D

	func _draw() -> void:
		if texture != null:
			draw_texture_rect(texture, bounds, false)


static var _textures: Dictionary = {}
var _skin := "fox_orange"
var _preview := false
var _walking := false
var _tilling := false
var _routine := "work"
var _sitting := 0.0
var _sleeping := 0.0
var _stride := 0.0
var _clock := 0.0
var _elapsed := 0.0
var _blink_in := 2.6
var _emotion := ""
var _reaction := 0.0
var _thinking := false
var _focus := 0.0
var _dragging := false
var _lift := 0.0
var _last_x := 0.0
var _sway := 0.0
var _drop_time := 1.0
var _wave_left := 0.0
var _idle_in := 1.8
var _idle_time := 0.0
var _idle_side := 1.0
var _look_left := 0.0
var _nap_left := 0.0
var _last_idle_nap := false

var _rig: Piece
var _shadow: Piece
var _tail: Piece
var _body: Piece
var _bell: Piece
var _head: Piece
var _feet: Array[Piece] = []
var _arms: Array[Piece] = []
var _ears: Array[Piece] = []
var _eyes: Piece
var _closed: Piece
var _smiling: Piece
var _mouth: Piece
var _worried: Piece
var _sparks: Piece
var _palm: Piece
var _pucker: Piece
var _doze: Piece
var _thoughts: Array[Piece] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_build()
	set_process(not _preview)


func set_skin(skin_id: String) -> void:
	var next := skin_id if PALETTES.has(skin_id) else "fox_orange"
	if next != _skin:
		_skin = next
		_reaction = 0.0
		_wave_left = 0.0
		_nap_left = 0.0
		_look_left = 0.0
		if _rig != null:
			_build()


func set_walking(active: bool) -> void:
	_walking = active


func set_routine(state: String) -> void:
	if _preview or state == _routine:
		return
	_routine = state if state in ["work", "rest", "sleep"] else "work"
	_nap_left = 0.0
	_look_left = 0.0
	_idle_time = 0.0


func set_thinking(active: bool) -> void:
	if active and not _thinking and not _preview:
		_blink_in = 0.42
	_thinking = active


func set_dragging(active: bool) -> void:
	if active == _dragging or _preview:
		return
	_dragging = active
	if active:
		_last_x = global_position.x
		_drop_time = 1.0
	elif _lift > 0.15:
		_drop_time = 0.0
		_blink_in = 0.09


func wave() -> void:
	if not _preview and not _dragging and _wave_left <= 0.0:
		_wave_left = WAVE_TIME
		_idle_in = randf_range(5.0, 8.0)


func react(emotion: String) -> void:
	if _preview:
		return
	_emotion = emotion
	_reaction = 1.65 if emotion in ["happy", "excited", "sad", "scared"] else 0.0


func set_static_preview(value: bool) -> void:
	_preview = value
	set_process(not value)
	if value:
		_routine = "work"
		_sitting = 0.0
		_sleeping = 0.0
		_clock = 0.0
		_elapsed = 0.0
		_stride = 0.0
		_reaction = 0.0
		_blink_in = 2.6
		_dragging = false
		_focus = 0.0
		_lift = 0.0
		_sway = 0.0
		_drop_time = 1.0
		_wave_left = 0.0
		_idle_time = 0.0
		_nap_left = 0.0
		_look_left = 0.0
		if _rig != null:
			_pose()


func _svg(rect: Rect2i, art: String) -> String:
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="%d %d %d %d">' % [
		rect.size.x, rect.size.y, rect.position.x, rect.position.y, rect.size.x, rect.size.y]
	if art == SHADOW:
		return svg + art + '</svg>'
	svg += DEFS + '<g stroke-linejoin="round" stroke-linecap="round">' + art + '</g></svg>'
	for i in COLORS.size():
		svg = svg.replace("@" + COLORS[i], "#" + PALETTES[_skin][i])
	return svg


func _piece(parent: Piece, key: String, pivot: Vector2, rect: Rect2i, art: String) -> Piece:
	var part := Piece.new()
	part.name = key
	part.pivot = pivot
	part.position = pivot - parent.pivot
	part.bounds = Rect2(Vector2(rect.position) - pivot, Vector2(rect.size))
	var cache_key := key if art == SHADOW else _skin + "/" + key
	if not _textures.has(cache_key):
		var image := Image.new()
		if image.load_svg_from_string(_svg(rect, art), RESOLUTION) == OK:
			image.fix_alpha_edges()
			image.generate_mipmaps()
			_textures[cache_key] = ImageTexture.create_from_image(image)
		else:
			push_error("无法生成皮肤部件 " + cache_key)
	part.texture = _textures.get(cache_key)
	parent.add_child(part)
	return part


func _mirror(art: String) -> String:
	return '<g transform="matrix(-1 0 0 1 144 0)">' + art + '</g>'


func _build() -> void:
	if _rig != null:
		_rig.free()
	_rig = Piece.new()
	_rig.pivot = CENTER
	add_child(_rig)
	_shadow = _piece(_rig, "Shadow", Vector2(72, 128), Rect2i(19, 121, 106, 14), SHADOW)
	var cat := _skin == "cat"
	var panda := _skin == "panda"
	var tail := CAT_TAIL if cat else (RING_TAIL if panda else TAIL)
	var ear := CAT_EAR if cat else (PANDA_EAR if panda else EAR)
	var silhouette := CAT_HEAD_PATH if cat else HEAD_PATH
	var face := '<path d="%s" fill="url(#fur)"/>' % silhouette
	face += CAT_FACE if cat else FACE + (PANDA_MASK if panda else BROWS)
	face += BLUSH + NOSE + '<path d="%s" stroke="@ink" stroke-width="3.2" fill="none"/>' % silhouette

	_tail = _piece(_rig, "Tail", Vector2(51, 110), Rect2i(0, 59, 63, 69), tail)
	if cat:
		_tail.scale = Vector2.ONE * 0.93
	_feet = [
		_piece(_rig, "FootL", Vector2(54, 112), Rect2i(37, 106, 32, 28), FOOT),
		_piece(_rig, "FootR", Vector2(90, 112), Rect2i(75, 106, 32, 28), _mirror(FOOT)),
	]
	_body = _piece(_rig, "Body", Vector2(72, 116), Rect2i(37, 72, 70, 55), BODY)
	_arms = [
		_piece(_body, "ArmL", Vector2(49, 90), Rect2i(33, 81, 27, 34), ARM),
		_piece(_body, "ArmR", Vector2(95, 90), Rect2i(84, 81, 27, 34), _mirror(ARM)),
	]
	_piece(_body, "Scarf", Vector2(72, 88), Rect2i(23, 77, 80, 32), SCARF)
	_bell = _piece(_body, "Bell", Vector2(72, 95), Rect2i(62, 91, 20, 20), BELL)
	_head = Piece.new()
	_head.pivot = Vector2(72, 80)
	_body.add_child(_head)
	_ears = [
		_piece(_head, "EarL", Vector2(37, 37), Rect2i(12, 1, 48, 56), ear),
		_piece(_head, "EarR", Vector2(107, 37), Rect2i(84, 1, 48, 56), _mirror(ear)),
	]
	_piece(_head, "Face", _head.pivot, Rect2i(9, 9, 126, 85), face)
	_eyes = _piece(_head, "Eyes", Vector2(72, 57), Rect2i(38, 44, 68, 26), EYES)
	_closed = _piece(_head, "Blink", _eyes.pivot, Rect2i(38, 52, 68, 12), BLINK)
	_smiling = _piece(_head, "Smile", _eyes.pivot, Rect2i(37, 48, 70, 16), SMILE)
	_mouth = _piece(_head, "Mouth", Vector2(72, 70), Rect2i(60, 66, 24, 18), MOUTH)
	_pucker = _piece(_head, "Pucker", Vector2(72, 75), Rect2i(67, 70, 10, 10), PUCKER)
	_worried = _piece(_head, "Worried", _head.pivot, Rect2i(34, 35, 76, 46), WORRIED)
	_sparks = _piece(_head, "Sparks", Vector2(72, 33), Rect2i(4, 17, 140, 32), SPARKS)
	_palm = _piece(_body, "Palm", Vector2(101, 105), Rect2i(87, 86, 29, 25), PALM)
	_doze = _piece(_rig, "Doze", Vector2(134, 45), Rect2i(123, 30, 21, 26), DOZE)
	_thoughts.clear()
	for i in 3:
		_thoughts.append(_piece(_rig, "Dot%d" % i, Vector2(129, 46), Rect2i(123, 40, 12, 12), THOUGHT))
	_pose()


func _process(delta: float) -> void:
	if _preview or _tilling or not is_visible_in_tree():
		return
	_elapsed += delta
	if _elapsed < 1.0 / 30.0:
		return
	var dt := minf(_elapsed, 0.12)
	_elapsed = 0.0
	_clock += dt
	_stride = move_toward(_stride, 1.0 if _walking and not _dragging else 0.0, 6.0 * dt)
	_lift = move_toward(_lift, 1.0 if _dragging else 0.0, 7.0 * dt)
	_focus = move_toward(_focus, 1.0 if _thinking else 0.0, 4.0 * dt)
	_reaction = maxf(0.0, _reaction - dt)
	_wave_left = maxf(0.0, _wave_left - dt)
	_drop_time = minf(1.0, _drop_time + dt)
	_blink_in -= dt
	if _blink_in < -0.16:
		_blink_in = randf_range(1.5, 2.9) if _thinking else randf_range(2.7, 5.6)

	# 使用上一帧的实际移动量，左右翻转后仍向惯性方向摆动。
	var target := 0.0
	if _dragging:
		var dx := global_position.x - _last_x
		_last_x = global_position.x
		var scale_x := global_transform.x.x
		if not is_zero_approx(scale_x):
			target = clampf(dx / (dt * scale_x * 850.0), -1.0, 1.0)
		if _lift >= 1.0:
			_wave_left = 0.0
	_sway = lerpf(_sway, target, 1.0 - exp(-dt * 9.0))
	var settling := not (_walking or _dragging or _thinking or _reaction > 0.0 or _wave_left > 0.0)
	_sitting = move_toward(_sitting, 1.0 if settling and _routine != "work" else 0.0, dt * (2.7 if settling else 6.0))
	_sleeping = move_toward(_sleeping, 1.0 if settling and _routine == "sleep" else 0.0, dt * (1.8 if settling else 7.0))
	_advance_idle(dt)
	_pose()


func till(tool: Tilling) -> void:
	if not _tilling:
		_tilling = true
		_sitting = 0.0
		_sleeping = 0.0
		_tail.z_index = 0
		_wave_left = 0.0
		_look_left = 0.0
		_nap_left = 0.0
		_idle_time = 0.0
		_reaction = 0.0
		_stride = 0.0
		_sway = 0.0
		_lift = 0.0
		_drop_time = 1.0
		_blink_in = 1.7
		_rig.rotation = 0.0
		_palm.hide()
		for arm in _arms:
			arm.z_index = 1
		_pose_face(0, 0, 0, 0, 0, 0, 0)
	var t := tool.phase
	var up := tool.lift
	var jump := tool.hop
	var dip := tool.press + 0.75 * tool.crouch
	var follow := sin(PI * minf(t / 0.28, 1.0))
	_shadow.modulate.a = 1.0 - 0.032 * jump
	_shadow.scale.x = 1.0 + 0.07 * dip - 0.021 * jump
	_body.position = _body.pivot - CENTER + Vector2(4 - 8 * up, 2.5 * dip - jump)
	_body.rotation = 0.122 - 0.225 * up + 0.06 * tool.press
	_body.scale = Vector2(1.0 + 0.05 * dip, 0.97 + 0.05 * up - 0.085 * dip)
	_head.position = _head.pivot - _body.pivot + Vector2(2 - 3 * up, 1 + 2 * dip)
	_head.rotation = 0.028 + 0.074 * follow - 0.042 * up
	_tail.position = _tail.pivot - CENTER + Vector2(3 - 5 * up, -jump + dip)
	_tail.rotation = 0.22 - 0.36 * up - 0.26 * follow + 0.09 * sin(t * TAU * 2)
	_bell.rotation = -0.34 + 0.74 * up - 0.55 * follow
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_ears[i].rotation = side * (0.06 + 0.36 * follow - 0.14 * up) - 0.06 * dip
		_ears[i].scale = Vector2.ONE * (0.89 - 0.03 * up)
		_feet[i].position = _feet[i].pivot - CENTER + Vector2(side * (3 + 0.24 * jump), -jump * (1 - 0.18 * side))
		_feet[i].rotation = side * (0.07 + 0.027 * jump) + 0.08 * tool.press
	var squint := t < 0.14 or t > 0.962
	_smiling.visible = squint
	_eyes.visible = not squint
	_eyes.scale.y = 1.0
	_eyes.position = _eyes.pivot - _head.pivot + Vector2(2.1, 1.7 - 3.1 * up)
	_pucker.visible = up > 0.73
	_mouth.visible = not _pucker.visible

	match tool.action:
		FarmMotion.Action.RAKE:
			_rake_pose(t)
		FarmMotion.Action.DOUBLE:
			_double_tap_pose(t)
		FarmMotion.Action.HEAVY:
			_heavy_pose(t)
	_grip_hoe(tool)


func _rake_pose(t: float) -> void:
	# 两脚撑住地面，腰和肩先送出，再随锄头向内带土。
	var stance := smoothstep(0.0, 0.20, t) * (1.0 - smoothstep(0.75, 1.0, t))
	var pull := smoothstep(0.12, 0.53, t) - smoothstep(0.65, 0.94, t)
	_body.position += Vector2(6.0 * stance - 12.0 * pull, 4.0 * stance)
	_body.rotation += 0.12 * stance - 0.18 * pull
	_body.scale.y -= 0.075 * stance
	_feet[0].position.x -= 7.0 * stance
	_feet[1].position.x += 6.0 * stance
	_feet[0].rotation -= 0.16 * stance
	_feet[1].rotation += 0.08 * pull
	_head.rotation += 0.09 * pull
	_tail.rotation += 0.40 * pull
	_bell.rotation += 0.53 * pull - 0.17 * stance
	_ears[0].rotation -= 0.14 * stance
	_ears[1].rotation -= 0.10 * pull
	_eyes.scale.y -= 0.20 * stance
	_eyes.position += Vector2(1.0, 1.5) * stance


func _double_tap_pose(t: float) -> void:
	# 两次点锄分别从不同一侧的脚借力，肩线和尾巴交替偏转。
	var first := sin(PI * clampf(t / 0.46, 0.0, 1.0))
	var second := sin(PI * clampf((t - 0.46) / 0.54, 0.0, 1.0))
	var shift := first - second
	_body.position.x += 4.6 * shift
	_body.rotation += 0.065 * shift
	_feet[0].position += Vector2(-2.0, -5.5) * first
	_feet[1].position += Vector2(3.0, -6.0) * second
	_feet[0].rotation -= 0.26 * first
	_feet[1].rotation += 0.25 * second
	_head.rotation -= 0.08 * shift
	_tail.rotation += 0.24 * shift
	_bell.rotation -= 0.36 * shift
	_ears[0].rotation += 0.10 * first - 0.12 * second
	_ears[1].rotation += 0.22 * first
	if t >= 0.45 and t < 0.54:
		_smiling.show()
		_eyes.hide()
		_pucker.hide()
		_mouth.show()


func _heavy_pose(t: float) -> void:
	# 先蹲下攒劲，高举时后脚向上勾，落锄前双脚展开承重。
	var brace := smoothstep(0.03, 0.24, t) - smoothstep(0.24, 0.42, t)
	var hoist := smoothstep(0.32, 0.59, t) - smoothstep(0.67, 0.92, t)
	var plant := smoothstep(0.72, 0.91, t) * (1.0 - smoothstep(0.92, 1.0, t))
	_body.position += Vector2(-1.5 * hoist + 4.0 * plant, 3.6 * brace + 1.0 * hoist)
	_body.rotation += 0.09 * brace - 0.09 * hoist + 0.12 * plant
	_body.scale += Vector2(0.065, -0.07) * brace
	_feet[0].position += Vector2(-4.4 * hoist - 4.0 * plant, -6.0 * hoist)
	_feet[1].position.x += 3.4 * plant
	_feet[0].rotation -= 0.32 * hoist
	_head.rotation += 0.015 * hoist
	_tail.rotation += 0.33 * hoist - 0.14 * plant
	_bell.rotation += 0.38 * hoist - 0.48 * plant
	_ears[0].rotation += 0.23 * hoist - 0.19 * brace
	_ears[1].rotation += 0.15 * plant
	for ear in _ears:
		ear.scale *= 1.0 - 0.07 * hoist
	_eyes.scale.y -= 0.35 * brace
	_eyes.position.y -= 1.4 * hoist


func _grip_hoe(tool: Tilling) -> void:
	# 身体扭转后再将握点换回肩部坐标。将手臂末端对齐爪心，高举时肩关节也跟上。
	var to_body := _body.transform.affine_inverse()
	for i in 2:
		var arm := _arms[i]
		var target := to_body * tool.hand(i)
		arm.position = arm.pivot - _body.pivot + Vector2(7 * tool.lift if i == 0 else 0.0, 7 + 5 * tool.lift)
		var reach := target - arm.position
		arm.position += reach.normalized() * clampf(reach.length() - 30.0, 0.0, 7.5)
		reach = target - arm.position
		var wrist := Vector2(-4 if i == 0 else 4, 16)
		var width := minf(0.88, reach.length() / 8.0)
		var length_y := sqrt(maxf(0.0, reach.length_squared() - (wrist.x * width) ** 2))
		arm.scale = Vector2(width, length_y / wrist.y)
		arm.rotation = reach.angle() - (wrist * arm.scale).angle()


func end_tilling() -> void:
	if not _tilling:
		return
	_tilling = false
	_body.rotation = 0
	_tail.position = _tail.pivot - CENTER
	for arm in _arms:
		arm.position = arm.pivot - _body.pivot
		arm.scale = Vector2.ONE
		arm.z_index = 0
	_pose()


func _advance_idle(dt: float) -> void:
	if _routine != "work":
		return
	_look_left = maxf(0.0, _look_left - dt)
	_nap_left = maxf(0.0, _nap_left - dt)
	if _dragging or _walking or _thinking or _reaction > 0.0 or _wave_left > 0.0:
		_idle_time = 0.0
		# 让表情渐隐，避免从打盹姿势突然切到走路。
		_look_left = minf(_look_left, 0.34)
		_nap_left = minf(_nap_left, 0.34)
		return
	_idle_time += dt
	_idle_in -= dt
	if _idle_in > 0.0 or _idle_time < 0.8:
		return
	_idle_in = randf_range(6.5, 10.0)
	_last_idle_nap = _idle_time > 7.0 and not _last_idle_nap
	if _last_idle_nap:
		_nap_left = NAP_TIME
		_idle_in = randf_range(12.0, 19.0)
		_idle_time = 0.0
	elif _clock > 7.0 and randf() < 0.25:
		wave()
	else:
		_look_left = LOOK_TIME
		_idle_side *= -1.0


func _pose() -> void:
	var phase := _clock * 11.5
	var breath := lerpf(sin(_clock * 2.35), sin(_clock * 1.35), _sitting)
	var step := sin(phase) * _stride
	var bounce := absf(step)
	var drag := smoothstep(0.0, 1.0, _lift)
	var spring := sin(_drop_time * 20.0) * exp(-_drop_time * 6.5) if _drop_time < 1.0 else 0.0
	var mood := minf(1.0, minf(_reaction * 3.0, (1.65 - _reaction) * 6.0)) * (1.0 - drag)
	var joy := mood if _emotion == "happy" or _emotion == "excited" else 0.0
	var sadness := mood if _emotion == "sad" or _emotion == "scared" else 0.0
	var shiver := sadness * sin(36.0 * _clock) if _emotion == "scared" else 0.0
	var cheer := joy * absf(sin(_clock * 7.0)) * (3.3 if _emotion == "excited" else 1.6)
	var wave_t := WAVE_TIME - _wave_left
	var greet := smoothstep(0.0, 0.32, wave_t) * smoothstep(0.0, 0.35, _wave_left) * (1.0 - drag)
	var think := smoothstep(0.0, 1.0, _focus) * (1.0 - maxf(mood, maxf(drag, greet)))
	var rest := 1.0 - maxf(maxf(think, _stride), maxf(mood, maxf(drag, greet)))
	var nap := smoothstep(0.0, 0.74, NAP_TIME - _nap_left) * smoothstep(0.0, 0.48, _nap_left) * rest
	var sit := smoothstep(0.0, 1.0, _sitting) * rest
	var curl := smoothstep(0.0, 1.0, _sleeping) * rest
	nap = maxf(nap, curl)
	var look := smoothstep(0.0, 0.35, LOOK_TIME - _look_left) * smoothstep(0.0, 0.42, _look_left) * rest * _idle_side
	var sway := _sway + drag * sin(_clock * 5.4) * 0.24
	var swing := sin(_clock * 7.0)
	var wag := sin(wave_t * 14.0 - 0.7) * greet

	_rig.rotation = sway * 0.08
	_shadow.modulate.a = 1.0 - drag
	_shadow.scale.x = 1.0 - 0.18 * drag + 0.04 * spring + 0.06 * sit
	var tail_pose := 0.12 * sin(_clock * 3.1) + 0.12 * step - 0.29 * sadness + joy * 0.19 * sin(phase)
	_tail.rotation = clampf(tail_pose + wag * 0.18 - nap * 0.19 + sway * 0.14 - drag * 0.15 - spring * 0.16, -0.32, 0.42)
	# 尾尖从身侧往前收，睡着时绕在肚子与脚爪前面。
	_tail.rotation = lerpf(_tail.rotation, -0.75 + 0.024 * breath, curl)
	_tail.position = _tail.pivot - CENTER + Vector2(30, 5) * curl
	_tail.z_index = 1 if curl > 0.55 else 0
	_body.position = _body.pivot - CENTER + Vector2(step + shiver - sway, -bounce * 2.4 - cheer + spring * 1.8)
	_body.position += Vector2(-3.0 * curl, 5.0 * sit + 2.0 * curl)
	_body.rotation = -0.055 * curl
	_body.scale = Vector2(1.0 + spring * 0.045, 1.0 + breath * 0.021 - nap * 0.035 - spring * 0.085)
	_body.scale += Vector2(0.035 * sit, -0.086 * sit - 0.055 * curl)
	var nod := nap * (3.4 + 0.8 * sin(_clock * 3.5))
	_head.position = _head.pivot - _body.pivot + Vector2(look, -breath * 0.65 + sadness * 2.6 + nod - 2.2 * think)
	_head.position += Vector2(-4, 2.0) * curl
	var tilt := 0.021 * sin(_clock * 1.6) + 0.032 * step + 0.085 * sadness - 0.06 * joy
	tilt += 0.125 * look - 0.072 * greet - 0.082 * nap - think * (0.042 + 0.04 * sin(_clock * 2.1))
	_head.rotation = clampf(tilt - 0.045 * sway, -0.145, 0.145)
	_head.rotation += 0.038 * (sit - curl) * sin(_clock * 0.92)
	_head.rotation -= 0.145 * curl
	_bell.rotation = 0.17 * sin(phase - 0.5) * _stride + 0.07 * breath + sway * 0.35 + wag * 0.15
	# 耳朵在迈步、仰头和歪头时稍向后收，避免耳尖越过桌面窗口的裁剪区。
	var tuck := 0.06 * absf(look) + 0.06 * think + 0.08 * joy + 0.05 * _stride + 0.04 * greet
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var lift := maxf(0.0, step * side)
		var reach := side * cos(phase) * _stride * 3.5
		var kick := side * drag * swing
		_feet[i].position = _feet[i].pivot - CENTER + Vector2(reach - sway * 2.0, -lift * 5.0 + kick * 2.4 + drag * 1.6)
		_feet[i].position += Vector2(side * (8.0 * sit - 13.0 * curl), sit - 3.0 * curl)
		_feet[i].rotation = side * step * 0.19 + 0.21 * kick + 0.14 * sway - side * 0.15 * drag
		_feet[i].rotation -= side * (0.30 * sit - 0.10 * curl)
		var arm := side * (0.17 * cos(phase) * _stride - 0.55 * joy - 0.035 * breath)
		arm += 0.17 * sway - side * drag * (0.36 + swing * 0.1) + side * 0.2 * nap
		_arms[i].rotation = arm if i == 0 else lerpf(arm + think * 1.15, -1.57, greet) - 0.23 * wag
		_arms[i].position = _arms[i].pivot - _body.pivot + Vector2(-side, 2.5) * sit
		_arms[i].rotation += side * (0.35 * sit + 0.25 * curl)
		var flick := maxf(0.0, sin(1.44 * _clock + 0.77 * i) - 0.94) * 1.75
		var ear := 0.026 * breath + flick + 0.42 * sadness - 0.08 * joy + 0.36 * nap + 0.14 * (sit - curl)
		_ears[i].rotation = side * (ear + 0.18 * spring + 0.09 * wag - 0.07 * think) + 0.105 * look
		_ears[i].scale = Vector2.ONE * (0.94 - minf(0.14, tuck))

	# 前爪跟随肩关节抬起，手腕略晚半拍转动，掌心在脸颊前方。
	_palm.visible = greet > 0.1
	if _palm.visible:
		_palm.position = _arms[1].position + Vector2(4, 16).rotated(_arms[1].rotation)
		_palm.rotation = 0.3 + 0.47 * sin(wave_t * 14.0 - 1.15)
		_palm.modulate.a = smoothstep(0.1, 0.55, greet)
	_pose_face(joy, sadness, think, nap, look, drag, cheer)
	_eyes.scale.y *= 1.0 - 0.20 * sit


func _pose_face(joy: float, sadness: float, think: float, nap: float, look: float, drag: float, cheer: float) -> void:
	var blink := maxf(nap, 1.0 - absf(_blink_in) / 0.15)
	_smiling.visible = joy > 0.28
	_closed.visible = not _smiling.visible and blink > 0.57
	_eyes.visible = not _smiling.visible and not _closed.visible
	_eyes.scale.y = maxf(0.05, 1.0 - blink + 0.06 * sadness + drag * 0.05)
	var gaze := Vector2(look * 1.6 + think * (1.3 + sin(_clock * 2.1)), -2.2 * think - 0.42 * absf(look))
	_eyes.position = _eyes.pivot - _head.pivot + gaze
	_closed.position = _eyes.position
	_worried.visible = sadness > 0.25
	_pucker.visible = not _worried.visible and maxf(drag, maxf(nap, think)) > 0.35
	_mouth.visible = not _worried.visible and not _pucker.visible
	_mouth.scale.y = 1.0 + 0.33 * joy
	_sparks.visible = joy > 0.05
	_sparks.modulate.a = joy
	_sparks.scale.x = 0.945 + 0.005 * cheer
	_doze.visible = nap > 0.05
	if _doze.visible:
		_doze.position.y = _doze.pivot.y - CENTER.y + 2.0 * sin(_clock * 3.5)
		_doze.modulate.a = nap
	for i in 3:
		var dot := _thoughts[i]
		dot.visible = think > 0.05
		if dot.visible:
			var pulse := 0.5 + 0.5 * sin(_clock * 5.25 - i * 1.28)
			dot.position = dot.pivot - CENTER + Vector2(i * 5.0, -i * 6.2 - pulse * 1.8)
			dot.scale = Vector2.ONE * (0.56 + pulse * 0.42)
			dot.modulate.a = think * (0.65 + 0.35 * pulse)
