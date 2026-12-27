extends Node

## 皮肤管理器
## 管理宠物的外观皮肤，支持多皮肤切换和换装系统

signal skin_changed(skin_id: String)
signal skin_loaded(skin_data: Dictionary)
signal skin_list_updated()
signal accessory_changed(slot: String, accessory_id: String)

## 配置
const SkinImage = preload("res://scripts/pet/skin_image.gd")
const SKINS_DIR: String = "user://skins/"
const CUSTOM_SKINS_DIR: String = "user://skins/custom/"
const SKINS_CONFIG_PATH: String = "user://skins_config.json"
const DEFAULT_SKIN_ID: String = "fox_orange"

## 当前状态
var current_skin_id: String = DEFAULT_SKIN_ID
var current_skin_data: Dictionary = {}
var unlocked_skins: Array = [DEFAULT_SKIN_ID]
var equipped_accessories: Dictionary = {}

## 缓存
var _skin_cache: Dictionary = {}
var _texture_cache: Dictionary = {}
var _custom_skins: Array = []


func _ready() -> void:
	_load_skins_config()
	_load_default_skins()
	_load_custom_skins()
	print("[SkinManager] Initialized with %d built-in skins, %d custom skins" % [_skin_cache.size() - _custom_skins.size(), _custom_skins.size()])


## 不跟随指向其他目录的链接，尤其避免删除自定义皮肤时越界。
func _custom_directory() -> DirAccess:
	var dir := DirAccess.open("user://")
	if not dir:
		return null
	for part in ["skins", "custom"]:
		if not dir.dir_exists(part) and dir.make_dir(part) != OK:
			return null
		if dir.is_link(part) or dir.change_dir(part) != OK:
			return null
	return dir


func _load_skins_config() -> void:
	if not FileAccess.file_exists(SKINS_CONFIG_PATH):
		return
	var file := FileAccess.open(SKINS_CONFIG_PATH, FileAccess.READ)
	if not file:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) == OK and json.data is Dictionary:
		var cfg: Dictionary = json.data
		if cfg.get("current_skin") is String:
			current_skin_id = cfg.current_skin
		if cfg.get("unlocked_skins") is Array:
			unlocked_skins = [DEFAULT_SKIN_ID]
			for id in cfg.unlocked_skins:
				if id is String and not unlocked_skins.has(id):
					unlocked_skins.append(id)
		if cfg.get("accessories") is Dictionary:
			equipped_accessories = cfg.accessories


func save_skins_config() -> void:
	var file := FileAccess.open(SKINS_CONFIG_PATH, FileAccess.WRITE)
	if not file:
		return
	file.store_string(JSON.stringify({
		"current_skin": current_skin_id,
		"unlocked_skins": unlocked_skins,
		"accessories": equipped_accessories
	}, "\t"))


