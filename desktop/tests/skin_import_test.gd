extends SceneTree

## 仅在 TEMP 下的全新用户目录中运行，并显式设置 ZZBUDDY_TEST_SKINS=1。
## godot --headless --path desktop --script res://tests/skin_import_test.gd
const FIXTURES = ["小橘.png", "photo.jpeg", "photo.webp", "invalid.png", "empty.png", "large.png", "wide.png"]
var _failed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, detail: String) -> bool:
	if not ok:
		_failed = true
		push_error(detail)
	return ok


func _safe_directory() -> bool:
	var temp := OS.get_environment("TEMP").replace("\\", "/").simplify_path().trim_suffix("/")
	var data := ProjectSettings.globalize_path("user://").replace("\\", "/").simplify_path()
	if OS.get_name() == "Windows":
		temp = temp.to_lower()
		data = data.to_lower()
	return OS.get_environment("ZZBUDDY_TEST_SKINS") == "1" and temp.is_absolute_path() and data.begins_with(temp + "/")


func _run() -> void:
	var skins = root.get_node("SkinManager")
	if not _safe_directory() or FileAccess.file_exists(skins.SKINS_CONFIG_PATH) or not skins.get_custom_skins().is_empty():
		print("SKIP skin import: set ZZBUDDY_TEST_SKINS=1 and use a fresh user directory under TEMP")
		quit()
		return
	var temp := OS.get_environment("TEMP").replace("\\", "/")
	var folder := temp.path_join("zzbuddy-skin-%d-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec(), randi()])
	if DirAccess.make_dir_absolute(folder) != OK:
		push_error("无法创建独立皮肤样本目录")
		quit(1)
		return
	var completed := _check(_make_fixtures(folder), "无法生成测试图片") and _test_images(skins, folder)
	if completed:
		_test_missing_skin(skins)
	for name in FIXTURES:
		var path := folder.path_join(name)
		if FileAccess.file_exists(path):
			_check(DirAccess.remove_absolute(path) == OK, "无法清理测试图片 " + name)
	_check(DirAccess.remove_absolute(folder) == OK, "无法清理测试目录")
	if FileAccess.file_exists(skins.SKINS_CONFIG_PATH):
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(skins.SKINS_CONFIG_PATH)) == OK, "无法清理测试配置")
	if completed and not _failed:
		print("PASS desktop skin import")
	quit(0 if completed and not _failed else 1)


func _test_missing_skin(skins) -> void:
	# 旧配置里的皮肤可能已下架，其他解锁记录和配饰应保留。
	var file := FileAccess.open(skins.SKINS_CONFIG_PATH, FileAccess.WRITE)
	if not _check(file != null, "无法创建旧版皮肤配置"):
		return
	file.store_string(JSON.stringify({
		"current_skin": "retired_skin",
		"unlocked_skins": ["fox_orange", "cat", "retired_skin"],
		"accessories": {"neck": "bell"}
	}))
	file.close()
	var fresh = load("res://scripts/pet/skin_manager.gd").new()
	root.add_child(fresh)
	_check(fresh.get_current_skin_id() == "fox_orange", "已下架的皮肤应回退至默认狐狸")
	_check(not fresh.is_skin_unlocked("retired_skin") and fresh.is_skin_unlocked("cat"), "旧档解锁记录异常")
	_check(fresh.get_equipped_accessory("neck") == "bell", "旧档配饰丢失")
	fresh.free()


func _make_fixtures(folder: String) -> bool:
	var png := Image.create_empty(1152, 640, false, Image.FORMAT_RGBA8)
	png.fill(Color.TRANSPARENT)
	if png.save_png(folder.path_join("empty.png")) != OK:
		return false
	# 裁边后为 1024 × 512，保留中心透明孔和左上半透明色块。
	png.fill_rect(Rect2i(64, 64, 1024, 512), Color.ORANGE)
	png.fill_rect(Rect2i(512, 256, 128, 128), Color.TRANSPARENT)
	png.fill_rect(Rect2i(80, 80, 128, 128), Color(1, 0.5, 0, 0.5))
	if png.save_png(folder.path_join("小橘.png")) != OK:
		return false
	var photo := Image.create_empty(80, 40, false, Image.FORMAT_RGB8)
	photo.fill(Color.BLUE)
	if photo.save_jpg(folder.path_join("photo.jpeg")) != OK or photo.save_webp(folder.path_join("photo.webp")) != OK:
		return false
	var wide := Image.create_empty(8193, 2, false, Image.FORMAT_RGB8)
	wide.fill(Color.RED)
	if wide.save_png(folder.path_join("wide.png")) != OK:
		return false
	var invalid := FileAccess.open(folder.path_join("invalid.png"), FileAccess.WRITE)
	if not invalid or not invalid.store_string("not an image"):
		return false
	invalid.close()
	# 用有效 PNG 加尾部填充验证文件限制，不分配巨型位图。
	var large := FileAccess.open(folder.path_join("large.png"), FileAccess.WRITE)
	if not large or not large.store_buffer(photo.save_png_to_buffer()):
		return false
	var result := large.resize(10 * 1024 * 1024 + 1)
	large.close()
	return result == OK


func _test_images(skins, folder: String) -> bool:
	for name in ["photo.jpeg", "photo.webp"]:
		var photo: Dictionary = skins.prepare_image_skin(folder.path_join(name))
		_check(photo.get("error") == "" and photo.get("image") is Image and photo.image.get_size() == Vector2i(80, 40), "应支持 " + name)
	for name in ["invalid.png", "empty.png", "large.png", "wide.png"]:
		var rejected: Dictionary = skins.prepare_image_skin(folder.path_join(name))
		_check(rejected.get("error") is String and not rejected.error.is_empty(), "应拒绝 " + name)

	var source := folder.path_join("小橘.png")
	var original := FileAccess.get_file_as_bytes(source)
	var ready: Dictionary = skins.prepare_image_skin(source)
	if not _check(ready.get("error") == "" and ready.get("image") is Image, "无法导入透明 PNG"):
		return false
	_check(ready.get("name") == "小橘" and ready.get("width") == 1152 and ready.get("height") == 640, "原图信息错误")
	var image: Image = ready.image
	if not _check(image.get_size() == Vector2i(512, 256), "应先裁透明边再等比缩小"):
		return false
	_check(image.get_pixel(256, 128).a == 0.0 and absf(image.get_pixel(32, 32).a - 0.5) < 0.01, "透明度丢失")
	_check(skins.get_custom_skins().is_empty(), "预览不应直接保存皮肤")
	var id: String = skins.save_image_skin(image, "橘子")
	if not _check(not id.is_empty() and skins.change_skin(id), "无法保存或穿戴自定义皮肤"):
		return false
	var copy: String = skins.CUSTOM_SKINS_DIR + id + ".png"
	var meta: String = skins.CUSTOM_SKINS_DIR + id + ".json"
	_check(skins.get_current_skin_id() == id and skins.get_current_skin().get("name") == "橘子", "穿戴状态或名称不正确")
	_check(FileAccess.file_exists(copy) and FileAccess.file_exists(meta), "缺少皮肤副本或描述文件")
	_check(skins.remove_custom_skin(id) and skins.get_current_skin_id() == "fox_orange", "删除当前皮肤后应恢复默认狐狸")
	_check(skins.get_custom_skins().is_empty() and not FileAccess.file_exists(copy) and not FileAccess.file_exists(meta), "删除后仍残留自定义皮肤")
	return _check(FileAccess.get_file_as_bytes(source) == original, "导入和删除不能改动源文件")
