extends RefCounted

## 只保存主题标识。聊天和模型配置不参与读写。
const PATH := "user://appearance.cfg"
const DEFAULT := "meadow"
const STYLES := {
	"meadow": {
		"name": "橘子山丘", "banner": preload("res://assets/meadow.svg"),
		"ink": Color("#482e29"), "muted": Color("#80695d"), "accent": Color("#b9471a"),
		"positive": Color("#16765f"), "paper": Color("#fffdf8"), "field": Color("#ffffff"),
		"border": Color("#eedfd1"), "soft": Color("#ffead7"), "reply": Color("#ffeedb"), "mine": Color("#d9f3e8"),
		"primary": Color("#c74b19"), "on_primary": Color("#fffdf8"), "subtitle": Color("#7f5237"), "desk": Color("#e0ede6"),
	},
	"sakura": {
		"name": "春日樱桥", "banner": preload("res://assets/theme_sakura.svg"),
		"ink": Color("#532f42"), "muted": Color("#83586e"), "accent": Color("#a12e60"),
		"positive": Color("#14705d"), "paper": Color("#fff8fb"), "field": Color("#ffffff"),
		"border": Color("#ecd7e1"), "soft": Color("#ffdeeb"), "reply": Color("#fbe4ee"), "mine": Color("#ece6fc"),
		"primary": Color("#b93369"), "on_primary": Color("#ffffff"), "subtitle": Color("#854163"), "desk": Color("#f6dfea"),
	},
	"forest": {
		"name": "薄荷松林", "banner": preload("res://assets/theme_forest.svg"),
		"ink": Color("#173f38"), "muted": Color("#456b61"), "accent": Color("#106955"),
		"positive": Color("#247046"), "paper": Color("#f4fbf6"), "field": Color("#ffffff"),
		"border": Color("#cde2d9"), "soft": Color("#d3f2e5"), "reply": Color("#dfefdf"), "mine": Color("#d2f1ee"),
		"primary": Color("#10735f"), "on_primary": Color("#ffffff"), "subtitle": Color("#305e50"), "desk": Color("#cbe3d4"),
	},
	"sea": {
		"name": "晴空海岸", "banner": preload("res://assets/theme_sea.svg"),
		"ink": Color("#153952"), "muted": Color("#49687e"), "accent": Color("#005e9b"),
		"positive": Color("#106f64"), "paper": Color("#f5fbff"), "field": Color("#ffffff"),
		"border": Color("#cde3ef"), "soft": Color("#d5edff"), "reply": Color("#ddf0fe"), "mine": Color("#d7f3ed"),
		"primary": Color("#086ca6"), "on_primary": Color("#ffffff"), "subtitle": Color("#235675"), "desk": Color("#c9e6f6"),
	},
	"night": {
		"name": "星河夜航", "banner": preload("res://assets/theme_night.svg"),
		"ink": Color("#f2f1ff"), "muted": Color("#bdc7e0"), "accent": Color("#d1c5ff"),
		"positive": Color("#80e3ca"), "paper": Color("#1c2239"), "field": Color("#262f4a"),
		"border": Color("#414961"), "soft": Color("#3e3a69"), "reply": Color("#303b59"), "mine": Color("#4a4075"),
		"primary": Color("#b5acff"), "on_primary": Color("#211b48"), "subtitle": Color("#d5dcff"), "desk": Color("#151b33"),
	},
	"lantern": {
		"name": "灯火长街", "banner": preload("res://assets/theme_lantern.svg"),
		"ink": Color("#fff3e0"), "muted": Color("#e0bdc2"), "accent": Color("#ffcc85"),
		"positive": Color("#91e0c8"), "paper": Color("#33202c"), "field": Color("#422b39"),
		"border": Color("#694553"), "soft": Color("#633b3e"), "reply": Color("#503040"), "mine": Color("#674136"),
		"primary": Color("#ffc078"), "on_primary": Color("#481b27"), "subtitle": Color("#ffe2be"), "desk": Color("#291b28"),
	},
}

static func load_id(path := PATH) -> String:
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return DEFAULT
	var id = config.get_value("appearance", "theme", DEFAULT)
	return id if id is String and STYLES.has(id) else DEFAULT

static func save_id(id: String, path := PATH) -> bool:
	if not STYLES.has(id):
		return false
	var config := ConfigFile.new()
	config.set_value("appearance", "theme", id)
	return config.save(path) == OK