func _load_default_skins() -> void:
	# 橙色狐狸 (默认)
	_register_skin({
		"id": "fox_orange",
		"name": "橙色小狐狸",
		"author": "zzBuddy",
		"type": "2d",
		"description": "活泼可爱的橙色小狐狸",
		"thumbnail": "",
		"config": {
			"frame_size": 128,
			"fps": 8,
			"bounding_box": {"width": 100, "height": 100},
			"scale": 1.0,
			"color": "#FF8833"
		}
	})
	# 白色狐狸
	_register_skin({
		"id": "fox_white",
		"name": "雪狐",
		"author": "zzBuddy",
		"type": "2d",
		"description": "纯洁优雅的白色雪狐",
		"thumbnail": "",
		"config": {
			"frame_size": 128,
			"fps": 8,
			"bounding_box": {"width": 100, "height": 100},
			"scale": 1.0,
			"color": "#F5F5F5"
		},
		"unlock_condition": {"type": "social", "value": 30}
	})
	# 黑色狐狸
	_register_skin({
		"id": "fox_black",
		"name": "黑狐",
		"author": "zzBuddy",
		"type": "2d",
		"description": "神秘帅气的黑色狐狸",
		"thumbnail": "",
		"config": {
			"frame_size": 128,
			"fps": 8,
			"bounding_box": {"width": 100, "height": 100},
			"scale": 1.0,
			"color": "#333344"
		},
		"unlock_condition": {"type": "interaction", "value": 50}
	})
	# 小熊猫
	_register_skin({
		"id": "panda",
		"name": "小熊猫",
		"author": "zzBuddy",
		"type": "2d",
		"description": "黑白相间的萌萌小熊猫",
		"thumbnail": "",
		"config": {
			"frame_size": 128,
			"fps": 8,
			"bounding_box": {"width": 100, "height": 100},
			"scale": 1.0,
			"color": "#333333"
		},
		"unlock_condition": {"type": "social", "value": 30}
	})
	# 小猫咪
	_register_skin({
		"id": "cat",
		"name": "小猫咪",
		"author": "zzBuddy",
		"type": "2d",
		"description": "慵懒可爱的小猫咪",
		"thumbnail": "",
		"config": {
			"frame_size": 128,
			"fps": 8,
			"bounding_box": {"width": 100, "height": 100},
			"scale": 0.95,
			"color": "#FFAA55"
		},
		"unlock_condition": {"type": "interaction", "value": 50}
	})


func _register_skin(skin_data: Dictionary) -> void:
	var skin_id: String = skin_data.get("id", "")
	if skin_id.is_empty():
		return
	_skin_cache[skin_id] = skin_data


## 配置只可引用同目录、同名的皮肤副本。载入和删除时都校验。
func _valid_custom_paths(data: Dictionary) -> bool:
	var id = data.get("id")
	if not id is String or not id.is_valid_filename() or id in ["", ".", ".."]:
		return false
	var path = data.get("image_path", "")
	if not path is String:
		return false
	if path.is_empty():
		return true
	var ext := String(path).get_extension()
	return ext in ["png", "jpg", "jpeg", "webp"] and path == CUSTOM_SKINS_DIR + id + "." + ext


func _valid_custom_skin(data: Dictionary, dir: DirAccess) -> bool:
	if not dir or not _valid_custom_paths(data) or _skin_cache.has(data.id):
		return false
	if not data.get("name", "") is String or not data.get("config", {}) is Dictionary:
		return false
	var path: String = data.get("image_path", "")
	if path.is_empty():
		return data.get("type") != "image"
	return dir.file_exists(path.get_file()) and not dir.is_link(path.get_file())


func _register_custom_skin(data: Dictionary) -> void:
	data["is_custom"] = true
	_custom_skins.append(data)
	_register_skin(data)
	if not unlocked_skins.has(data.id):
		unlocked_skins.append(data.id)


func _load_custom_skins() -> void:
	for old in _custom_skins:
		_skin_cache.erase(old.id)
		_texture_cache.erase(old.id)
	_custom_skins.clear()
	var dir := _custom_directory()
	if dir:
		for filename in dir.get_files():
			if not filename.ends_with(".json") or dir.is_link(filename):
				continue
			var file := FileAccess.open(CUSTOM_SKINS_DIR + filename, FileAccess.READ)
			if not file or file.get_length() > 65536:
				continue
			var json := JSON.new()
			if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
				continue
			var data: Dictionary = json.data
			if data.get("id") == filename.get_basename() and _valid_custom_skin(data, dir):
				_register_custom_skin(data)

	# 皮肤副本才是自定义皮肤的依据。即使配置丢失也能使用，文件已移除则恢复默认。
	for id in unlocked_skins.duplicate():
		if not _skin_cache.has(id):
			unlocked_skins.erase(id)
	if not _can_equip(current_skin_id):
		current_skin_id = DEFAULT_SKIN_ID
	current_skin_data = _skin_cache[current_skin_id].duplicate(true)


