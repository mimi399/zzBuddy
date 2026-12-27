extends RefCounted

## 预览和重载使用同一份受限的内存缓冲区。先读尺寸再解码，避免小文件展开为超大位图。
const MAX_BYTES := 10 * 1024 * 1024
const MAX_EDGE := 8192
const MAX_PIXELS := 4096 * 4096
const STORED_EDGE := 512


static func prepare(path: String) -> Dictionary:
	var info := {"error": "", "name": path.get_file().get_basename(), "image": null, "width": 0, "height": 0}
	var ext := path.get_extension().to_lower()
	if ext not in ["png", "jpg", "jpeg", "webp"]:
		info.error = "请选择 PNG、JPG 或 WebP"
		return info
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		info.error = "图片不存在或无法读取"
		return info
	var size := file.get_length()
	if size <= 0 or size > MAX_BYTES:
		info.error = "图片文件为空" if size <= 0 else "图片大小不能超过 10 MiB"
		return info
	var bytes := file.get_buffer(size)
	file.close()
	var bounds := Vector2i.ZERO
	if bytes.size() == size:
		match ext:
			"png": bounds = _png_size(bytes)
			"jpg", "jpeg": bounds = _jpeg_size(bytes)
			"webp": bounds = _webp_size(bytes)
	if bounds.x <= 0 or bounds.y <= 0:
		info.error = "请换一张有效的静态图片"
		return info
	info.width = bounds.x
	info.height = bounds.y
	if not _allowed(bounds):
		info.error = "最长边不能超过 8192 像素" if maxi(bounds.x, bounds.y) > MAX_EDGE else "总像素不能超过 4096 × 4096"
		return info

	var image := Image.new()
	var status := ERR_FILE_UNRECOGNIZED
	match ext:
		"png": status = image.load_png_from_buffer(bytes)
		"jpg", "jpeg": status = image.load_jpg_from_buffer(bytes)
		"webp": status = image.load_webp_from_buffer(bytes)
	if status != OK or image.is_empty() or image.get_size() != bounds:
		info.error = "图片解码失败，请重新保存后再试"
		return info
	info.image = normalize(image, true)
	if info.image == null:
		info.error = "图片完全透明，请换一张"
	return info


static func _allowed(size: Vector2i) -> bool:
	return maxi(size.x, size.y) <= MAX_EDGE and size.x * size.y <= MAX_PIXELS


## 仅在需要修改像素时创建副本，不修改调用者的原图。
static func normalize(image: Image, take_ownership := false) -> Image:
	if image == null or image.is_empty() or image.is_compressed() or not _allowed(image.get_size()):
		return null
	var used := image.get_used_rect()
	if not used.has_area():
		return null
	var copy := image
	if used.size != image.get_size():
		copy = image.get_region(used)
	var longest := maxi(used.size.x, used.size.y)
	if copy.get_format() != Image.FORMAT_RGBA8 or copy.has_mipmaps() or longest > STORED_EDGE:
		if copy == image and not take_ownership:
			copy = image.duplicate() as Image
		copy.clear_mipmaps()
		copy.convert(Image.FORMAT_RGBA8)
		if longest > STORED_EDGE:
			var scale := float(STORED_EDGE) / longest
			copy.fix_alpha_edges()
			copy.resize(maxi(1, roundi(used.size.x * scale)), maxi(1, roundi(used.size.y * scale)), Image.INTERPOLATE_LANCZOS)
			used = copy.get_used_rect()
			if not used.has_area():
				return null
			if used.size != copy.get_size():
				copy = copy.get_region(used)
	return copy


## 尺寸和规范化后的像素共同决定是否为同一张皮肤，与文件名和编码无关。
static func fingerprint(image: Image) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_SHA256)
	context.update(("%dx%d:" % [image.get_width(), image.get_height()]).to_utf8_buffer())
	context.update(image.get_data())
	return context.finish().hex_encode()