## 获取所有内置皮肤
func get_built_in_skins() -> Array:
	var skins: Array = []
	for skin_id in _skin_cache.keys():
		var skin_data: Dictionary = _skin_cache[skin_id].duplicate()
		if not skin_data.get("is_custom", false):
			skin_data["unlocked"] = unlocked_skins.has(skin_id)
			skins.append(skin_data)
	return skins


## 获取所有自定义皮肤
func get_custom_skins() -> Array:
	var result: Array = []
	for skin_item in _custom_skins:
		var skin_data: Dictionary = skin_item
		var data: Dictionary = skin_data.duplicate()
		data["unlocked"] = true  # 自定义皮肤默认已解锁
		result.append(data)
	return result


## 获取所有可用皮肤（内置+自定义）
func get_available_skins() -> Array:
	var skins: Array = []
	for skin_id in _skin_cache.keys():
		var skin_data: Dictionary = _skin_cache[skin_id].duplicate()
		if skin_data.get("is_custom", false):
			skin_data["unlocked"] = true
		else:
			skin_data["unlocked"] = unlocked_skins.has(skin_id)
		skins.append(skin_data)
	return skins


## 兼容旧接口：返回所有皮肤
func get_all_skins() -> Array:
	return get_available_skins()


## 获取当前皮肤ID
func get_current_skin_id() -> String:
	return current_skin_id


## 判断是否为内置皮肤
func is_built_in_skin(skin_id: String) -> bool:
	return _skin_cache.has(skin_id) and not _skin_cache[skin_id].get("is_custom", false)


## 获取某槽位当前装备的配饰ID
func get_equipped_accessory(slot: String) -> String:
	return str(equipped_accessories.get(slot, "none"))


## 加载自定义皮肤贴图（带缓存）
func load_skin_texture(skin_id: String) -> Texture2D:
	var data: Dictionary = _skin_cache.get(skin_id, {})
	if not data.get("is_custom", false) or not _valid_custom_paths(data) or data.id != skin_id:
		return null
	var path: String = data.get("image_path", "")
	if path.is_empty() or not FileAccess.file_exists(path):
		_texture_cache.erase(skin_id)
		return null
	if _texture_cache.has(skin_id):
		return _texture_cache[skin_id]
	var dir := _custom_directory()
	if not dir or dir.is_link(path.get_file()):
		return null
	var image: Image = prepare_image_skin(path).image
	if image == null:
		return null
	data["image_hash"] = SkinImage.fingerprint(image)
	return _cache_skin_texture(skin_id, image)


func _cache_skin_texture(skin_id: String, img: Image) -> Texture2D:
	var tex := SkinImage.texture(img)
	_texture_cache[skin_id] = tex
	return tex


## 仅预览，不写文件也不改变正在使用的皮肤。
func prepare_image_skin(path: String) -> Dictionary:
	return SkinImage.prepare(path)


func find_image_skin(image: Image) -> String:
	var prepared := SkinImage.normalize(image)
	if prepared == null:
		return ""
	return _find_image_hash(SkinImage.fingerprint(prepared))


func _find_image_hash(fingerprint: String) -> String:
	for data in _custom_skins:
		# 旧版副本没有像素摘要，首次读取时在内存中补齐。
		if data.has("image_hash") and data.image_hash != fingerprint:
			continue
		if load_skin_texture(data.id) != null and data.get("image_hash") == fingerprint:
			return data.id
	return ""


func save_image_skin(image: Image, display_name: String) -> String:
	var prepared := SkinImage.normalize(image)
	if prepared == null:
		return ""
	var fingerprint := SkinImage.fingerprint(prepared)
	var existing := _find_image_hash(fingerprint)
	if not existing.is_empty():
		return existing

	# 使用随机文件名，皮肤 ID 不泄露源路径或图片摘要，且不会覆盖旧副本。
	var dir := _custom_directory()
	if not dir:
		return ""
	var id := "custom_" + Crypto.new().generate_random_bytes(16).hex_encode()
	var filename := id + ".png"
	if _skin_cache.has(id) or dir.file_exists(filename) or dir.file_exists(id + ".json"):
		return ""
	var path := CUSTOM_SKINS_DIR + filename
	if prepared.save_png(path) != OK:
		if dir.file_exists(filename):
			dir.remove(filename)
		return ""

	var sample := prepared.get_pixel(prepared.get_width() >> 1, prepared.get_height() >> 1)
	var label := display_name.strip_edges()
	var data := {
		"id": id,
		"name": label if not label.is_empty() else "自定义皮肤",
		"author": "自定义",
		"type": "image",
		"description": "自定义图片皮肤",
		"image_path": path,
		"image_hash": fingerprint,
		"config": {"color": "#" + sample.to_html(false).to_upper(), "scale": 1.0}
	}
	if not add_custom_skin(data):
		dir.remove(filename)
		return ""
	if not _texture_cache.has(id):
		_cache_skin_texture(id, prepared)
	return id


## 兼容旧接口，一次完成导入与保存。
func add_custom_image_skin(source_path: String) -> String:
	var result := prepare_image_skin(source_path.strip_edges())
	if not result.error.is_empty():
		return ""
	return save_image_skin(result.image, result.name)


## 添加自定义皮肤
func add_custom_skin(skin_data: Dictionary) -> bool:
	var dir := _custom_directory()
	if not _valid_custom_skin(skin_data, dir):
		return false
	var filename: String = skin_data.id + ".json"
	if dir.file_exists(filename):
		return false

	skin_data = skin_data.duplicate(true)
	skin_data["is_custom"] = true
	var payload := JSON.stringify(skin_data, "\t").to_utf8_buffer()
	if payload.size() > 65536:
		return false
	var file := FileAccess.open(CUSTOM_SKINS_DIR + filename, FileAccess.WRITE)
	if not file:
		return false
	var written := file.store_buffer(payload)
	file.flush()
	var status := file.get_error()
	file.close()
	if not written or status != OK:
		dir.remove(filename)
		return false

	_register_custom_skin(skin_data)
	save_skins_config()
	skin_list_updated.emit()
	return true


## 删除自定义皮肤
func remove_custom_skin(skin_id: String) -> bool:
	if not _skin_cache.has(skin_id):
		return false

	var skin_data: Dictionary = _skin_cache[skin_id]
	if not skin_data.get("is_custom", false):
		return false  # 不能删除内置皮肤
	if not _valid_custom_paths(skin_data) or skin_data.id != skin_id:
		return false

	var dir := _custom_directory()
	if not dir:
		return false
	var files := [skin_id + ".json"]
	var image_path: String = skin_data.get("image_path", "")
	if not image_path.is_empty():
		files.append(image_path.get_file())
	for filename in files:
		if dir.file_exists(filename) and dir.is_link(filename):
			return false
	for filename in files:
		if dir.file_exists(filename) and dir.remove(filename) != OK:
			return false

	# 从缓存中移除
	_skin_cache.erase(skin_id)
	_texture_cache.erase(skin_id)
	unlocked_skins.erase(skin_id)

	# 从自定义列表中移除
	for i in range(_custom_skins.size()):
		if _custom_skins[i].get("id") == skin_id:
			_custom_skins.remove_at(i)
			break

	# 如果是当前皮肤，切换回默认
	if current_skin_id == skin_id:
		set_current_skin(DEFAULT_SKIN_ID)
	else:
		save_skins_config()
	skin_list_updated.emit()

	return true


## 设置当前皮肤（别名，兼容 desktop_pet.gd）
func set_current_skin(skin_id: String) -> bool:
	return change_skin(skin_id)


func get_current_skin() -> Dictionary:
	if _skin_cache.has(current_skin_id):
		return _skin_cache[current_skin_id].duplicate()
	return {}