## 预览和穿戴均使用相同的缩小滤镜，不改变原图或参与去重的像素。
static func texture(image: Image) -> Texture2D:
	if image == null or image.is_empty():
		return null
	var copy := image.duplicate() as Image
	copy.fix_alpha_edges()
	copy.generate_mipmaps()
	return ImageTexture.create_from_image(copy)


static func _be16(bytes: PackedByteArray, offset: int) -> int:
	return (bytes[offset] << 8) | bytes[offset + 1]


static func _png_size(bytes: PackedByteArray) -> Vector2i:
	if bytes.size() < 45 or bytes.slice(0, 16).hex_encode() != "89504e470d0a1a0a0000000d49484452":
		return Vector2i.ZERO
	if bytes.slice(bytes.size() - 12).hex_encode() != "0000000049454e44ae426082":
		return Vector2i.ZERO
	return Vector2i((_be16(bytes, 16) << 16) | _be16(bytes, 18), (_be16(bytes, 20) << 16) | _be16(bytes, 22))


static func _jpeg_size(bytes: PackedByteArray) -> Vector2i:
	var size := bytes.size()
	if size < 12 or _be16(bytes, 0) != 0xffd8 or _be16(bytes, size - 2) != 0xffd9:
		return Vector2i.ZERO
	# 跳过 APP、EXIF 和量化表等段，找到实际图像的 SOF，不解析内嵌缩略图。
	var pos := 2
	while pos + 4 < size and bytes[pos] == 0xff:
		while pos < size and bytes[pos] == 0xff:
			pos += 1
		if pos + 3 > size:
			break
		var marker := bytes[pos]
		pos += 1
		var length := _be16(bytes, pos)
		if length < 2 or pos + length > size or marker == 0xda:
			break
		if marker in [0xc0, 0xc1, 0xc2] and length >= 8:
			return Vector2i(_be16(bytes, pos + 5), _be16(bytes, pos + 3))
		pos += length
	return Vector2i.ZERO


static func _webp_size(bytes: PackedByteArray) -> Vector2i:
	var size := bytes.size()
	if size < 20 or bytes.slice(0, 4).get_string_from_ascii() != "RIFF" or bytes.decode_u32(4) + 8 != size \
			or bytes.slice(8, 12).get_string_from_ascii() != "WEBP":
		return Vector2i.ZERO
	# 扩展 WebP 还需核对画布和实际帧尺寸，避免只检查 VP8X 而忽略真实像素数。
	var canvas := Vector2i.ZERO
	var frame := Vector2i.ZERO
	var pos := 12
	while pos + 8 <= size:
		var kind := bytes.slice(pos, pos + 4).get_string_from_ascii()
		var length := bytes.decode_u32(pos + 4)
		pos += 8
		if length > size - pos:
			return Vector2i.ZERO
		match kind:
			"VP8X":
				if length != 10 or pos != 20 or bytes[pos] & 2:
					return Vector2i.ZERO
				canvas.x = 1 + bytes.decode_u16(pos + 4) + (bytes[pos + 6] << 16)
				canvas.y = 1 + bytes.decode_u16(pos + 7) + (bytes[pos + 9] << 16)
			"VP8 ":
				if length < 10 or frame != Vector2i.ZERO or bytes.slice(pos + 3, pos + 6).hex_encode() != "9d012a":
					return Vector2i.ZERO
				frame = Vector2i(bytes.decode_u16(pos + 6) & 0x3fff, bytes.decode_u16(pos + 8) & 0x3fff)
			"VP8L":
				if length < 5 or frame != Vector2i.ZERO or bytes[pos] != 0x2f:
					return Vector2i.ZERO
				var bits := bytes.decode_u32(pos + 1)
				frame = Vector2i(1 + (bits & 0x3fff), 1 + ((bits >> 14) & 0x3fff))
			"ANIM", "ANMF":
				return Vector2i.ZERO
		pos += length + (length & 1)
	if pos != size or (canvas != Vector2i.ZERO and canvas != frame):
		return Vector2i.ZERO
	return frame