func _can_equip(skin_id: String) -> bool:
	if not _skin_cache.has(skin_id) or not unlocked_skins.has(skin_id):
		return false
	var data: Dictionary = _skin_cache[skin_id]
	return data.get("image_path", "") == "" or load_skin_texture(skin_id) != null


func change_skin(skin_id: String) -> bool:
	if not _can_equip(skin_id):
		return false
	current_skin_id = skin_id
	current_skin_data = _skin_cache[skin_id].duplicate(true)
	save_skins_config()
	skin_changed.emit(skin_id)
	skin_loaded.emit(current_skin_data)
	return true


func unlock_skin(skin_id: String) -> bool:
	if not _skin_cache.has(skin_id):
		return false
	if unlocked_skins.has(skin_id):
		return true
	unlocked_skins.append(skin_id)
	save_skins_config()
	skin_list_updated.emit()
	return true


func is_skin_unlocked(skin_id: String) -> bool:
	return unlocked_skins.has(skin_id)


func get_skin_config() -> Dictionary:
	if current_skin_data.is_empty():
		change_skin(current_skin_id)
	return current_skin_data.get("config", {})


func get_skin_color() -> Color:
	var config: Dictionary = get_skin_config()
	var color_str: String = config.get("color", "#FF8833")
	return Color(color_str)


## 获取皮肤颜色（用于 desktop_pet.gd 的 _apply_built_in_skin_appearance）
func get_skin_color_by_id(skin_id: String) -> Color:
	if _skin_cache.has(skin_id):
		var skin_data: Dictionary = _skin_cache[skin_id]
		var config: Dictionary = skin_data.get("config", {})
		var color_str: String = config.get("color", "#FF8833")
		return Color(color_str)
	return Color("#FF8833")


## 配饰系统（可选）
func get_accessory_slots() -> Array:
	return ["head", "neck", "back"]


func get_accessories_for_slot(slot: String) -> Dictionary:
	var accessories := {
		"head": {
			"none": {"name": "无"},
			"bow": {"name": "蝴蝶结", "unlock": "default"},
			"hat_cowboy": {"name": "牛仔帽", "unlock": "achievement_explorer"},
			"headphones": {"name": "耳机", "unlock": "social_100"},
			"crown": {"name": "小皇冠", "unlock": "loyalty_max"}
		},
		"neck": {
			"none": {"name": "无"},
			"bell": {"name": "铃铛", "unlock": "default"},
			"scarf": {"name": "围巾", "unlock": "achievement_first_mine"},
			"bowtie": {"name": "领结", "unlock": "social_50"}
		},
		"back": {
			"none": {"name": "无"},
			"backpack": {"name": "小背包", "unlock": "explore_10_chunks"},
			"wings": {"name": "小翅膀", "unlock": "achievement_night_guard"}
		}
	}
	return accessories.get(slot, {})


func equip_accessory(slot: String, accessory_id: String) -> bool:
	equipped_accessories[slot] = accessory_id
	save_skins_config()
	accessory_changed.emit(slot, accessory_id)
	return true


func unequip_accessory(slot: String) -> void:
	if equipped_accessories.has(slot):
		equipped_accessories.erase(slot)
		save_skins_config()
		accessory_changed.emit(slot, "")


func get_equipped_accessories() -> Dictionary:
	return equipped_accessories.duplicate()


func get_sync_data() -> Dictionary:
	return {
		"skin_id": current_skin_id,
		"accessories": equipped_accessories.duplicate(),
		"color": get_skin_config().get("color", "#FF8833")
	}


func apply_sync_data(data: Dictionary) -> void:
	var skin_id: String = data.get("skin_id", DEFAULT_SKIN_ID)
	if skin_id != current_skin_id and is_skin_unlocked(skin_id):
		change_skin(skin_id)
	var accessories: Dictionary = data.get("accessories", {})
	for slot in accessories.keys():
		equip_accessory(slot, accessories[slot])
